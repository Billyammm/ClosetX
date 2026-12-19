import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/account_screens.dart';
import 'screens/closet_screens.dart';
import 'screens/discover_screen.dart';
import 'screens/messaging_screens.dart';
import 'state/closet_store.dart';
import 'state/session_store.dart';
import 'theme.dart';
import 'widgets/quick_tour.dart';

class ClosetXApp extends StatefulWidget {
  const ClosetXApp({@visibleForTesting this.launchUri, super.key});

  /// Replaces [Uri.base] in tests.
  final Uri? launchUri;

  @override
  State<ClosetXApp> createState() => _ClosetXAppState();
}

class _ClosetXAppState extends State<ClosetXApp> {
  late final ClosetStore _store = ClosetStore(garments: const []);
  late final SessionStore _session = SessionStore();

  /// Everyone starts on Discover, as a guest when signed out. Only a password
  /// reset link opens the sign-in screen first, since the form is there.
  late bool _browsing = !(widget.launchUri ?? Uri.base).queryParameters
      .containsKey('token');

  @override
  void dispose() {
    _store.dispose();
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SessionScope(
      store: _session,
      child: ClosetStoreScope(
        store: _store,
        child: MaterialApp(
          title: 'ClosetX',
          debugShowCheckedModeBanner: false,
          theme: buildClosetTheme(),
          // One builder decides the root, so a Google sign-in started while
          // browsing as a guest still reaches the role choice.
          home: AnimatedBuilder(
            animation: _session,
            builder: (context, _) {
              if (!_session.isSignedIn && !_browsing) {
                return LoginScreen(
                  onContinue: () => setState(() => _browsing = true),
                );
              }
              return _session.isSignedIn && _session.needsGoogleRoleSelection
                  ? const GoogleRoleSetupScreen()
                  : const ClosetShell();
            },
          ),
        ),
      ),
    );
  }
}

class ClosetShell extends StatefulWidget {
  const ClosetShell({super.key});

  @override
  State<ClosetShell> createState() => _ClosetShellState();
}

class _ClosetShellState extends State<ClosetShell> {
  final _pages = PageController();
  int _selectedIndex = 0;

  /// Tab labels from the last build, to keep the same tab when they change.
  List<String> _labels = const [];

  /// The inbox is built on first visit, so its stream does not start early.
  bool _inboxOpened = false;

  /// Tours already started in this run, so none shows twice.
  final _toursStarted = <TourRole>{};

  // Runs again when the session changes or a page above the tabs closes.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final role = _tourRole();
    if (role != null) _showTourOnce(role);
  }

  /// Null while the role is loading or another page or dialog is on top.
  TourRole? _tourRole() {
    final role = TourRole.of(SessionScope.of(context));
    return ModalRoute.isCurrentOf(context) == true ? role : null;
  }

  Future<void> _showTourOnce(TourRole role) async {
    if (_toursStarted.contains(role)) return;
    final bool seen;
    try {
      final preferences = await SharedPreferences.getInstance();
      seen = preferences.getBool(role.seenKey) ?? false;
    } catch (error) {
      debugPrint('Could not check the Quick Tour: $error');
      return;
    }
    // The account or page may have changed while reading.
    if (!mounted || _tourRole() != role || !_toursStarted.add(role) || seen) {
      return;
    }
    await showQuickTour(context, role);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _select(int index, int inboxIndex) {
    if (index == _selectedIndex) return;
    final adjacent = (index - _selectedIndex).abs() == 1;
    setState(() {
      _selectedIndex = index;
      if (index == inboxIndex) _inboxOpened = true;
    });
    if (!_pages.hasClients) return;
    // Jumping skips the tabs in between, so they are not built for nothing.
    if (adjacent) {
      _pages.animateToPage(
        index,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      _pages.jumpToPage(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final isDesigner = session.profile?.isDesigner == true;
    // A new account restarts the inbox and badge streams.
    final account = ValueKey('${session.userId}-$isDesigner');
    final pages = [
      const DiscoverScreen(),
      if (isDesigner) const CommunityDesignsScreen(),
      isDesigner
          ? const DesignerStudioScreen()
          : const SearchScreen(isBrowse: true),
      if (!isDesigner) const SavedScreen(),
      _inboxOpened ? InboxScreen(key: account) : const SizedBox.shrink(),
      const ProfileScreen(),
    ];
    final inboxIndex = pages.length - 2;
    final destinations = [
      const NavigationDestination(
        icon: Icon(Icons.grid_view_rounded),
        label: 'Discover',
      ),
      if (isDesigner)
        const NavigationDestination(
          icon: Icon(Icons.groups_2_outlined),
          label: 'Community',
        ),
      NavigationDestination(
        icon: Icon(
          isDesigner ? Icons.checkroom_outlined : Icons.search_rounded,
        ),
        label: isDesigner ? 'My Designs' : 'Browse',
      ),
      if (!isDesigner)
        const NavigationDestination(
          icon: Icon(Icons.bookmark_border_rounded),
          label: 'Saved',
        ),
      NavigationDestination(
        // One icon for both states, so the badge keeps one stream.
        icon: InboxNavIcon(
          key: account,
          icon: Icons.chat_bubble_outline_rounded,
        ),
        label: 'Messages',
      ),
      const NavigationDestination(
        icon: Icon(Icons.person_outline_rounded),
        label: 'Profile',
      ),
    ];
    final labels = [for (final d in destinations) d.label];
    // The tab set changes when a designer profile loads: stay on the same
    // tab by name, or go to Discover if it no longer exists (e.g. Saved).
    if (!listEquals(labels, _labels)) {
      if (_labels.isNotEmpty) {
        final kept = labels.indexOf(_labels[_selectedIndex]);
        _selectedIndex = kept < 0 ? 0 : kept;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_pages.hasClients) _pages.jumpToPage(_selectedIndex);
        });
      }
      _labels = labels;
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: NotificationListener<ShowTabNotification>(
          onNotification: (notification) {
            final index = labels.indexOf(notification.tab);
            if (index >= 0) _select(index, inboxIndex);
            return true;
          },
          child: PageView(
            controller: _pages,
            onPageChanged: (index) => setState(() {
              _selectedIndex = index;
              if (index == inboxIndex) _inboxOpened = true;
            }),
            children: [
              for (final page in pages)
                // Keyed by type, so a role change does not reuse the
                // wrong page's state.
                _KeepAlivePage(key: ValueKey(page.runtimeType), child: page),
            ],
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => _select(index, inboxIndex),
        destinations: destinations,
      ),
    );
  }
}

/// Keeps a visited tab's scroll position and loaded data while swiping.
class _KeepAlivePage extends StatefulWidget {
  const _KeepAlivePage({required this.child, super.key});

  final Widget child;

  @override
  State<_KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<_KeepAlivePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
