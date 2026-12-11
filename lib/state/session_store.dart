import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/closetx_repository.dart';
import '../models/account.dart';
import '../supabase/supabase_config.dart';
import '../utils/network.dart';

class LoginFailure implements Exception {
  const LoginFailure({required this.status, required this.body});

  final int status;
  final Map<String, dynamic> body;

  int get remainingSeconds {
    final value = body['remainingSeconds'];
    return value is int
        ? value
        : value is num
        ? value.toInt()
        : 0;
  }

  int get attemptsLeft {
    final value = body['attemptsLeft'];
    return value is int
        ? value
        : value is num
        ? value.toInt()
        : 0;
  }

  int get nextLockSeconds {
    final value = body['nextLockSeconds'];
    return value is int
        ? value
        : value is num
        ? value.toInt()
        : 30;
  }
}

class SessionStore extends ChangeNotifier {
  SessionStore({ClosetXRepository? repository})
    : _repository = repository ?? ClosetXRepository() {
    // A failure here is retried by the next ensureGuestIdentity call.
    ensureGuestIdentity().ignore();
    final client = supabaseClient;
    if (client == null) return;
    _authSubscription = client.auth.onAuthStateChange.listen(
      (state) => _syncUser(state.session?.user),
      // A token refresh during a network switch; Supabase retries it itself.
      onError: (Object error) => debugPrint('Auth refresh failed: $error'),
    );
    _syncUser(client.auth.currentUser);
  }

  final ClosetXRepository _repository;
  StreamSubscription<AuthState>? _authSubscription;
  String? _userId;
  UserProfile? _profile;
  Brand? _brand;
  bool _isLoading = false;
  Object? _loadError;
  bool _needsGoogleRoleSelection = false;

  bool get isSignedIn => _userId != null;
  bool get isLoading => _isLoading;
  Object? get loadError => _loadError;
  String? get userId => _userId;
  UserProfile? get profile => _profile;
  Brand? get brand => _brand;
  bool get isDesigner => _profile?.isApprovedDesigner ?? false;
  bool get isShopper => _profile?.role == AccountRole.shopper;
  bool get needsGoogleRoleSelection => _needsGoogleRoleSelection;

  static const _guestNameKey = 'closetx.guest_name';
  static const _guestTokenKey = 'closetx.guest_token';
  Future<void>? _guestLoad;
  GuestIdentity? _guest;

  /// Null until loaded from the device.
  String? get guestName => _guest?.name;

  /// Loads this device's guest identity, creating it on first use.
  Future<GuestIdentity> ensureGuestIdentity() async {
    try {
      await (_guestLoad ??= _loadGuestIdentity());
    } catch (_) {
      _guestLoad = null;
      rethrow;
    }
    return _guest!;
  }

  Future<void> _loadGuestIdentity() async {
    final preferences = await SharedPreferences.getInstance();
    var name = preferences.getString(_guestNameKey);
    var token = preferences.getString(_guestTokenKey);
    final random = Random.secure();
    if (name == null) {
      name = 'guest${100000 + random.nextInt(900000)}';
      await preferences.setString(_guestNameKey, name);
    }
    if (token == null) {
      token = base64UrlEncode(List.generate(32, (_) => random.nextInt(256)));
      await preferences.setString(_guestTokenKey, token);
    }
    _guest = (token: token, name: name);
    if (!_disposed) notifyListeners();
  }

  Future<void> updateGuestDisplayName(String name) async {
    if (isSignedIn) {
      throw const AuthException('Only guests can change their guest name.');
    }
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 60) {
      throw ArgumentError.value(name, 'name', 'Use 1 to 60 characters.');
    }
    final guest = await ensureGuestIdentity();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_guestNameKey, trimmed);
    _guest = (token: guest.token, name: trimmed);
    notifyListeners();
  }

  Future<void> ensureProfileLoaded() async {
    if (_userId != null && _profile == null) await refresh();
  }

  Future<void> _syncUser(User? user) async {
    if (user?.id == _userId) return;
    _userId = user?.id;
    _needsGoogleRoleSelection =
        user != null &&
        (user.appMetadata['provider'] == 'google' ||
            user.identities?.any((identity) => identity.provider == 'google') ==
                true) &&
        user.userMetadata?['closetx_role_initialized'] != true;
    _profile = null;
    _brand = null;
    notifyListeners();
    if (user != null) await refresh();
  }

  /// Renames the signed-in account. Throws on failure; the old name stays.
  Future<void> updateFullName(String name) async {
    final profile = _profile;
    if (profile == null) throw StateError('No profile loaded.');
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 60) {
      throw ArgumentError.value(name, 'name', 'Use 1 to 60 characters.');
    }
    final updated = await _repository.updateFullName(profile.id, trimmed);
    if (_disposed || _profile?.id != updated.id) return;
    _profile = updated;
    notifyListeners();
  }

  /// Uploads a new profile photo for the signed-in account. Throws on
  /// failure, leaving the current photo in place.
  Future<void> updateProfilePhoto(DesignImage photo) async {
    final profile = _profile;
    if (profile == null) throw StateError('No profile loaded.');
    final updated = await _repository.updateProfilePhoto(
      profile: profile,
      photo: photo,
    );
    if (_disposed || _profile?.id != updated.id) return;
    _profile = updated;
    notifyListeners();
  }

  Future<void> refresh() async {
    final userId = _userId;
    if (userId == null) return;
    _isLoading = true;
    _loadError = null;
    notifyListeners();
    try {
      final profile = await _repository.loadProfile(userId);
      final brand = profile?.isApprovedDesigner == true
          ? await _repository.loadBrandFor(userId)
          : null;
      if (userId != _userId) return;
      _profile = profile;
      _brand = brand;
    } catch (error) {
      _loadError = error;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  SupabaseClient get _client {
    final client = supabaseClient;
    if (client == null) {
      throw const AuthException(
        'Supabase configuration is missing. Build with '
        '--dart-define-from-file=supabase.env.json before installing.',
      );
    }
    return client;
  }

  Future<void> signIn({required String email, required String password}) async {
    dynamic response;
    try {
      response = await _client.functions.invoke(
        'login-with-lockout',
        body: {'email': email, 'password': password},
      );
    } catch (error) {
      // Network errors have none of the fields read below.
      if (isTransientNetworkError(error)) {
        throw const LoginFailure(status: 0, body: {});
      }
      final dynamic exception = error;
      final dynamic statusValue = exception.status ?? exception.statusCode;
      final int status = statusValue is int
          ? statusValue
          : statusValue is num
          ? statusValue.toInt()
          : 0;
      final details = exception.details;
      final context = exception.context;
      Map<String, dynamic> body = const {};
      if (details is Map) {
        body = Map<String, dynamic>.from(details);
      } else if (details is String) {
        try {
          final decoded = jsonDecode(details);
          if (decoded is Map) body = Map<String, dynamic>.from(decoded);
          if (decoded is String) body = {'error': decoded};
        } catch (_) {
          if (details.trim().isNotEmpty) {
            body = {'error': details.trim()};
          }
        }
        if (body.isEmpty && details.trim().isNotEmpty) {
          body = {'error': details.trim()};
        }
      }
      if (body.isEmpty && context is Map) {
        body = Map<String, dynamic>.from(context);
      }
      if (body.isEmpty && exception.reasonPhrase is String) {
        final reasonPhrase = exception.reasonPhrase as String;
        if (reasonPhrase.trim().isNotEmpty) {
          body = {'error': reasonPhrase.trim()};
        }
      }
      throw LoginFailure(status: status, body: body);
    }

    if (response.status < 200 || response.status >= 300) {
      final body = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : const <String, dynamic>{};
      throw LoginFailure(status: response.status as int, body: body);
    }
    final body = response.data is Map ? response.data as Map : const {};
    final accessToken = body['accessToken'];
    final refreshToken = body['refreshToken'];
    if (accessToken is! String || refreshToken is! String) {
      throw const AuthException('Invalid email or password');
    }
    await _client.auth.setSession(refreshToken);
    await _syncUser(_client.auth.currentUser);
    await ensureProfileLoaded();
  }

  /// Calls an account Edge Function and returns its JSON body. invoke()
  /// throws on error replies, so their server message (rate limit, expired
  /// link, ...) is rethrown as an [AuthException] instead of being lost.
  /// Network failures are left as they are for the usual connection message.
  Future<Map<dynamic, dynamic>> _invokeAccountFunction(
    String function,
    Map<String, dynamic> body, {
    required String fallbackError,
  }) async {
    final FunctionResponse response;
    try {
      response = await _client.functions.invoke(function, body: body);
    } on FunctionsHttpException catch (error) {
      final details = error.details;
      final message = details is Map ? details['error'] : null;
      throw AuthException(
        message is String && message.isNotEmpty ? message : fallbackError,
      );
    }
    return response.data is Map ? response.data as Map : const {};
  }

  Future<String> requestPasswordReset({required String email}) async {
    final body = await _invokeAccountFunction('password-security', {
      'action': 'forgot',
      'email': email,
    }, fallbackError: 'Could not process the password reset request.');
    return body['message'] is String
        ? body['message'] as String
        : 'If this account exists, a reset link has been sent';
  }

  Future<void> resetPassword({
    required String token,
    required String password,
  }) async {
    await _invokeAccountFunction('password-security', {
      'action': 'reset',
      'token': token,
      'password': password,
      'confirmPassword': password,
    }, fallbackError: 'Could not update the password.');
  }

  Future<void> signInWithGoogle() async {
    await _client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: kIsWeb ? closetxWebUrl : 'closetx://login-callback/',
      authScreenLaunchMode: LaunchMode.externalApplication,
    );
  }

  Future<void> chooseGoogleRole(AccountRole role) async {
    if (!_needsGoogleRoleSelection || _userId == null) {
      throw const AuthException('This Google account has already been set up.');
    }
    if (role == AccountRole.designer) {
      await _client.rpc(
        'set_initial_google_role',
        params: {'new_role': role.name},
      );
    }
    await _client.auth.updateUser(
      UserAttributes(data: {'closetx_role_initialized': true}),
    );
    _needsGoogleRoleSelection = false;
    await refresh();
    notifyListeners();
  }

  /// Signs up a designer applicant (profile starts `pending`). Returns
  /// whether they are signed in now; false means Supabase emailed a
  /// confirmation link (Confirm email on) and they log in after opening it.
  Future<bool> signUp({
    required String email,
    required String password,
    required String fullName,
  }) => _signUp(email, password, fullName, AccountRole.designer);

  /// Signs up a shopper; see [signUp].
  Future<bool> signUpShopper({
    required String email,
    required String password,
    required String fullName,
  }) => _signUp(email, password, fullName, AccountRole.shopper);

  // Supabase Auth sends the confirmation email itself (custom SMTP), and the
  // create_closetx_profile trigger reads role/full_name from this metadata.
  // An address that already has an account gets the same reply and no
  // session, so sign-up cannot be used to find out who is registered.
  Future<bool> _signUp(
    String email,
    String password,
    String fullName,
    AccountRole role,
  ) async {
    final response = await _client.auth.signUp(
      email: email,
      password: password,
      data: {'full_name': fullName, 'role': role.name},
      emailRedirectTo: kIsWeb ? closetxWebUrl : 'closetx://login-callback/',
    );
    final session = response.session;
    if (session == null) return false;
    await _syncUser(session.user);
    await ensureProfileLoaded();
    return true;
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
    await _syncUser(null);
  }

  Future<void> saveBrand({
    required String name,
    required String bio,
    required String location,
    DesignImage? logo,
    String? instagramUrl,
    String? facebookUrl,
    String? externalShopUrl,
  }) async {
    final userId = _userId;
    if (userId == null) throw const AuthException('Sign in first.');
    _brand = await _repository.saveBrand(
      userId: userId,
      existing: _brand,
      name: name,
      bio: bio,
      location: location,
      logo: logo,
      instagramUrl: instagramUrl,
      facebookUrl: facebookUrl,
      externalShopUrl: externalShopUrl,
    );
    notifyListeners();
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _authSubscription?.cancel();
    super.dispose();
  }
}

class SessionScope extends InheritedNotifier<SessionStore> {
  const SessionScope({
    required SessionStore store,
    required super.child,
    super.key,
  }) : super(notifier: store);

  static SessionStore of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<SessionScope>();
    assert(scope != null, 'SessionScope is missing above this context.');
    return scope!.notifier!;
  }
}
