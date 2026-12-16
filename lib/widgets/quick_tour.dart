import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../state/session_store.dart';
import '../theme.dart';

typedef TourCard = ({IconData icon, String title, String text});

/// Who a Quick Tour is for. Whether it was seen is kept on this device only.
enum TourRole {
  guest([
    (
      icon: Icons.grid_view_rounded,
      title: 'Browse local designs',
      text:
          'Explore pieces from local designers in Discover and Browse. '
          'You don’t need an account.',
    ),
    (
      icon: Icons.view_in_ar_outlined,
      title: 'See it before you ask',
      text:
          'Open a design, then tap “View in 3D” to turn it around or '
          '“Try on” to wear it with your camera.',
    ),
    (
      icon: Icons.chat_bubble_outline_rounded,
      title: 'Talk to the designer',
      text:
          'Message designers as a guest. Sign in from Profile when you want '
          'to save pieces and build a Fitting List.',
    ),
  ]),
  shopper([
    (
      icon: Icons.view_in_ar_outlined,
      title: 'Try designs on',
      text:
          'Open a design, then tap “View in 3D” or “Try on” to see it with '
          'your camera in sizes S to XL.',
    ),
    (
      icon: Icons.bookmark_border_rounded,
      title: 'Keep your favourites',
      text:
          'Tap the bookmark to keep a piece in Saved. Use your Fitting List '
          'for pieces you want to ask about.',
    ),
    (
      icon: Icons.chat_bubble_outline_rounded,
      title: 'Stay close to designers',
      text:
          'Follow brands and message designers. Add your measurements in '
          'My Fit Profile to get size suggestions.',
    ),
  ]),
  designer([
    (
      icon: Icons.storefront_outlined,
      title: 'Set up your brand',
      text:
          'Once your application is approved, create your brand from Profile '
          'and add a logo.',
    ),
    (
      icon: Icons.checkroom_outlined,
      title: 'Upload your artwork',
      text:
          'In My Designs, tap “Upload design”. Choose a garment, add your '
          'artwork, and check it in 3D or on camera.',
    ),
    (
      icon: Icons.task_alt_rounded,
      title: 'Submit and connect',
      text:
          'An admin reviews each design before shoppers see it. Follow its '
          'status in My Designs and reply to shoppers in Messages.',
    ),
  ]);

  const TourRole(this.cards);

  final List<TourCard> cards;

  String get seenKey => 'closetx.tour_seen_$name';

  /// Null while the role is unknown. A reload can still hold the old role
  /// (a new Google designer starts as a shopper), so it counts as unknown.
  static TourRole? of(SessionStore session) {
    if (!session.isSignedIn) return guest;
    final profile = session.profile;
    if (profile == null || session.isLoading || session.loadError != null) {
      return null;
    }
    return profile.isDesigner ? designer : shopper;
  }
}

/// Shows the tour and remembers it as seen once finished or skipped.
Future<void> showQuickTour(BuildContext context, TourRole role) async {
  final closed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _QuickTourDialog(role),
  );
  if (closed != true) return;
  try {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(role.seenKey, true);
  } catch (error) {
    // The tour just shows again next time.
    debugPrint('Could not remember the Quick Tour: $error');
  }
}

class _QuickTourDialog extends StatefulWidget {
  const _QuickTourDialog(this.role);

  final TourRole role;

  @override
  State<_QuickTourDialog> createState() => _QuickTourDialogState();
}

class _QuickTourDialogState extends State<_QuickTourDialog> {
  final _pages = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _goTo(int index) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(index);
    } else {
      _pages.animateToPage(
        index,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _confirmSkip() async {
    final skip = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Skip Quick Tour?'),
        content: const Text('You can replay it anytime from your Profile.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep Viewing'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Skip Tour'),
          ),
        ],
      ),
    );
    if (skip == true && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final cards = widget.role.cards;
    final isFirst = _index == 0;
    final isLast = _index == cards.length - 1;
    return PopScope(
      canPop: false,
      // The phone's back button asks first, like Skip.
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmSkip();
      },
      child: Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          'QUICK TOUR · ${_index + 1} OF ${cards.length}',
                          style: const TextStyle(
                            color: accent,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.5,
                          ),
                        ),
                      ),
                    ),
                    // Keeps its space, so the last card does not jump.
                    _keepSpace(
                      visible: !isLast,
                      child: TextButton(
                        onPressed: _confirmSkip,
                        child: const Text('Skip'),
                      ),
                    ),
                  ],
                ),
                Flexible(
                  child: SizedBox(
                    height: 70 + MediaQuery.textScalerOf(context).scale(170),
                    child: PageView(
                      controller: _pages,
                      onPageChanged: (index) => setState(() => _index = index),
                      children: [for (final card in cards) _card(card)],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _keepSpace(
                        visible: !isFirst,
                        child: OutlinedButton(
                          onPressed: () => _goTo(_index - 1),
                          child: const Text('Back'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => isLast
                            ? Navigator.of(context).pop(true)
                            : _goTo(_index + 1),
                        child: Text(isLast ? 'Got it' : 'Next'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Hides a button, also from screen readers, without moving the others.
  Widget _keepSpace({required bool visible, required Widget child}) =>
      Visibility(
        visible: visible,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: child,
      );

  Widget _card(TourCard card) => Center(
    // Scrolls only when large text or a short screen needs it.
    child: SingleChildScrollView(
      child: Column(
        children: [
          CircleAvatar(
            radius: 34,
            backgroundColor: sage,
            child: Icon(card.icon, color: ink, size: 32),
          ),
          const SizedBox(height: 18),
          Text(
            card.title,
            textAlign: TextAlign.center,
            style: headingStyle(22),
          ),
          const SizedBox(height: 10),
          Text(
            card.text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: muted, fontSize: 14, height: 1.5),
          ),
        ],
      ),
    ),
  );
}
