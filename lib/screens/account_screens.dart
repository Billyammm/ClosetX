import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/closetx_repository.dart';
import '../models/account.dart';
import '../models/garment.dart';
import '../state/closet_store.dart';
import '../state/session_store.dart';
import '../supabase/supabase_config.dart';
import '../theme.dart';
import '../utils/artwork_background.dart';
import '../utils/artwork_color.dart';
import '../utils/network.dart';
import '../services/sizing_service.dart';
import '../widgets/artwork_background_dialog.dart';
import '../widgets/fit_profile_editor.dart';
import '../widgets/closet_widgets.dart';
import '../widgets/skeletons.dart';
import '../widgets/tryon_view.dart';
import 'tryon_screen.dart';

String _friendlyError(Object error) {
  if (error is LoginFailure) {
    if (error.status == 423 && error.remainingSeconds > 0) {
      return 'Too many failed attempts. Try again in ${error.remainingSeconds} seconds.';
    }
    for (final key in const ['error', 'message', 'detail', 'msg']) {
      final serverMessage = error.body[key];
      if (serverMessage is String && serverMessage.trim().isNotEmpty) {
        return serverMessage.trim();
      }
    }
    if (error.status == 401) {
      return 'Invalid email or password.';
    }
    if (error.status == 429) {
      return 'Too many login attempts. Try again later.';
    }
    if (error.status == 0) {
      return 'Could not reach the server. Check your connection and try again.';
    }
    if (error.status >= 500) {
      return 'The server is temporarily unavailable. Please try again.';
    }
    return 'Something went wrong. Please try again.';
  }
  if (error is PostgrestException && error.code == '23505') {
    return 'That brand name is already taken.';
  }
  if (error is PostgrestException && error.code == '42501') {
    return 'Your account is not allowed to do this yet.';
  }
  return friendlyNetworkError(error);
}

String? _validateOptionalUrl(String? value) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return null;
  final uri = Uri.tryParse(text);
  if (uri == null ||
      !['http', 'https'].contains(uri.scheme) ||
      uri.host.isEmpty) {
    return 'Enter a complete http or https URL.';
  }
  return null;
}

void _showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

const _maxImageBytes = 10 * 1024 * 1024;

/// Lets the designer pick a PNG, JPEG or WebP up to 10 MB.
Future<DesignImage?> _pickImage(
  BuildContext context,
  ImagePicker picker, {
  double maxDimension = 2048,
  ImageSource source = ImageSource.gallery,
}) async {
  final file = await picker.pickImage(
    source: source,
    maxWidth: maxDimension,
    maxHeight: maxDimension,
  );
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  final name = file.name.toLowerCase();
  final mimeType = switch (file.mimeType) {
    'image/png' || 'image/jpeg' || 'image/webp' => file.mimeType!,
    _ when name.endsWith('.png') => 'image/png',
    _ when name.endsWith('.webp') => 'image/webp',
    _ when name.endsWith('.jpg') || name.endsWith('.jpeg') => 'image/jpeg',
    _ => null,
  };
  if (!context.mounted) return null;
  if (mimeType == null) {
    _showMessage(context, 'Choose a PNG, JPEG or WebP image.');
    return null;
  }
  if (bytes.length > _maxImageBytes) {
    _showMessage(context, 'Images must be 10 MB or smaller.');
    return null;
  }
  return DesignImage(bytes: bytes, fileName: file.name, mimeType: mimeType);
}

/// Asks gallery or camera, then picks a square-ish profile photo.
Future<DesignImage?> pickProfilePhoto(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose from gallery'),
            onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Take a photo'),
            onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
          ),
        ],
      ),
    ),
  );
  if (source == null || !context.mounted) return null;
  return _pickImage(context, ImagePicker(), maxDimension: 512, source: source);
}

/// Reloads the public catalog after a designer changes their designs.
Future<void> refreshCatalog(BuildContext context) async {
  if (!isSupabaseConfigured) return;
  final store = ClosetStoreScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  await store.loadCatalog(ClosetXRepository().loadPublishedDesigns);
  // With nothing loaded the screen shows an ErrorState instead.
  final error = store.catalogError;
  if (error != null && store.garments.isNotEmpty) {
    messenger.showSnackBar(
      SnackBar(content: Text(friendlyNetworkError(error))),
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    required this.onContinue,
    this.shopperOnly = false,
    super.key,
  });

  /// Called when the person continues as a guest or finishes signing in.
  final VoidCallback onContinue;
  final bool shopperOnly;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isCreatingAccount = false;
  bool _isBusy = false;
  bool _isForgotPassword = false;
  bool _isResetPassword = false;
  int _loginAttempt = 0;
  int _wrongPasswords = 0;
  int _cooldown = 0;
  Timer? _cooldownTimer;
  String? _passwordError;
  late final AnimationController _shake;
  AccountRole _role = AccountRole.shopper;
  SessionStore? _session;
  bool _awaitingGoogle = false;

  @override
  void initState() {
    super.initState();
    _shake = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    if (Uri.base.queryParameters.containsKey('token')) {
      _isResetPassword = true;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _session?.removeListener(_onSessionChanged);
    _session = SessionScope.of(context)..addListener(_onSessionChanged);
  }

  // Google returns via deep link, so close a pushed sign-in screen here;
  // the root one is swapped out by app.dart (incl. Google role setup).
  void _onSessionChanged() {
    if (!_awaitingGoogle || !_session!.isSignedIn || !mounted) return;
    _awaitingGoogle = false;
    if (!(ModalRoute.of(context)?.isFirst ?? true)) widget.onContinue();
  }

  Future<void> _signInWithGoogle() async {
    setState(() => _isBusy = true);
    try {
      _awaitingGoogle = true;
      await _session!.signInWithGoogle();
    } catch (error) {
      _awaitingGoogle = false;
      if (mounted) _showMessage(context, _friendlyError(error));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  // Only logging in waits; "Send reset link" must work during a cooldown.
  bool get _isCoolingDown =>
      _cooldown > 0 &&
      !_isCreatingAccount &&
      !_isForgotPassword &&
      !_isResetPassword;

  void _clearPasswordError() {
    if (_passwordError != null) setState(() => _passwordError = null);
  }

  /// Shakes both fields, and after every third wrong password in a row pauses
  /// the button: 15 seconds the first time, then 30. It only slows down this
  /// screen; the server does not lock anyone out.
  void _onWrongPassword(String message) {
    _wrongPasswords++;
    setState(() => _passwordError = message);
    if (!MediaQuery.disableAnimationsOf(context)) _shake.forward(from: 0);
    if (_wrongPasswords % 3 != 0) return;
    setState(() => _cooldown = _wrongPasswords == 3 ? 15 : 30);
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() => _cooldown--);
      if (_cooldown == 0) timer.cancel();
    });
  }

  Widget _shaking(Widget field) => AnimatedBuilder(
    animation: _shake,
    builder: (context, child) => Transform.translate(
      offset: Offset(8 * sin(_shake.value * 6 * pi) * (1 - _shake.value), 0),
      child: child,
    ),
    child: field,
  );

  // One toggle shows or hides every password field on the screen.
  Widget _passwordVisibilityToggle() => IconButton(
    tooltip: _obscurePassword ? 'Show password' : 'Hide password',
    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
    icon: Icon(
      _obscurePassword
          ? Icons.visibility_outlined
          : Icons.visibility_off_outlined,
    ),
  );

  @override
  void dispose() {
    _session?.removeListener(_onSessionChanged);
    _cooldownTimer?.cancel();
    _shake.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isCreatingAccount ? 'Create account' : 'Sign in'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const ClosetLogo(),
                    const SizedBox(height: 24),
                    Text(
                      _isCreatingAccount ? 'Join ClosetX.' : 'Welcome back.',
                      style: headingStyle(29),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _isCreatingAccount
                          ? widget.shopperOnly
                                ? 'Create a shopper account to save designs and keep your favourites together.'
                                : _role == AccountRole.designer
                                ? 'Create a designer account to set up your brand and upload your designs.'
                                : 'Create a shopper account to save designs and keep your favourites together.'
                          : widget.shopperOnly
                          ? 'Sign in with your shopper account to save this design.'
                          : 'Sign in to keep your favourite local finds together.',
                      style: const TextStyle(
                        color: muted,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 26),
                    if (!_isResetPassword)
                      _shaking(
                        TextFormField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.email],
                          onChanged: (_) => _clearPasswordError(),
                          decoration: InputDecoration(
                            labelText: 'Email address',
                            prefixIcon: const Icon(Icons.mail_outline_rounded),
                            // Red too, since either one may be wrong. The
                            // message is under the password.
                            error: _passwordError == null
                                ? null
                                : const SizedBox.shrink(),
                          ),
                          validator: (value) {
                            final email = value?.trim() ?? '';
                            if (email.isEmpty) {
                              return 'Enter your email address.';
                            }
                            if (!RegExp(
                              r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                            ).hasMatch(email)) {
                              return 'Enter a valid email address.';
                            }
                            return null;
                          },
                        ),
                      ),
                    if (_isResetPassword) ...[
                      TextFormField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          labelText: 'New password',
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: _passwordVisibilityToggle(),
                        ),
                        validator: (value) => (value?.length ?? 0) < 6
                            ? 'Use at least 6 characters.'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _confirmPasswordController,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          labelText: 'Confirm new password',
                          prefixIcon: const Icon(Icons.lock_reset_rounded),
                          suffixIcon: _passwordVisibilityToggle(),
                        ),
                        validator: (value) => value != _passwordController.text
                            ? 'The passwords do not match.'
                            : null,
                      ),
                    ],
                    const SizedBox(height: 14),
                    if (!_isForgotPassword && !_isResetPassword)
                      _shaking(
                        TextFormField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _submit(),
                          onChanged: (_) => _clearPasswordError(),
                          decoration: InputDecoration(
                            labelText: 'Password',
                            errorText: _passwordError,
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: _passwordVisibilityToggle(),
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Enter your password.';
                            }
                            if (_isCreatingAccount && value.length < 6) {
                              return 'Use at least 6 characters.';
                            }
                            return null;
                          },
                        ),
                      ),
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: _isBusy || _isCoolingDown ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: _isCreatingAccount ? ink : brandX,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                      child: _isBusy
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              _isResetPassword
                                  ? 'Update password'
                                  : _isForgotPassword
                                  ? 'Send reset link'
                                  : _isCreatingAccount
                                  ? 'Create account'
                                  : _isCoolingDown
                                  ? 'Try again in ${_cooldown}s'
                                  : 'Log in',
                            ),
                    ),
                    if (!_isCreatingAccount &&
                        !_isForgotPassword &&
                        !_isResetPassword)
                      // Never disabled, even while logging in or waiting.
                      TextButton(
                        onPressed: () => setState(() {
                          // Drops a login that is still waiting for a reply.
                          _loginAttempt++;
                          _isBusy = false;
                          _isForgotPassword = true;
                          _passwordError = null;
                          _passwordController.clear();
                        }),
                        child: const Text('Forgot password?'),
                      ),
                    if (!_isForgotPassword && !_isResetPassword) ...[
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _isBusy ? null : _signInWithGoogle,
                        icon: const Icon(Icons.g_mobiledata, size: 28),
                        label: const Text('Continue with Google'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: ink,
                          minimumSize: const Size(0, 52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(7),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    TextButton(
                      onPressed: _isBusy
                          ? null
                          : _isForgotPassword
                          ? () => setState(() => _isForgotPassword = false)
                          : _toggleAccountMode,
                      child: Text(
                        _isForgotPassword
                            ? 'Back to sign in'
                            : _isCreatingAccount
                            ? 'Already have an account? Sign in'
                            : 'New to ClosetX? Create an account',
                      ),
                    ),
                    const Divider(height: 16),
                    FilledButton.tonalIcon(
                      onPressed: widget.onContinue,
                      icon: const Icon(Icons.explore_outlined),
                      label: const Text('Continue browsing as a guest'),
                      style: FilledButton.styleFrom(
                        backgroundColor: sage,
                        foregroundColor: ink,
                        minimumSize: const Size(0, 52),
                        side: const BorderSide(color: accent, width: 1),
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _toggleAccountMode() async {
    if (_isCreatingAccount) {
      setState(() => _isCreatingAccount = false);
      return;
    }

    if (widget.shopperOnly) {
      setState(() {
        _role = AccountRole.shopper;
        _isCreatingAccount = true;
        _passwordError = null;
      });
      return;
    }

    final role = await showDialog<AccountRole>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('How will you use ClosetX?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.shopping_bag_outlined),
              title: const Text('Shopper'),
              subtitle: const Text('Save designs and keep your favourites.'),
              onTap: () => Navigator.of(dialogContext).pop(AccountRole.shopper),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.design_services_outlined),
              title: const Text('Designer'),
              subtitle: const Text('Create a brand and upload your designs.'),
              onTap: () =>
                  Navigator.of(dialogContext).pop(AccountRole.designer),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (!mounted || role == null) return;
    setState(() {
      _role = role;
      _isCreatingAccount = true;
      _passwordError = null;
    });
  }

  Future<void> _submit() async {
    // The keyboard's Done key gets here even when the button is disabled.
    if (_isBusy || _isCoolingDown) return;
    if (_isResetPassword) {
      if (!_formKey.currentState!.validate()) return;
      setState(() => _isBusy = true);
      try {
        final token = Uri.base.queryParameters['token'];
        if (token == null || token.isEmpty) {
          throw const AuthException(
            'This password reset link is invalid or expired.',
          );
        }
        await SessionScope.of(
          context,
        ).resetPassword(token: token, password: _passwordController.text);
        if (!mounted) return;
        setState(() {
          _isResetPassword = false;
          _passwordController.clear();
          _confirmPasswordController.clear();
        });
        _showMessage(
          context,
          'Your password was updated. You can now sign in.',
        );
      } catch (error) {
        if (mounted) _showMessage(context, _friendlyError(error));
      } finally {
        if (mounted) setState(() => _isBusy = false);
      }
      return;
    }
    if (_isForgotPassword) {
      if (!_formKey.currentState!.validate()) return;
      setState(() => _isBusy = true);
      try {
        final message = await SessionScope.of(
          context,
        ).requestPasswordReset(email: _emailController.text.trim());
        if (!mounted) return;
        _showMessage(context, message);
        setState(() => _isForgotPassword = false);
      } catch (error) {
        if (mounted) _showMessage(context, _friendlyError(error));
      } finally {
        if (mounted) setState(() => _isBusy = false);
      }
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    final session = SessionScope.of(context);
    final attempt = ++_loginAttempt;
    // Not when the screen closes: it closes on every successful login.
    bool isAbandoned() => attempt != _loginAttempt;
    setState(() => _isBusy = true);
    try {
      final email = _emailController.text.trim();
      final password = _passwordController.text;
      if (_isCreatingAccount) {
        final isDesignerApplication = _role == AccountRole.designer;
        // Starts as the part before @; changeable later in Profile.
        final fullName = email.split('@').first;
        final signedIn = isDesignerApplication
            ? await session.signUp(
                email: email,
                password: password,
                fullName: fullName,
              )
            : await session.signUpShopper(
                email: email,
                password: password,
                fullName: fullName,
              );
        if (!mounted) return;
        await _showAccountCreated(
          context,
          email: email,
          needsConfirmation: !signedIn,
          isDesignerApplication: isDesignerApplication,
        );
        if (!mounted) return;
        if (!signedIn) {
          // Log in after confirming. The email stays filled.
          setState(() {
            _isCreatingAccount = false;
            _passwordController.clear();
            _confirmPasswordController.clear();
          });
          return;
        }
      } else {
        await session.signIn(
          email: email,
          password: password,
          isAbandoned: isAbandoned,
        );
        if (isAbandoned()) return;
        _wrongPasswords = 0;
      }
      if (mounted) widget.onContinue();
    } catch (error) {
      if (mounted && !isAbandoned()) {
        if (error is LoginFailure && error.status == 401) {
          _onWrongPassword(_friendlyError(error));
        } else {
          _showMessage(
            context,
            _isCreatingAccount
                ? _friendlyError(error)
                : error is LoginFailure || isTransientNetworkError(error)
                ? _friendlyError(error)
                : 'Something went wrong. Please try again.',
          );
        }
      }
    } finally {
      if (mounted && !isAbandoned()) setState(() => _isBusy = false);
    }
  }
}

class GoogleRoleSetupScreen extends StatefulWidget {
  const GoogleRoleSetupScreen({super.key});

  @override
  State<GoogleRoleSetupScreen> createState() => _GoogleRoleSetupScreenState();
}

class _GoogleRoleSetupScreenState extends State<GoogleRoleSetupScreen> {
  bool _isBusy = false;

  Future<void> _choose(AccountRole role) async {
    setState(() => _isBusy = true);
    try {
      await SessionScope.of(context).chooseGoogleRole(role);
    } catch (error) {
      if (mounted) _showMessage(context, _friendlyError(error));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const ClosetLogo(),
                  const SizedBox(height: 28),
                  Text('Set up your ClosetX account.', style: headingStyle(29)),
                  const SizedBox(height: 8),
                  const Text(
                    'Choose whether to shop local designs or apply to become a designer.',
                    style: TextStyle(color: muted, height: 1.5),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _isBusy
                        ? null
                        : () => _choose(AccountRole.shopper),
                    child: const Text('Continue as shopper'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _isBusy
                        ? null
                        : () => _choose(AccountRole.designer),
                    child: const Text('Apply as designer'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// After sign-up. Shoppers who are signed in at once need no dialog.
Future<void> _showAccountCreated(
  BuildContext context, {
  required String email,
  required bool needsConfirmation,
  required bool isDesignerApplication,
}) async {
  if (!needsConfirmation && !isDesignerApplication) return;
  const confirm =
      'Check your email for a link to confirm your account, then log in. '
      'If you already have a ClosetX account with this email, log in or use '
      '"Forgot password?" instead.';
  final review =
      'Your designer application is pending review. We’ll email $email when '
      'an admin accepts or declines it.';
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
        isDesignerApplication ? 'Application submitted' : 'Confirm your email',
      ),
      content: Text(
        needsConfirmation
            ? (isDesignerApplication ? '$confirm\n\n$review' : confirm)
            : review,
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Got it'),
        ),
      ],
    ),
  );
}

Future<void> toggleSavedGarment(BuildContext context, Garment garment) async {
  final session = SessionScope.of(context);
  if (!session.isSignedIn) {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (routeContext) => LoginScreen(
          shopperOnly: true,
          onContinue: () => Navigator.of(routeContext).pop(),
        ),
      ),
    );
    if (!context.mounted) return;
  }

  await session.ensureProfileLoaded();
  if (!context.mounted) return;
  if (session.loadError != null) {
    _showMessage(
      context,
      'Could not verify your shopper account: ${_friendlyError(session.loadError!)}',
    );
    return;
  }
  if (!session.isShopper || session.userId == null) {
    _showMessage(context, 'Sign in with a shopper account to save designs.');
    return;
  }
  if (!garment.id.startsWith('supabase:')) {
    _showMessage(context, 'This design cannot be saved right now.');
    return;
  }

  final shopperId = session.userId!;
  try {
    await ClosetStoreScope.of(context).toggleSavedOptimistic(
      garment,
      (isSaved) => ClosetXRepository().setDesignSaved(
        shopperId: shopperId,
        designId: garment.id.substring('supabase:'.length),
        isSaved: isSaved,
      ),
    );
  } catch (error) {
    if (context.mounted) _showMessage(context, _friendlyError(error));
  }
}

// ---------------------------------------------------------------------------
// Brand
// ---------------------------------------------------------------------------

class BrandEditorScreen extends StatefulWidget {
  const BrandEditorScreen({super.key});

  @override
  State<BrandEditorScreen> createState() => _BrandEditorScreenState();
}

class _BrandEditorScreenState extends State<BrandEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _bioController;
  late final TextEditingController _locationController;
  late final TextEditingController _instagramController;
  late final TextEditingController _facebookController;
  late final TextEditingController _shopController;
  final _picker = ImagePicker();
  DesignImage? _logo;
  bool _isSaving = false;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final brand = SessionScope.of(context).brand;
    _nameController = TextEditingController(text: brand?.name);
    _bioController = TextEditingController(text: brand?.bio);
    _locationController = TextEditingController(text: brand?.location);
    _instagramController = TextEditingController(text: brand?.instagramUrl);
    _facebookController = TextEditingController(text: brand?.facebookUrl);
    _shopController = TextEditingController(text: brand?.externalShopUrl);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    _locationController.dispose();
    _instagramController.dispose();
    _facebookController.dispose();
    _shopController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final brand = SessionScope.of(context).brand;
    final isNew = brand == null;
    final logo = _logo;
    final savedLogoUrl = brand?.hasLogo ?? false ? brand!.logoUrl : null;
    return Scaffold(
      appBar: AppBar(title: Text(isNew ? 'Create your brand' : 'Edit brand')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
          children: [
            const Text(
              'YOUR LABEL',
              style: TextStyle(
                color: accent,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 8),
            Text('Tell shoppers\nwho you are.', style: headingStyle(29)),
            const SizedBox(height: 22),
            Row(
              children: [
                Semantics(
                  button: true,
                  label: logo == null && savedLogoUrl == null
                      ? 'Add brand logo'
                      : 'Replace brand logo',
                  child: InkWell(
                    onTap: _isSaving ? null : _pickLogo,
                    customBorder: const CircleBorder(),
                    child: Container(
                      width: 88,
                      height: 88,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: line),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: logo != null
                          ? Image.memory(logo.bytes, fit: BoxFit.cover)
                          : savedLogoUrl != null
                          ? Image.network(savedLogoUrl, fit: BoxFit.cover)
                          : const Icon(
                              Icons.add_photo_alternate_outlined,
                              color: muted,
                              size: 28,
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Brand logo',
                        style: TextStyle(
                          color: ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Shown next to your brand name on every shirt. A square image works best.',
                        style: TextStyle(
                          color: muted,
                          fontSize: 12,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            TextFormField(
              controller: _nameController,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Brand name',
                prefixIcon: Icon(Icons.storefront_outlined),
              ),
              validator: (value) {
                final name = value?.trim() ?? '';
                if (name.length < 2) return 'Use at least 2 characters.';
                if (name.length > 60) return 'Keep it under 60 characters.';
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _locationController,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Location (optional)',
                prefixIcon: Icon(Icons.place_outlined),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _bioController,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'About the brand (optional)',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _instagramController,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: 'Instagram URL'),
              validator: _validateOptionalUrl,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _facebookController,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: 'Facebook URL'),
              validator: _validateOptionalUrl,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _shopController,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: 'External shop URL'),
              validator: _validateOptionalUrl,
            ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: _isSaving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: ink,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 52),
              ),
              child: _isSaving
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(isNew ? 'Create brand' : 'Save changes'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickLogo() async {
    final logo = await _pickImage(context, _picker, maxDimension: 1024);
    if (logo != null && mounted) setState(() => _logo = logo);
  }

  Future<void> _save() async {
    final formValid = _formKey.currentState!.validate();
    final session = SessionScope.of(context);
    if (_logo == null && !(session.brand?.hasLogo ?? false)) {
      _showMessage(context, 'Add your brand logo.');
      return;
    }
    if (!formValid) return;
    setState(() => _isSaving = true);
    try {
      await session.saveBrand(
        name: _nameController.text.trim(),
        bio: _bioController.text.trim(),
        location: _locationController.text.trim(),
        logo: _logo,
        instagramUrl: _instagramController.text.trim(),
        facebookUrl: _facebookController.text.trim(),
        externalShopUrl: _shopController.text.trim(),
      );
      if (!mounted) return;
      await refreshCatalog(context);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) _showMessage(context, _friendlyError(error));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }
}

// ---------------------------------------------------------------------------
// Designer studio: list and delete own designs
// ---------------------------------------------------------------------------

class DesignerStudioScreen extends StatefulWidget {
  const DesignerStudioScreen({super.key});

  @override
  State<DesignerStudioScreen> createState() => _DesignerStudioScreenState();
}

class _DesignerStudioScreenState extends State<DesignerStudioScreen> {
  final _repository = ClosetXRepository();
  List<DesignerDesign>? _designs;
  Object? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final userId = SessionScope.of(context).userId;
    if (userId == null) return;
    setState(() => _error = null);
    try {
      final designs = await _repository.loadMyDesigns(userId);
      if (mounted) setState(() => _designs = designs);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
      // With a list already showing, keep it and just say the reload failed.
      if (_designs != null) _showMessage(context, _friendlyError(error));
    }
  }

  Future<void> _upload() async {
    if (!(SessionScope.of(context).brand?.hasLogo ?? false)) {
      _showMessage(context, 'Add your brand logo before uploading designs.');
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const BrandEditorScreen()),
      );
      if (!mounted || !(SessionScope.of(context).brand?.hasLogo ?? false)) {
        return;
      }
    }
    final created = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const UploadDesignScreen()));
    if (created == true && mounted) {
      await _load();
      if (mounted) await refreshCatalog(context);
    }
  }

  final _publishing = <String>{};

  void _setPublishedLocally(DesignerDesign design, bool isPublished) {
    setState(() {
      _designs = [
        for (final item in _designs ?? const <DesignerDesign>[])
          if (item.id == design.id)
            DesignerDesign(
              id: item.id,
              garment: item.garment,
              isPublished: isPublished,
              reviewStatus: item.reviewStatus,
              rejectionReason: item.rejectionReason,
              saveCount: item.saveCount,
              imagePaths: item.imagePaths,
            )
          else
            item,
      ];
    });
  }

  Future<void> _togglePublished(DesignerDesign design) async {
    if (!_publishing.add(design.id)) return;
    _setPublishedLocally(design, !design.isPublished);
    try {
      await _repository.setPublished(design.id, !design.isPublished);
      if (mounted) await refreshCatalog(context);
    } catch (error) {
      if (mounted) {
        _setPublishedLocally(design, design.isPublished);
        _showMessage(context, _friendlyError(error));
      }
    } finally {
      _publishing.remove(design.id);
    }
  }

  void _openTryOn(DesignerDesign design, TryOnMode mode) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TryOnScreen(garment: design.garment, initialMode: mode),
      ),
    );
  }

  Future<void> _delete(DesignerDesign design) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete design?'),
        content: Text(
          '"${design.garment.name}" and its artwork will be removed for good.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _repository.deleteDesign(design);
      await _load();
      if (mounted) await refreshCatalog(context);
    } catch (error) {
      if (mounted) _showMessage(context, _friendlyError(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final brand = session.brand;
    final designs = _designs;

    // RLS only lets approved designers create a brand or upload, so don't offer it before then.
    if (session.profile?.isApprovedDesigner != true) {
      final rejected = session.profile?.designerStatus == 'rejected';
      return Scaffold(
        appBar: AppBar(title: const Text('Your studio')),
        body: EmptyState(
          icon: rejected ? Icons.block_outlined : Icons.hourglass_top_rounded,
          title: rejected ? 'Application not approved' : 'Application pending review',
          message: rejected
              ? 'Your designer application was not approved, so you cannot create a brand or upload designs.'
              : 'You can create your brand and upload designs once an admin approves your designer application.',
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(brand?.name ?? 'Your studio'),
        actions: [
          IconButton(
            tooltip: 'Edit brand',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const BrandEditorScreen(),
              ),
            ),
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _upload,
        backgroundColor: ink,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Upload design'),
      ),
      body: _error != null && designs == null
          ? ErrorState(
              title: 'Could not load your designs',
              error: _error!,
              onRetry: _load,
            )
          : designs == null
          ? const ListSkeleton.designs()
          : designs.isEmpty
          ? const EmptyState(
              icon: Icons.checkroom_outlined,
              title: 'No designs yet',
              message:
                  'Upload the front and back artwork of your first shirt to see it in 3D.',
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
                itemCount: designs.length,
                separatorBuilder: (_, _) => const Divider(height: 24),
                itemBuilder: (context, index) {
                  final design = designs[index];
                  final garment = design.garment;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(13),
                            child: SizedBox(
                              width: 76,
                              height: 92,
                              child: FashionImage(
                                imageUrl: garment.imageUrl,
                                background: garment.color,
                              ),
                            ),
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  garment.name,
                                  style: const TextStyle(
                                    color: ink,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${garment.formattedPrice} · ${garment.category}',
                                  style: const TextStyle(
                                    color: muted,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${design.saveCount} ${design.saveCount == 1 ? 'shopper' : 'shoppers'} saved this',
                                  style: const TextStyle(
                                    color: accent,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  design.reviewStatus == 'pending'
                                      ? 'Pending admin review'
                                      : design.reviewStatus == 'rejected'
                                      ? 'Not approved'
                                      : design.isPublished
                                      ? 'Published'
                                      : 'Hidden',
                                  style: TextStyle(
                                    color: design.reviewStatus == 'rejected'
                                        ? Colors.red.shade700
                                        : design.reviewStatus == 'approved' &&
                                              design.isPublished
                                        ? accent
                                        : muted,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (design.rejectionReason?.isNotEmpty ==
                                    true) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'Reason: ${design.rejectionReason!}',
                                    style: TextStyle(
                                      color: Colors.red.shade700,
                                      fontSize: 11,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          PopupMenuButton<String>(
                            tooltip: 'Design options',
                            onSelected: (value) {
                              if (value == 'delete') {
                                _delete(design);
                              } else {
                                _togglePublished(design);
                              }
                            },
                            itemBuilder: (context) => [
                              if (design.reviewStatus == 'approved')
                                PopupMenuItem(
                                  value: 'toggle',
                                  child: Text(
                                    design.isPublished
                                        ? 'Hide from shop'
                                        : 'Publish to shop',
                                  ),
                                ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text('Delete'),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (isTryOnSupported) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () =>
                                  _openTryOn(design, TryOnMode.viewer3d),
                              icon: const Icon(
                                Icons.view_in_ar_outlined,
                                size: 18,
                              ),
                              label: const Text('Preview in 3D'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () =>
                                  _openTryOn(design, TryOnMode.camera),
                              icon: const Icon(
                                Icons.camera_alt_outlined,
                                size: 18,
                              ),
                              label: const Text('Try on'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// Upload a design: front/back artwork, shirt colour, live 3D preview
// ---------------------------------------------------------------------------

const _shirtColors = <String, Color>{
  '#FEFEFE': Color(0xFFFEFEFE),
  '#26251F': Color(0xFF26251F),
  '#B46750': Color(0xFFB46750),
  '#8E9A7B': Color(0xFF8E9A7B),
  '#2F4A6D': Color(0xFF2F4A6D),
  '#E8D9C0': Color(0xFFE8D9C0),
  '#A33A3A': Color(0xFFA33A3A),
};

String _colorToHex(Color color) =>
    '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';

Color _contrastColor(Color color) =>
    color.computeLuminance() > 0.45 ? Colors.black : Colors.white;

const _designCategories = [
  'T-Shirts',
  'Polo Shirts',
  'Crop Tops',
  'Blouses',
  'Dresses',
  'Skirts',
  'Hoodies',
];

class UploadDesignScreen extends StatefulWidget {
  const UploadDesignScreen({super.key});

  @override
  State<UploadDesignScreen> createState() => _UploadDesignScreenState();
}

class _UploadDesignScreenState extends State<UploadDesignScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _priceController = TextEditingController();
  final _shirtColorController = TextEditingController(text: '#FEFEFE');
  final _picker = ImagePicker();
  String _category = _designCategories.first;
  String _genderTarget = 'women';
  String _garmentTemplate = 'tshirt';
  String _patternMode = 'chest_graphic';
  String _fitCut = 'Regular';
  String _impactTag = 'Local small-batch piece';
  bool _isMadeToOrder = false;
  Map<String, GarmentSizeSpec> _sizeChart = const {};
  String _shirtColor = _shirtColors.keys.first;
  DesignImage? _thumbnail;
  DesignImage? _front;
  DesignImage? _back;
  String? _frontPreviewUrl;
  String? _backPreviewUrl;
  bool _frontLooksLikeMockup = false;
  bool _backLooksLikeMockup = false;

  /// Garment colour taken from a removed mockup. It wins over the artwork's
  /// own colours, which would turn the garment the colour of the logo.
  Color? _frontGarmentColor;
  Color? _backGarmentColor;
  String _adjustedSide = 'front';
  PrintFitAdjustment _frontAdjustment = const PrintFitAdjustment();
  PrintFitAdjustment _backAdjustment = const PrintFitAdjustment();
  double _draftScale = 1;
  double _draftOffsetX = 0;
  double _draftOffsetY = 0;
  bool _isUploading = false;

  /// On garments that allow it, cover the cloth in [_swatch] instead of
  /// printing front and back artwork.
  bool _useFabric = true;

  /// Colour matches still running. Two can overlap: front, then back artwork.
  int _colorMatches = 0;
  DesignImage? _swatch;
  String? _swatchPreviewUrl;
  double _swatchScale = 1;

  /// The garment colour of the mode that is not shown. In fabric mode the
  /// colour dyes the swatch, so the two must not overwrite each other.
  String _otherColor = _shirtColors.keys.first;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _priceController.dispose();
    _shirtColorController.dispose();
    for (final url in [_frontPreviewUrl, _backPreviewUrl, _swatchPreviewUrl]) {
      if (url != null) revokePreviewUrl(url);
    }
    super.dispose();
  }

  Future<void> _pickThumbnail() async {
    final image = await _pickImage(context, _picker);
    if (image != null && mounted) setState(() => _thumbnail = image);
  }

  Future<void> _pick({required bool front}) async {
    final image = await _pickImage(context, _picker);
    if (image == null || !mounted) return;
    _setArtwork(image, front: front);
    if (front) {
      _frontAdjustment = const PrintFitAdjustment();
    } else {
      _backAdjustment = const PrintFitAdjustment();
    }
    if (_adjustedSide == (front ? 'front' : 'back')) _resetAdjustment();
    await _matchShirtColorToArtwork();

    var looksLikeShirt = false;
    try {
      looksLikeShirt = looksLikeMockup(
        await decodeArtwork(image.bytes, maxWidth: 256),
      );
    } catch (error) {
      debugPrint('Could not check the artwork background: $error');
    }
    // The designer may have replaced the image meanwhile.
    if (!mounted || image != (front ? _front : _back)) return;
    setState(() {
      if (front) {
        _frontLooksLikeMockup = looksLikeShirt;
      } else {
        _backLooksLikeMockup = looksLikeShirt;
      }
    });
  }

  Future<void> _pickSwatch() async {
    final image = await _pickImage(context, _picker);
    if (image == null || !mounted) return;
    final previewUrl = createPreviewUrl(image.bytes, image.mimeType);
    setState(() {
      if (_swatchPreviewUrl != null) revokePreviewUrl(_swatchPreviewUrl!);
      _swatch = image;
      _swatchPreviewUrl = previewUrl;
    });
  }

  void _setArtwork(
    DesignImage image, {
    required bool front,
    Color? garmentColor,
  }) {
    final previewUrl = createPreviewUrl(image.bytes, image.mimeType);
    setState(() {
      if (front) {
        if (_frontPreviewUrl != null) revokePreviewUrl(_frontPreviewUrl!);
        _front = image;
        _frontPreviewUrl = previewUrl;
        _frontLooksLikeMockup = false;
        _frontGarmentColor = garmentColor;
      } else {
        if (_backPreviewUrl != null) revokePreviewUrl(_backPreviewUrl!);
        _back = image;
        _backPreviewUrl = previewUrl;
        _backLooksLikeMockup = false;
        _backGarmentColor = garmentColor;
      }
    });
  }

  /// The graphic is trimmed, and the fit changes so it stays where it was.
  Future<void> _removeArtworkBackground({required bool front}) async {
    final image = (front ? _front : _back)!;
    final cleaned = await showArtworkBackgroundDialog(context, image.bytes);
    if (cleaned == null || !mounted) return;
    if (cleaned.png.length > _maxImageBytes) {
      _showMessage(context, 'Images must be 10 MB or smaller.');
      return;
    }
    _setArtwork(
      DesignImage(
        bytes: cleaned.png,
        fileName: front ? 'front.png' : 'back.png',
        mimeType: 'image/png',
      ),
      front: front,
      garmentColor: cleaned.garmentColor,
    );
    _setShirtColor(_colorToHex(cleaned.garmentColor));
    setState(() {
      _saveAdjustmentDraft();
      final fit = (front ? _frontAdjustment : _backAdjustment).trimmed(
        size: cleaned.size,
        centerX: cleaned.centerX,
        centerY: cleaned.centerY,
        front: front,
        gap: garmentModelForTemplate(_garmentTemplate).frontPrintGap,
      );
      if (front) {
        _frontAdjustment = fit;
      } else {
        _backAdjustment = fit;
      }
      if (_adjustedSide == (front ? 'front' : 'back')) {
        _loadAdjustmentDraft(fit);
      }
    });
  }

  void _loadAdjustmentDraft(PrintFitAdjustment adjustment) {
    _draftScale = adjustment.scale;
    _draftOffsetX = adjustment.offsetX;
    _draftOffsetY = adjustment.offsetY;
  }

  void _saveAdjustmentDraft() {
    if (_adjustedSide == 'front') {
      _frontAdjustment = _draftAdjustment;
    } else {
      _backAdjustment = _draftAdjustment;
    }
  }

  void _resetAdjustment() {
    if (_fabricMode) {
      setState(() => _swatchScale = 1);
      return;
    }
    setState(() => _loadAdjustmentDraft(const PrintFitAdjustment()));
  }

  PrintFitAdjustment get _draftAdjustment => PrintFitAdjustment(
    scale: _draftScale,
    offsetX: _draftOffsetX,
    offsetY: _draftOffsetY,
  );

  PrintFitAdjustment get _previewFrontAdjustment => _fabricMode
      ? PrintFitAdjustment(scale: _swatchScale)
      : _adjustedSide == 'front'
      ? _draftAdjustment
      : _frontAdjustment;

  PrintFitAdjustment get _previewBackAdjustment => _fabricMode
      ? PrintFitAdjustment(scale: _swatchScale)
      : _adjustedSide == 'back'
      ? _draftAdjustment
      : _backAdjustment;

  bool get _womenOnly => garmentModelForTemplate(_garmentTemplate).womenOnly;

  /// Women-only garments override the designer's pick without losing it.
  String get _effectiveGender => _womenOnly ? 'women' : _genderTarget;

  /// The same for garments that are told apart by their category.
  String get _effectiveCategory {
    final model = garmentModelForTemplate(_garmentTemplate);
    return model.categoryLocked ? model.defaultCategory : _category;
  }

  bool get _canUseFabric =>
      garmentModelForTemplate(_garmentTemplate).fabricPattern;

  bool get _fabricMode => _canUseFabric && _useFabric;

  /// The switch above the artwork replaces the Pattern mode menu.
  String get _effectivePatternMode => switch ((_canUseFabric, _useFabric)) {
    (false, _) => _patternMode,
    (true, true) => 'all_over_pattern',
    (true, false) => 'chest_graphic',
  };

  /// Applies [change], then shows the colour of the mode it ends in.
  void _changeMode(VoidCallback change) {
    final wasFabric = _fabricMode;
    setState(change);
    if (wasFabric == _fabricMode) return;
    final shown = _otherColor;
    _otherColor = _shirtColor;
    _setShirtColor(shown);
  }

  void _selectGarmentTemplate(String template) {
    final previousModel = garmentModelForTemplate(_garmentTemplate);
    final nextModel = garmentModelForTemplate(template);
    if (nextModel.template == _garmentTemplate) return;
    _changeMode(() {
      _garmentTemplate = nextModel.template;
      if (_category == previousModel.defaultCategory) {
        _category = nextModel.defaultCategory;
      }
      if (!nextModel.hasSleeves) {
        _sizeChart = {
          for (final MapEntry(key: size, value: spec) in _sizeChart.entries)
            if (!spec.withoutSleeve.isEmpty) size: spec.withoutSleeve,
        };
      }
    });
  }

  void _setShirtColor(String value) {
    var normalized = value.trim().toUpperCase();
    // The field shows a "#" icon, so people type only the six digits.
    if (!normalized.startsWith('#')) normalized = '#$normalized';
    // The 3D page reads #F2F2F2 as "no colour chosen" and would take the
    // graphic's colour instead.
    if (normalized == '#F2F2F2') normalized = '#F3F3F3';
    if (!RegExp(r'^#[0-9A-F]{6}$').hasMatch(normalized)) {
      _showMessage(context, 'Enter a colour in #RRGGBB format.');
      return;
    }
    setState(() {
      _shirtColor = normalized;
      _shirtColorController.value = TextEditingValue(
        text: normalized,
        selection: TextSelection.collapsed(offset: normalized.length),
      );
    });
  }

  Future<void> _matchShirtColorToArtwork() async {
    final artworkBytes = [
      if (_front != null) _front!.bytes,
      if (_back != null) _back!.bytes,
    ];
    if (artworkBytes.isEmpty) {
      _showMessage(context, 'Add front or back artwork first.');
      return;
    }
    final garmentColor = _frontGarmentColor ?? _backGarmentColor;
    if (garmentColor != null) {
      _setShirtColor(_colorToHex(garmentColor));
      return;
    }
    setState(() => _colorMatches++);
    try {
      final color = await dominantArtworkColor(artworkBytes);
      if (!mounted) return;
      if (color == null) {
        _showMessage(
          context,
          'Could not find a visible colour in the artwork. Choose a colour manually.',
        );
        return;
      }
      _setShirtColor(_colorToHex(color));
    } catch (error) {
      if (mounted) {
        _showMessage(
          context,
          'Could not detect the artwork colour. Choose a colour manually.',
        );
      }
    } finally {
      if (mounted) setState(() => _colorMatches--);
    }
  }

  Future<void> _openColorPicker() async {
    var selected = Color(
      int.parse(_shirtColor.substring(1), radix: 16) + 0xFF000000,
    );
    var hsv = HSVColor.fromColor(selected);
    final colorController = TextEditingController(text: _shirtColor);
    final color = await showDialog<Color>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Custom garment colour'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(radius: 32, backgroundColor: selected),
                const SizedBox(height: 14),
                TextField(
                  controller: colorController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Colour value',
                    hintText: '#RRGGBB',
                  ),
                  onChanged: (value) {
                    final normalized = value.trim().toUpperCase();
                    if (!RegExp(r'^#[0-9A-F]{6}$').hasMatch(normalized)) {
                      return;
                    }
                    setDialogState(() {
                      selected = Color(
                        int.parse(normalized.substring(1), radix: 16) +
                            0xFF000000,
                      );
                      hsv = HSVColor.fromColor(selected);
                    });
                  },
                ),
                _ArtworkFitSlider(
                  label: 'Hue',
                  value: hsv.hue,
                  min: 0,
                  max: 360,
                  divisions: 360,
                  valueLabel: '${hsv.hue.round()}°',
                  onChanged: (value) => setDialogState(() {
                    hsv = hsv.withHue(value);
                    selected = hsv.toColor();
                    colorController.text = _colorToHex(selected);
                  }),
                ),
                _ArtworkFitSlider(
                  label: 'Saturation',
                  value: hsv.saturation,
                  min: 0,
                  max: 1,
                  divisions: 100,
                  valueLabel: '${(hsv.saturation * 100).round()}%',
                  onChanged: (value) => setDialogState(() {
                    hsv = hsv.withSaturation(value);
                    selected = hsv.toColor();
                    colorController.text = _colorToHex(selected);
                  }),
                ),
                _ArtworkFitSlider(
                  label: 'Brightness',
                  value: hsv.value,
                  min: 0,
                  max: 1,
                  divisions: 100,
                  valueLabel: '${(hsv.value * 100).round()}%',
                  onChanged: (value) => setDialogState(() {
                    hsv = hsv.withValue(value);
                    selected = hsv.toColor();
                    colorController.text = _colorToHex(selected);
                  }),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(selected),
              child: const Text('Use colour'),
            ),
          ],
        ),
      ),
    );
    colorController.dispose();
    if (color != null && mounted) _setShirtColor(_colorToHex(color));
  }

  // A swatch covers the whole garment, so the page needs it only once. Without
  // an object URL (Android), the try-on view serves the image at this path.
  (DesignImage?, String?) get _previewFront {
    final (image, url) = _fabricMode
        ? (_swatch, _swatchPreviewUrl)
        : (_front, _frontPreviewUrl);
    return (
      image,
      url ?? (image == null ? null : '/tryon/preview/front.${image.extension}'),
    );
  }

  (DesignImage?, String?) get _previewBack {
    if (_fabricMode) return (null, null);
    final image = _back;
    return (
      image,
      _backPreviewUrl ??
          (image == null ? null : '/tryon/preview/back.${image.extension}'),
    );
  }

  /// Opens the camera with the design as it is now, before it is uploaded.
  void _previewInCamera() {
    final (front, frontUrl) = _previewFront;
    final (back, backUrl) = _previewBack;
    final title = _titleController.text.trim();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TryOnScreen(
          initialMode: TryOnMode.camera,
          frontArtwork: front,
          backArtwork: back,
          garment: Garment(
            id: '',
            name: title.isEmpty ? 'Your design' : title,
            designer: '',
            price: 0,
            category: _effectiveCategory,
            imageUrl: '',
            color: paper,
            impact: '',
            description: '',
            shirtColorHex: _shirtColor,
            garmentTemplate: garmentModelForTemplate(
              _garmentTemplate,
            ).savedTemplate,
            patternMode: _effectivePatternMode,
            frontImageUrl: frontUrl,
            backImageUrl: backUrl,
            frontPrintAdjustment: _previewFrontAdjustment,
            backPrintAdjustment: _previewBackAdjustment,
          ),
        ),
      ),
    );
  }

  Widget _buildFitPreview() {
    final (front, frontUrl) = _previewFront;
    final (back, backUrl) = _previewBack;
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
      child: Column(
        children: [
          // Wraps on a narrow phone with large text.
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  _fabricMode ? 'Fabric fit' : 'Artwork fit',
                  style: const TextStyle(
                    color: ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Wrap(
                  children: [
                    TextButton.icon(
                      // The camera keeps the colour it opens with.
                      onPressed:
                          (front == null && back == null) || _colorMatches > 0
                          ? null
                          : _previewInCamera,
                      icon: const Icon(Icons.camera_alt_outlined, size: 18),
                      label: const Text(
                        'Camera',
                        semanticsLabel: 'Preview in Camera',
                      ),
                    ),
                    TextButton(
                      onPressed: _resetAdjustment,
                      child: const Text('Reset all'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // The web iframe swallows drags: leave room beside and below it.
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 20),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(18)),
            child: SizedBox(
              height: (MediaQuery.sizeOf(context).height * 0.4).clamp(
                220.0,
                340.0,
              ),
              child: TryOnView(
                src: tryOnPageUrl(
                  mode: TryOnMode.viewer3d,
                  autoRotate: false,
                  modelFileName: Garment.modelFileNameFor(
                    garmentModelForTemplate(_garmentTemplate).savedTemplate,
                    _effectiveCategory,
                  ),
                  patternMode: _effectivePatternMode,
                  frontImageUrl: frontUrl,
                  backImageUrl: backUrl,
                ),
                shirtColorHex: _shirtColor,
                frontAdjustment: _previewFrontAdjustment,
                backAdjustment: _previewBackAdjustment,
                frontArtworkBytes: front?.bytes,
                frontArtworkMimeType: front?.mimeType,
                backArtworkBytes: back?.bytes,
                backArtworkMimeType: back?.mimeType,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedModel = garmentModelForTemplate(_garmentTemplate);
    return Scaffold(
      appBar: AppBar(title: const Text('Upload a design')),
      body: Form(
        key: _formKey,
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              sliver: SliverList.list(
                children: [
                  Text('Your garment,\nin 3D.', style: headingStyle(29)),
                  const SizedBox(height: 8),
                  const Text(
                    'Choose a 3D model, add a product photo for the shop, then upload your front and back graphics.',
                    style: TextStyle(color: muted, fontSize: 13, height: 1.5),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    '3D garment model',
                    style: TextStyle(
                      color: ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Choose the type of 3D model to upload and build your design on.',
                    style: TextStyle(color: muted, fontSize: 12, height: 1.45),
                  ),
                  const SizedBox(height: 10),
                  InputDecorator(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.checkroom_outlined),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        key: const ValueKey('garment_model_menu'),
                        value: selectedModel.template,
                        isExpanded: true,
                        isDense: true,
                        // Two-line items do not fit the default 48px row.
                        itemHeight: null,
                        items: [
                          for (final model in availableGarmentModels)
                            DropdownMenuItem(
                              value: model.template,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    model.label,
                                    style: const TextStyle(
                                      color: ink,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    model.description,
                                    style: const TextStyle(
                                      color: muted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                        selectedItemBuilder: (context) => [
                          for (final model in availableGarmentModels)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                model.label,
                                style: const TextStyle(
                                  color: ink,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                        onChanged: (value) {
                          if (value != null) _selectGarmentTemplate(value);
                        },
                      ),
                    ),
                  ),
                  if (_canUseFabric) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Tip: use a base colour with a fabric swatch or front artwork, not a photo of a person or mannequin.',
                      style: TextStyle(
                        color: muted,
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  const Text(
                    'Product photo',
                    style: TextStyle(
                      color: ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'The thumbnail shoppers see in the featured list, e.g. a photo of the finished garment.',
                    style: TextStyle(color: muted, fontSize: 12, height: 1.45),
                  ),
                  const SizedBox(height: 10),
                  Center(
                    child: SizedBox(
                      width: 200,
                      child: _ArtworkPicker(
                        label: 'Photo',
                        image: _thumbnail,
                        height: 250,
                        cover: true,
                        onTap: _pickThumbnail,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    '${selectedModel.label} artwork',
                    style: const TextStyle(
                      color: ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (_canUseFabric) ...[
                    const SizedBox(height: 10),
                    SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: true,
                          label: Text('Fabric pattern'),
                        ),
                        ButtonSegment(
                          value: false,
                          label: Text('Front and back graphics'),
                        ),
                      ],
                      selected: {_useFabric},
                      onSelectionChanged: (selection) =>
                          _changeMode(() => _useFabric = selection.first),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    _fabricMode
                        ? 'Upload one square image of the fabric. It repeats over the whole garment, so a seamless pattern looks best.'
                        : 'Upload a transparent PNG of the graphic only, not a T-shirt mockup. Drawn seams and hems would print on the 3D garment.',
                    style: const TextStyle(
                      color: muted,
                      fontSize: 12,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_fabricMode)
                    Center(
                      child: SizedBox(
                        width: 200,
                        child: _ArtworkPicker(
                          label: 'Fabric',
                          image: _swatch,
                          height: 200,
                          cover: true,
                          onTap: _pickSwatch,
                        ),
                      ),
                    )
                  else ...[
                    Row(
                      children: [
                        Expanded(
                          child: _ArtworkPicker(
                            label: 'Front',
                            image: _front,
                            onTap: () => _pick(front: true),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _ArtworkPicker(
                            label: 'Back',
                            image: _back,
                            onTap: () => _pick(front: false),
                          ),
                        ),
                      ],
                    ),
                    for (final (label, front, image, looksLikeShirt) in [
                      ('front', true, _front, _frontLooksLikeMockup),
                      ('back', false, _back, _backLooksLikeMockup),
                    ])
                      if (image != null)
                        _ArtworkBackgroundTools(
                          label: label,
                          looksLikeMockup: looksLikeShirt,
                          onRemove: () =>
                              _removeArtworkBackground(front: front),
                        ),
                  ],
                ],
              ),
            ),
            SliverMainAxisGroup(
              slivers: [
                // The preview stays on screen while the fit and colour are changed.
                if (isTryOnSupported)
                  // A short screen has no room left for the sliders below it.
                  MediaQuery.sizeOf(context).height >= 600
                      ? PinnedHeaderSliver(child: _buildFitPreview())
                      : SliverToBoxAdapter(child: _buildFitPreview()),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverList.list(
                    children: [
                      if (_fabricMode)
                        _ArtworkFitSlider(
                          label: 'Pattern size',
                          value: _swatchScale,
                          resetValue: 1,
                          min: minPrintScale,
                          max: maxPrintScale,
                          // One step per centimetre.
                          divisions:
                              ((maxPrintScale - minPrintScale) * fabricTileCm)
                                  .round(),
                          valueLabel:
                              '${(_swatchScale * fabricTileCm).round()} cm',
                          onChanged: (value) =>
                              setState(() => _swatchScale = value),
                        )
                      else if (isTryOnSupported) ...[
                        const Text(
                          'Artwork prints on the chest and back. Anything that reaches the collar, hood, pocket, sleeves or hem is cut off. The 3D preview updates as you move the sliders.',
                          style: TextStyle(
                            color: muted,
                            fontSize: 12,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SegmentedButton<String>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: 'front', label: Text('Front')),
                            ButtonSegment(value: 'back', label: Text('Back')),
                          ],
                          selected: {_adjustedSide},
                          onSelectionChanged: (selection) {
                            setState(() {
                              _saveAdjustmentDraft();
                              _adjustedSide = selection.first;
                              _loadAdjustmentDraft(
                                _adjustedSide == 'front'
                                    ? _frontAdjustment
                                    : _backAdjustment,
                              );
                            });
                          },
                        ),
                        _ArtworkFitSlider(
                          label: 'Size',
                          value: _draftScale,
                          resetValue: 1,
                          min: minPrintScale,
                          max: maxPrintScale,
                          divisions: ((maxPrintScale - minPrintScale) * 20)
                              .round(),
                          valueLabel: '${(_draftScale * 100).round()}%',
                          onChanged: (value) =>
                              setState(() => _draftScale = value),
                        ),
                        _ArtworkFitSlider(
                          label: 'Horizontal position',
                          value: _draftOffsetX,
                          resetValue: 0,
                          min: -maxPrintOffset,
                          max: maxPrintOffset,
                          divisions: (maxPrintOffset * 80).round(),
                          valueLabel: '${(_draftOffsetX * 100).round()}%',
                          onChanged: (value) =>
                              setState(() => _draftOffsetX = value),
                        ),
                        _ArtworkFitSlider(
                          label: 'Vertical position',
                          value: _draftOffsetY,
                          resetValue: 0,
                          min: -maxPrintOffset,
                          max: maxPrintOffset,
                          divisions: (maxPrintOffset * 80).round(),
                          valueLabel: switch ((_draftOffsetY * 100).round()) {
                            > 0 && final up => '$up% up',
                            < 0 && final down => '${-down}% down',
                            _ => '0%',
                          },
                          onChanged: (value) =>
                              setState(() => _draftOffsetY = value),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Text(
                        _fabricMode ? 'Fabric tint' : 'Garment colour',
                        style: const TextStyle(
                          color: ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final MapEntry(key: hex, value: color)
                              in _shirtColors.entries)
                            Semantics(
                              label: 'Garment colour $hex',
                              selected: _shirtColor == hex,
                              button: true,
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: () => _setShirtColor(hex),
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: color,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: _shirtColor == hex ? accent : line,
                                      width: _shirtColor == hex ? 3 : 1,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (!_fabricMode)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: _matchShirtColorToArtwork,
                            icon: const Icon(Icons.auto_awesome_rounded),
                            label: const Text('Match colour to artwork'),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            // Typed, so kept out of the pinned part: with the keyboard open the
            // preview would cover it.
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
              // Not a lazy list: that drops off-screen fields, and Submit would
              // skip their checks.
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _shirtColorController,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                              labelText: 'Custom colour',
                              hintText: '#RRGGBB',
                              prefixIcon: Icon(Icons.tag_rounded),
                            ),
                            onSubmitted: _setShirtColor,
                          ),
                        ),
                        const SizedBox(width: 10),
                        IconButton.filledTonal(
                          tooltip: 'Choose a custom garment colour',
                          onPressed: _openColorPicker,
                          icon: const Icon(Icons.colorize_rounded),
                          style: IconButton.styleFrom(
                            backgroundColor: Color(
                              int.parse(_shirtColor.substring(1), radix: 16) +
                                  0xFF000000,
                            ),
                            foregroundColor: _contrastColor(
                              Color(
                                int.parse(_shirtColor.substring(1), radix: 16) +
                                    0xFF000000,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _fabricMode
                          ? 'White keeps the fabric’s own colours. Any other colour dyes it.'
                          : 'The garment colour follows the artwork automatically. Transparent pixels are ignored; a custom colour can be selected.',
                      style: const TextStyle(color: muted, fontSize: 11),
                    ),
                    const SizedBox(height: 22),
                    TextFormField(
                      controller: _titleController,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Design name',
                      ),
                      validator: (value) {
                        final title = value?.trim() ?? '';
                        if (title.length < 2) {
                          return 'Use at least 2 characters.';
                        }
                        if (title.length > 80) {
                          return 'Keep it under 80 characters.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _priceController,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Price',
                        prefixText: '₱ ',
                      ),
                      validator: (value) {
                        final price = int.tryParse(value?.trim() ?? '');
                        if (price == null || price < 0) {
                          return 'Enter a price in whole pesos.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      key: ValueKey('category-$_effectiveCategory'),
                      initialValue: _effectiveCategory,
                      decoration: InputDecoration(
                        labelText: 'Category',
                        helperText: selectedModel.categoryLocked
                            ? 'Set by ${selectedModel.label}.'
                            : null,
                      ),
                      items: [
                        for (final category
                            in selectedModel.categoryLocked
                                ? [selectedModel.defaultCategory]
                                : _designCategories)
                          DropdownMenuItem(
                            value: category,
                            child: Text(category),
                          ),
                      ],
                      onChanged: selectedModel.categoryLocked
                          ? null
                          : (value) =>
                                setState(() => _category = value ?? _category),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      key: ValueKey('gender-$_womenOnly'),
                      initialValue: _effectiveGender,
                      decoration: InputDecoration(
                        labelText: 'Gender target',
                        helperText: _womenOnly
                            ? '${garmentModelForTemplate(_garmentTemplate).label} is women only.'
                            : null,
                      ),
                      items: const [
                        DropdownMenuItem(value: 'women', child: Text('Women')),
                        DropdownMenuItem(value: 'men', child: Text('Men')),
                        DropdownMenuItem(
                          value: 'unisex',
                          child: Text('Unisex'),
                        ),
                      ],
                      onChanged: _womenOnly
                          ? null
                          : (value) => setState(
                              () => _genderTarget = value ?? _genderTarget,
                            ),
                    ),
                    const SizedBox(height: 14),
                    if (!_canUseFabric) ...[
                      DropdownButtonFormField<String>(
                        initialValue: _patternMode,
                        decoration: const InputDecoration(
                          labelText: 'Pattern mode',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'chest_graphic',
                            child: Text('Chest graphic'),
                          ),
                          DropdownMenuItem(
                            value: 'all_over_pattern',
                            child: Text('All-over pattern'),
                          ),
                          DropdownMenuItem(
                            value: 'solid',
                            child: Text('Solid fabric'),
                          ),
                        ],
                        onChanged: (value) => setState(
                          () => _patternMode = value ?? _patternMode,
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    DropdownButtonFormField<String>(
                      initialValue: _fitCut,
                      decoration: const InputDecoration(labelText: 'Fit cut'),
                      items: const [
                        DropdownMenuItem(
                          value: 'Fitted',
                          child: Text('Fitted'),
                        ),
                        DropdownMenuItem(
                          value: 'Regular',
                          child: Text('Regular'),
                        ),
                        DropdownMenuItem(
                          value: 'Relaxed',
                          child: Text('Relaxed'),
                        ),
                        DropdownMenuItem(
                          value: 'Oversized',
                          child: Text('Oversized'),
                        ),
                      ],
                      onChanged: (value) =>
                          setState(() => _fitCut = value ?? _fitCut),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: _impactTag,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Sustainability / impact tag',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'Local small-batch piece',
                          child: Text('Local small-batch piece'),
                        ),
                        DropdownMenuItem(
                          value: 'upcycled materials',
                          child: Text('Upcycled materials'),
                        ),
                        DropdownMenuItem(
                          value: 'natural materials',
                          child: Text('Natural materials'),
                        ),
                        DropdownMenuItem(
                          value: 'community made',
                          child: Text('Community made'),
                        ),
                      ],
                      onChanged: (value) =>
                          setState(() => _impactTag = value ?? _impactTag),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Made to order'),
                      subtitle: const Text(
                        'Produced after a shopper makes an inquiry.',
                      ),
                      value: _isMadeToOrder,
                      onChanged: (value) =>
                          setState(() => _isMadeToOrder = value),
                    ),
                    const SizedBox(height: 8),
                    _SizeChartBuilder(
                      // Starts again from the chart, without its sleeves.
                      key: ValueKey(selectedModel.hasSleeves),
                      hasSleeves: selectedModel.hasSleeves,
                      initialChart: _sizeChart,
                      onChanged: (chart) => _sizeChart = chart,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _descriptionController,
                      minLines: 3,
                      maxLines: 6,
                      decoration: const InputDecoration(
                        labelText: 'Description (optional)',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 22),
                    FilledButton.icon(
                      onPressed: _isUploading ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: ink,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 52),
                      ),
                      icon: _isUploading
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.cloud_upload_outlined),
                      label: Text(
                        _isUploading ? 'Uploading…' : 'Submit for review',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final invalidFields = _formKey.currentState!.validateGranularly();
    final thumbnail = _thumbnail;
    final front = _fabricMode ? _swatch : _front;
    final back = _fabricMode ? _swatch : _back;
    if (thumbnail == null) {
      _showMessage(context, 'Add a product photo for the shop thumbnail.');
      return;
    }
    if (front == null || back == null) {
      _showMessage(
        context,
        _fabricMode
            ? 'Add an image of the fabric.'
            : 'Add both the front and back artwork.',
      );
      return;
    }
    if (invalidFields.isNotEmpty) {
      await Scrollable.ensureVisible(
        invalidFields.first.context,
        // Leaves room above the field, or its border is cut off.
        alignment: 0.1,
        duration: const Duration(milliseconds: 300),
      );
      return;
    }

    final session = SessionScope.of(context);
    final userId = session.userId, brand = session.brand;
    if (userId == null || brand == null) {
      _showMessage(context, 'Create your brand before uploading designs.');
      return;
    }

    setState(() => _isUploading = true);
    try {
      await ClosetXRepository().createDesign(
        userId: userId,
        brand: brand,
        design: NewDesign(
          title: _titleController.text.trim(),
          description: _descriptionController.text.trim(),
          price: int.parse(_priceController.text.trim()),
          category: _effectiveCategory,
          shirtColorHex: _shirtColor,
          thumbnail: thumbnail,
          front: front,
          back: back,
          frontPrintAdjustment: _previewFrontAdjustment,
          backPrintAdjustment: _previewBackAdjustment,
          genderTarget: _effectiveGender,
          garmentTemplate: garmentModelForTemplate(
            _garmentTemplate,
          ).savedTemplate,
          patternMode: _effectivePatternMode,
          fitCut: _fitCut,
          impactTag: _impactTag,
          isMadeToOrder: _isMadeToOrder,
          sizeChart: _sizeChart,
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        _showMessage(
          context,
          isTransientNetworkError(error)
              ? '$connectionMessage Check My Designs before submitting again.'
              : _friendlyError(error),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }
}

class _SizeChartBuilder extends StatefulWidget {
  const _SizeChartBuilder({
    super.key,
    required this.hasSleeves,
    required this.initialChart,
    required this.onChanged,
  });

  final bool hasSleeves;
  final Map<String, GarmentSizeSpec> initialChart;
  final ValueChanged<Map<String, GarmentSizeSpec>> onChanged;

  @override
  State<_SizeChartBuilder> createState() => _SizeChartBuilderState();
}

class _SizeChartBuilderState extends State<_SizeChartBuilder> {
  static const _sizes = ['XS', 'S', 'M', 'L', 'XL', 'XXL'];
  late final _measurements = [
    ('Chest', 'chest'),
    ('Waist', 'waist'),
    ('Hips', 'hips'),
    ('Length', 'length'),
    if (widget.hasSleeves) ('Sleeve', 'sleeve'),
  ];
  static const _presets = {
    'Tops & Tees': {
      'XS': GarmentSizeSpec(
        chest: 84,
        waist: 68,
        hips: 90,
        length: 58,
        sleeve: 16,
      ),
      'S': GarmentSizeSpec(
        chest: 90,
        waist: 74,
        hips: 96,
        length: 60,
        sleeve: 17,
      ),
      'M': GarmentSizeSpec(
        chest: 96,
        waist: 80,
        hips: 102,
        length: 62,
        sleeve: 18,
      ),
      'L': GarmentSizeSpec(
        chest: 102,
        waist: 86,
        hips: 108,
        length: 64,
        sleeve: 19,
      ),
      'XL': GarmentSizeSpec(
        chest: 108,
        waist: 92,
        hips: 114,
        length: 66,
        sleeve: 20,
      ),
      'XXL': GarmentSizeSpec(
        chest: 114,
        waist: 98,
        hips: 120,
        length: 68,
        sleeve: 21,
      ),
    },
    'Dresses': {
      'XS': GarmentSizeSpec(chest: 84, waist: 68, hips: 92, length: 88),
      'S': GarmentSizeSpec(chest: 90, waist: 74, hips: 98, length: 90),
      'M': GarmentSizeSpec(chest: 96, waist: 80, hips: 104, length: 92),
      'L': GarmentSizeSpec(chest: 102, waist: 86, hips: 110, length: 94),
      'XL': GarmentSizeSpec(chest: 108, waist: 92, hips: 116, length: 96),
      'XXL': GarmentSizeSpec(chest: 114, waist: 98, hips: 122, length: 98),
    },
    // Lengths follow the 3D gowns, from the collar to just above the floor.
    'Gowns': {
      'XS': GarmentSizeSpec(chest: 84, waist: 68, hips: 92, length: 147),
      'S': GarmentSizeSpec(chest: 90, waist: 74, hips: 98, length: 148),
      'M': GarmentSizeSpec(chest: 96, waist: 80, hips: 104, length: 149),
      'L': GarmentSizeSpec(chest: 102, waist: 86, hips: 110, length: 150),
      'XL': GarmentSizeSpec(chest: 108, waist: 92, hips: 116, length: 151),
      'XXL': GarmentSizeSpec(chest: 114, waist: 98, hips: 122, length: 152),
    },
    'Skirts & Bottoms': {
      'XS': GarmentSizeSpec(waist: 68, hips: 92, length: 42),
      'S': GarmentSizeSpec(waist: 74, hips: 98, length: 44),
      'M': GarmentSizeSpec(waist: 80, hips: 104, length: 46),
      'L': GarmentSizeSpec(waist: 86, hips: 110, length: 48),
      'XL': GarmentSizeSpec(waist: 92, hips: 116, length: 50),
      'XXL': GarmentSizeSpec(waist: 98, hips: 122, length: 52),
    },
  };

  late final Map<String, Map<String, TextEditingController>> _controllers;
  String _selectedSize = 'M';
  String? _preset;

  @override
  void initState() {
    super.initState();
    _controllers = {
      for (final size in _sizes)
        size: {
          for (final field in _measurements)
            field.$2: TextEditingController(
              text: _format(_readSpec(widget.initialChart[size], field.$2)),
            ),
        },
    };
  }

  @override
  void dispose() {
    for (final row in _controllers.values) {
      for (final controller in row.values) {
        controller.dispose();
      }
    }
    super.dispose();
  }

  double? _readSpec(GarmentSizeSpec? spec, String key) => switch (key) {
    'chest' => spec?.chest,
    'waist' => spec?.waist,
    'hips' => spec?.hips,
    'length' => spec?.length,
    'sleeve' => spec?.sleeve,
    _ => null,
  };

  String _format(double? value) => value == null ? '' : '$value';

  void _applyPreset(String? preset) {
    if (preset == null) return;
    final chart = _presets[preset]!;
    setState(() {
      _preset = preset;
      for (final size in _sizes) {
        final spec = chart[size];
        for (final field in _measurements) {
          _controllers[size]![field.$2]!.text = _format(
            _readSpec(spec, field.$2),
          );
        }
      }
    });
    _notifyChart();
  }

  void _notifyChart() {
    final chart = <String, GarmentSizeSpec>{};
    for (final size in _sizes) {
      final values = {
        for (final field in _measurements)
          field.$2: double.tryParse(_controllers[size]![field.$2]!.text.trim()),
      };
      final spec = GarmentSizeSpec(
        chest: values['chest'],
        waist: values['waist'],
        hips: values['hips'],
        length: values['length'],
        sleeve: values['sleeve'],
      );
      if (values.values.any((value) => value != null)) chart[size] = spec;
    }
    widget.onChanged(chart);
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: line),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Size chart builder',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        const Text(
          'Garment measurements in cm. Choose a PH preset or enter your own.',
          style: TextStyle(color: muted, fontSize: 11),
        ),
        DropdownButton<String>(
          value: _preset,
          hint: const Text('Load PH Size Preset'),
          isExpanded: true,
          items: [
            for (final preset in _presets.keys)
              DropdownMenuItem(value: preset, child: Text(preset)),
          ],
          onChanged: _applyPreset,
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final size in _sizes)
              ChoiceChip(
                label: Text(size),
                selected: _selectedSize == size,
                onSelected: (_) => setState(() => _selectedSize = size),
              ),
          ],
        ),
        const SizedBox(height: 8),
        for (final field in _measurements)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              controller: _controllers[_selectedSize]![field.$2],
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: '${field.$1} · $_selectedSize (cm)',
                isDense: true,
              ),
              onChanged: (_) => _notifyChart(),
            ),
          ),
      ],
    ),
  );
}

class _ArtworkFitSlider extends StatelessWidget {
  const _ArtworkFitSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.valueLabel,
    required this.onChanged,
    this.resetValue,
  });

  final String label;
  final double value;

  /// Adds a small button that puts the slider back here.
  final double? resetValue;
  final double min;
  final double max;
  final int divisions;
  final String valueLabel;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: ink, fontSize: 12),
            ),
          ),
          Text(
            valueLabel,
            style: const TextStyle(
              color: muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (resetValue case final reset?)
            IconButton(
              tooltip: 'Reset ${label.toLowerCase()}',
              iconSize: 18,
              onPressed: value == reset ? null : () => onChanged(reset),
              icon: const Icon(Icons.restart_alt_rounded),
            ),
        ],
      ),
      Slider(
        value: value,
        min: min,
        max: max,
        divisions: divisions,
        onChanged: onChanged,
      ),
    ],
  );
}

/// Offers to cut the graphic out, and warns when the upload looks like a whole
/// garment. Never blocks the upload: a solid badge can look the same.
class _ArtworkBackgroundTools extends StatelessWidget {
  const _ArtworkBackgroundTools({
    required this.label,
    required this.looksLikeMockup,
    required this.onRemove,
  });

  final String label;
  final bool looksLikeMockup;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final button = TextButton.icon(
      onPressed: onRemove,
      icon: const Icon(Icons.auto_fix_high_rounded),
      label: Text('Remove shirt background ($label)'),
    );
    if (!looksLikeMockup) {
      return Align(alignment: Alignment.centerLeft, child: button);
    }
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Your $label artwork looks like a whole shirt or has a solid background. Its outline and seams would print on the 3D garment.',
            style: const TextStyle(color: ink, fontSize: 13, height: 1.45),
          ),
          button,
        ],
      ),
    );
  }
}

class _ArtworkPicker extends StatelessWidget {
  const _ArtworkPicker({
    required this.label,
    required this.image,
    required this.onTap,
    this.height = 150,
    this.cover = false,
  });

  final String label;
  final DesignImage? image;
  final VoidCallback onTap;
  final double height;

  /// Fill the box with the photo instead of fitting artwork inside it.
  final bool cover;

  @override
  Widget build(BuildContext context) {
    final image = this.image;
    return Semantics(
      button: true,
      label: image == null ? 'Add $label artwork' : 'Replace $label artwork',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: height,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (image != null && cover)
                Padding(
                  padding: const EdgeInsets.only(bottom: 34),
                  child: Image.memory(image.bytes, fit: BoxFit.cover),
                )
              else if (image != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 34),
                  child: Image.memory(image.bytes, fit: BoxFit.contain),
                )
              else
                const Center(
                  child: Icon(
                    Icons.add_photo_alternate_outlined,
                    color: muted,
                    size: 30,
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 10,
                child: Text(
                  image == null ? 'Add $label' : '$label · tap to replace',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _messageController = TextEditingController();
  final _repository = ClosetXRepository();
  int _rating = 5;
  bool _isSending = false;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final profile = SessionScope.of(context).profile;
    _nameController.text = profile?.fullName ?? '';
    _emailController.text = profile?.email ?? '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Share feedback')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
          children: [
            Text('Help us make ClosetX better.', style: headingStyle(26)),
            const SizedBox(height: 8),
            const Text(
              'Your feedback goes directly to the ClosetX team.',
              style: TextStyle(color: muted, fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: 22),
            DropdownButtonFormField<int>(
              initialValue: _rating,
              decoration: const InputDecoration(labelText: 'Your rating'),
              items: [
                for (var rating = 5; rating >= 1; rating--)
                  DropdownMenuItem(
                    value: rating,
                    child: Text('$rating ${rating == 1 ? 'star' : 'stars'}'),
                  ),
              ],
              onChanged: _isSending
                  ? null
                  : (rating) => setState(() => _rating = rating ?? _rating),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _messageController,
              minLines: 5,
              maxLines: 8,
              maxLength: 2000,
              decoration: const InputDecoration(
                labelText: 'Feedback',
                alignLabelWithHint: true,
                hintText: 'What is working well, or what could be improved?',
              ),
              validator: (value) {
                final message = value?.trim() ?? '';
                if (message.isEmpty) return 'Write a short message first.';
                if (message.length > 2000) {
                  return 'Keep it under 2,000 characters.';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _nameController,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'Name (optional)'),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email (optional)',
                helperText: 'Include an email if you would like a reply.',
              ),
              validator: (value) {
                final email = value?.trim() ?? '';
                if (email.isNotEmpty &&
                    !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                  return 'Enter a valid email address.';
                }
                return null;
              },
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _isSending ? null : _submit,
              style: FilledButton.styleFrom(
                backgroundColor: ink,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 52),
              ),
              icon: _isSending
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send_outlined),
              label: Text(_isSending ? 'Sending…' : 'Send feedback'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (!isSupabaseConfigured) {
      _showMessage(context, 'Feedback needs a configured ClosetX project.');
      return;
    }
    setState(() => _isSending = true);
    try {
      await _repository.submitFeedback(
        authorName: _nameController.text,
        authorEmail: _emailController.text,
        message: _messageController.text,
        rating: _rating,
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(
        const SnackBar(content: Text('Thanks for sharing your feedback.')),
      );
    } catch (error) {
      if (mounted) _showMessage(context, _friendlyError(error));
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }
}

class FitProfileScreen extends StatefulWidget {
  const FitProfileScreen({super.key});

  @override
  State<FitProfileScreen> createState() => _FitProfileScreenState();
}

class _FitProfileScreenState extends State<FitProfileScreen> {
  final _sizingService = SizingService();
  FitProfile? _profile;
  String? _userId;
  Object? _error;
  bool _loading = true;
  bool _saving = false;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _userId = SessionScope.of(context).userId;
    _load();
  }

  Future<void> _load() async {
    try {
      final profile = await _sizingService.loadFitProfile(userId: _userId);
      if (mounted) setState(() => _profile = profile);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit() async {
    final profile = await showModalBottomSheet<FitProfile>(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          FitProfileEditorSheet(initialProfile: _unsaved ?? _profile),
    );
    if (profile != null) await _save(profile);
  }

  /// Kept until saved, so reopening the editor does not lose the input.
  FitProfile? _unsaved;

  Future<void> _save(FitProfile profile) async {
    setState(() {
      _saving = true;
      _unsaved = profile;
    });
    try {
      await _sizingService.saveFitProfile(profile, userId: _userId);
      if (mounted) {
        setState(() {
          _profile = profile;
          _unsaved = null;
        });
      }
    } catch (error) {
      if (mounted) _showMessage(context, _friendlyError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('My Fit Profile')),
    body: Padding(
      padding: const EdgeInsets.all(20),
      child: _loading
          ? const ListSkeleton(
              count: 2,
              leading: null,
              lines: 3,
              padding: EdgeInsets.zero,
            )
          : _error != null
          ? ErrorState(
              title: 'Could not load fit profile',
              error: _error!,
              onRetry: () {
                setState(() {
                  _loading = true;
                  _error = null;
                });
                _load();
              },
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('A better fit, thoughtfully.', style: headingStyle(25)),
                const SizedBox(height: 8),
                const Text(
                  'Your measurements are used to estimate size matches. '
                  'Signed-in profiles are saved to your account; guest profiles '
                  'stay on this device.',
                  style: TextStyle(color: muted, height: 1.5),
                ),
                const SizedBox(height: 18),
                if (_profile == null || !_profile!.hasMeasurements)
                  const Text(
                    'No measurements saved yet.',
                    style: TextStyle(color: muted),
                  )
                else
                  Text(
                    [
                      if (_profile!.chestCm != null)
                        'Chest ${_profile!.chestCm} cm',
                      if (_profile!.waistCm != null)
                        'Waist ${_profile!.waistCm} cm',
                      if (_profile!.hipsCm != null)
                        'Hips ${_profile!.hipsCm} cm',
                      if (_profile!.heightCm != null)
                        'Height ${_profile!.heightCm} cm',
                    ].join(' · '),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _saving ? null : _edit,
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(_saving ? 'Saving…' : 'Set My Fit Profile'),
                ),
              ],
            ),
    ),
  );
}
