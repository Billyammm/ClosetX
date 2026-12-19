import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:closetx/app.dart' show ClosetShell;
import 'package:closetx/main.dart';
import 'package:closetx/models/account.dart';
import 'package:closetx/screens/account_screens.dart';
import 'package:closetx/state/closet_store.dart';
import 'package:closetx/state/session_store.dart';
import 'package:closetx/supabase/supabase_config.dart';

/// A signed-in account whose profile arrives when the test says so.
class _FakeSession extends SessionStore {
  bool signedIn = true;
  bool loading = true;
  UserProfile? account;

  @override
  bool get isSignedIn => signedIn;
  @override
  bool get isLoading => loading;
  @override
  UserProfile? get profile => account;
  @override
  bool get isShopper => account?.role == AccountRole.shopper;
  @override
  Future<void> ensureProfileLoaded() async {}

  void update(void Function() change) {
    change();
    notifyListeners();
  }
}

UserProfile _profile(AccountRole role, {String status = 'approved'}) =>
    UserProfile(
      id: 'u',
      email: 'ana@example.com',
      fullName: 'Ana',
      role: role,
      designerStatus: status,
    );

const _seenAll = {
  'closetx.tour_seen_guest': true,
  'closetx.tour_seen_shopper': true,
  'closetx.tour_seen_designer': true,
};

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    if (isSupabaseConfigured) await initializeSupabase();
  });
  // The Quick Tour tests below clear this to see the tour.
  setUp(() => SharedPreferences.setMockInitialValues(_seenAll));

  testWidgets('sign in offers email/password and Google', (tester) async {
    final session = _FakeSession()..signedIn = false;
    addTearDown(session.dispose);
    await tester.pumpWidget(
      SessionScope(
        store: session,
        child: MaterialApp(home: LoginScreen(onContinue: () {})),
      ),
    );

    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Email address'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
  });

  testWidgets('new accounts can choose shopper or designer signup', (
    tester,
  ) async {
    await tester.pumpWidget(const ClosetXApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('New to ClosetX? Create an account'));
    await tester.tap(find.text('New to ClosetX? Create an account'));
    await tester.pumpAndSettle();
    expect(find.text('How will you use ClosetX?'), findsOneWidget);

    await tester.tap(find.text('Designer'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Create a designer account to set up your brand and upload your designs.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Already have an account? Sign in'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('New to ClosetX? Create an account'));
    await tester.tap(find.text('New to ClosetX? Create an account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shopper'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Create a shopper account to save designs and keep your favourites together.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a signed-out launch opens Discover, with sign-in one tap away', (
    tester,
  ) async {
    await tester.pumpWidget(const ClosetXApp());
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.text('Find your next\nfavourite.'), findsOneWidget);

    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);

    await tester.ensureVisible(find.text('Continue browsing as a guest'));
    await tester.tap(find.text('Continue browsing as a guest'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.text('Find your next\nfavourite.'), findsOneWidget);
  });

  testWidgets('a password reset link still opens the sign-in screen', (
    tester,
  ) async {
    await tester.pumpWidget(
      ClosetXApp(launchUri: Uri.parse('https://example.com/?token=abc')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(ClosetShell), findsNothing);
  });

  testWidgets('the Discover header fits a narrow phone with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(const ClosetXApp());
    await tester.pumpAndSettle();
    tester.takeException(); // Only the header is checked here.

    expect(find.text('Sign in').hitTestable(), findsOneWidget);
    expect(
      tester.getRect(find.byTooltip('Fitting List')).right,
      lessThanOrEqualTo(320),
    );
  });

  // The tab PageView is a horizontal Scrollable too; Discover scrolls down.
  final verticalScrollable = find
      .byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      )
      .first;

  testWidgets('ClosetX showroom and navigation render', (tester) async {
    await tester.pumpWidget(const ClosetXApp());
    await tester.pumpAndSettle();

    expect(find.text('Find your next\nfavourite.'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Featured designs'),
      300,
      scrollable: verticalScrollable,
    );
    expect(find.text('Featured designs'), findsOneWidget);
    if (!isSupabaseConfigured) {
      await tester.scrollUntilVisible(
        find.text('No designs available yet'),
        300,
        scrollable: verticalScrollable,
      );
      expect(find.text('No designs available yet'), findsOneWidget);
      expect(find.textContaining('dart-define-from-file'), findsNothing);
    }
    expect(find.text('Discover'), findsOneWidget);

    await tester.tap(find.text('Our local edit'));
    await tester.pumpAndSettle();

    expect(find.text('A little more\nthoughtful.'), findsOneWidget);
    expect(find.text('Made by local designers'), findsOneWidget);
  });

  testWidgets('saved tab shows an empty state initially', (tester) async {
    await tester.pumpWidget(const ClosetXApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Saved'));
    await tester.pumpAndSettle();

    expect(find.text('Saved pieces'), findsOneWidget);
    expect(find.text('Your edit is waiting'), findsOneWidget);
  });

  int selectedTab(WidgetTester tester) =>
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

  testWidgets('swiping moves between tabs and updates the bar', (tester) async {
    await tester.pumpWidget(const ClosetXApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Browse'));
    await tester.pumpAndSettle();
    expect(selectedTab(tester), 1);

    await tester.fling(find.byType(PageView), const Offset(-400, 0), 1500);
    await tester.pumpAndSettle();
    expect(selectedTab(tester), 2);
    expect(find.text('Your edit is waiting'), findsOneWidget);

    await tester.fling(find.byType(PageView), const Offset(400, 0), 1500);
    await tester.pumpAndSettle();
    expect(selectedTab(tester), 1);
  });

  testWidgets('Saved pieces in Profile opens the Saved tab', (tester) async {
    await tester.pumpWidget(const ClosetXApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Saved pieces'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Saved pieces'));
    await tester.pumpAndSettle();

    expect(selectedTab(tester), 2);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Your edit is waiting'), findsOneWidget);
  });

  group('Quick Tour', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<bool?> seen(String role) async =>
        (await SharedPreferences.getInstance()).getBool(
          'closetx.tour_seen_$role',
        );

    Future<void> enterAsGuest(WidgetTester tester) async {
      await tester.pumpWidget(const ClosetXApp());
      await tester.pumpAndSettle();
    }

    Future<_FakeSession> openShell(WidgetTester tester) async {
      final session = _FakeSession();
      final store = ClosetStore(garments: const []);
      addTearDown(session.dispose);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        SessionScope(
          store: session,
          child: ClosetStoreScope(
            store: store,
            child: const MaterialApp(home: ClosetShell()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return session;
    }

    testWidgets('a guest can go through it once and replay it', (tester) async {
      await enterAsGuest(tester);
      expect(find.text('Browse local designs'), findsOneWidget);
      expect(find.text('Back').hitTestable(), findsNothing);

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('See it before you ask'), findsOneWidget);
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Browse local designs'), findsOneWidget);

      for (var i = 0; i < 2; i++) {
        await tester.fling(
          find.byType(PageView).last,
          const Offset(-300, 0),
          1500,
        );
        await tester.pumpAndSettle();
      }
      expect(find.text('Talk to the designer'), findsOneWidget);
      expect(find.text('Skip').hitTestable(), findsNothing);
      expect(await seen('guest'), isNull);
      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(await seen('guest'), isTrue);
      expect(await seen('shopper'), isNull);
      expect(await seen('designer'), isNull);

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Replay Tour'),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Replay Tour'));
      await tester.pumpAndSettle();
      expect(find.text('Browse local designs'), findsOneWidget);
    });

    testWidgets('Skip asks first and only then counts as seen', (tester) async {
      await enterAsGuest(tester);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(find.text('Skip Quick Tour?'), findsOneWidget);
      expect(
        find.text('You can replay it anytime from your Profile.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Keep Viewing'));
      await tester.pumpAndSettle();
      // Back on the same card, nothing saved.
      expect(find.text('Skip Quick Tour?'), findsNothing);
      expect(find.text('See it before you ask').hitTestable(), findsOneWidget);
      expect(await seen('guest'), isNull);

      // The phone's back button asks the same question.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Skip Quick Tour?'), findsOneWidget);
      expect(await seen('guest'), isNull);
      await tester.tap(find.text('Skip Tour'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(await seen('guest'), isTrue);
      expect(await seen('shopper'), isNull);
    });

    testWidgets('the guest tour waits while the sign-in page is open', (
      tester,
    ) async {
      final session = await openShell(tester);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const Text('Login page')),
      );
      await tester.pumpAndSettle();
      session.update(() => session.signedIn = false);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);

      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text('Browse local designs'), findsOneWidget);
    });

    testWidgets('a signed-in launch never shows the guest tour or Sign in', (
      tester,
    ) async {
      final session = await openShell(tester);
      session.update(() {
        session.account = _profile(AccountRole.shopper);
        session.loading = false;
      });
      await tester.pumpAndSettle();
      expect(find.text('Browse local designs'), findsNothing);
      expect(find.text('Try designs on'), findsOneWidget);
      expect(find.text('Sign in'), findsNothing);
    });

    testWidgets('a tour already seen does not open', (tester) async {
      SharedPreferences.setMockInitialValues(_seenAll);
      await enterAsGuest(tester);
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('a pending designer waits for the role, never the guest tour', (
      tester,
    ) async {
      final session = await openShell(tester);
      expect(find.byType(Dialog), findsNothing);

      // A new Google designer is a shopper until the profile reloads.
      session.update(() => session.account = _profile(AccountRole.shopper));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);

      session.update(() {
        session.account = _profile(AccountRole.designer, status: 'pending');
        session.loading = false;
      });
      await tester.pumpAndSettle();
      expect(find.text('Set up your brand'), findsOneWidget);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skip Tour'));
      await tester.pumpAndSettle();
      expect(await seen('designer'), isTrue);
      expect(await seen('guest'), isNull);
      expect(await seen('shopper'), isNull);
    });

    testWidgets('the shopper tour waits until the page above closes', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'closetx.tour_seen_guest': true});
      final session = await openShell(tester);
      session.update(() => session.signedIn = false);
      await tester.pumpAndSettle();

      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const Text('Login page')),
      );
      await tester.pumpAndSettle();
      session.update(() {
        session.signedIn = true;
        session.account = _profile(AccountRole.shopper);
        session.loading = false;
      });
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);

      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text('Try designs on'), findsOneWidget);
    });

    testWidgets('the Profile note tells shoppers what is kept', (tester) async {
      SharedPreferences.setMockInitialValues(_seenAll);
      final session = await openShell(tester);
      session.update(() {
        session.account = _profile(AccountRole.shopper);
        session.loading = false;
      });
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(
          'Saved pieces are kept in your account. Your Fitting List is kept '
          'for this session only.',
        ),
        100,
        scrollable: find.byType(Scrollable).last,
      );
    });

    testWidgets('it fits a small phone with large text', (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final session = await openShell(tester);
      tester.takeException(); // Only the tour is checked here.
      for (final role in AccountRole.values) {
        session.update(() {
          session.account = _profile(role);
          session.loading = false;
        });
        await tester.pumpAndSettle();
        expect(find.text('Next').hitTestable(), findsOneWidget);
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Got it'));
        await tester.pumpAndSettle();
      }
    });
  });
}
