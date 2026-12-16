import 'package:closetx/data/closetx_repository.dart';
import 'package:closetx/models/account.dart';
import 'package:closetx/models/garment.dart';
import 'package:closetx/screens/brand_profile_screen.dart';
import 'package:closetx/screens/closet_screens.dart';
import 'package:closetx/screens/messaging_screens.dart';
import 'package:closetx/state/closet_store.dart';
import 'package:closetx/state/session_store.dart';
import 'package:closetx/widgets/closet_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _BrandRepository extends ClosetXRepository {
  @override
  Future<Brand> loadBrandProfile(String brandId, {String? userId}) async =>
      Brand(id: brandId, name: 'Loom', bio: '', location: '', ownerId: 'o');

  @override
  Future<List<Garment>> loadPublishedDesigns({String? brandId}) async =>
      const [];
}

/// Fails the first brand load, then succeeds.
class _FlakyBrandRepository extends _BrandRepository {
  var calls = 0;

  @override
  Future<Brand> loadBrandProfile(String brandId, {String? userId}) async {
    if (calls++ == 0) throw StateError('offline');
    return super.loadBrandProfile(brandId, userId: userId);
  }
}

void main() {
  testWidgets('a failed brand load shows an error, and Retry loads it', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final session = SessionStore();
    final store = ClosetStore(garments: const []);
    addTearDown(session.dispose);
    addTearDown(store.dispose);
    final repository = _FlakyBrandRepository();

    await tester.pumpWidget(
      SessionScope(
        store: session,
        child: ClosetStoreScope(
          store: store,
          child: MaterialApp(
            home: BrandProfileScreen(brandId: 'b', repository: repository),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Could not load this brand'), findsOneWidget);
    expect(find.textContaining('offline'), findsNothing);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Could not load this brand'), findsNothing);
    expect(find.text('Loom'), findsWidgets);
    expect(repository.calls, 2);
  });

  testWidgets('a guest sees their name and can change it', (tester) async {
    SharedPreferences.setMockInitialValues({
      'closetx.guest_name': 'guest123456',
    });
    final session = SessionStore();
    addTearDown(session.dispose);

    await tester.pumpWidget(
      SessionScope(
        store: session,
        child: const MaterialApp(home: Scaffold(body: GuestNameBar())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chatting as guest123456'), findsOneWidget);

    await tester.tap(find.text('Change name'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Mia');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Chatting as Mia'), findsOneWidget);
  });

  testWidgets('a guest profile has one header card and no inbox tile', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'closetx.guest_name': 'guest123456',
    });
    final session = SessionStore();
    final store = ClosetStore(garments: const []);
    addTearDown(session.dispose);
    addTearDown(store.dispose);

    await tester.pumpWidget(
      SessionScope(
        store: session,
        child: ClosetStoreScope(
          store: store,
          child: const MaterialApp(home: Scaffold(body: ProfileScreen())),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('guest123456'), findsOneWidget);
    expect(find.text('Guest'), findsOneWidget);
    expect(find.text('Guest session · Saved on this device'), findsOneWidget);
    expect(find.text('Sign in or create account'), findsOneWidget);
    expect(find.text('Inbox / Messages'), findsNothing);
    expect(find.textContaining('Chatting as'), findsNothing);
    for (final option in [
      'My Fit Profile',
      'Saved pieces',
      'Fitting List',
      'Our local edit',
      'Share feedback',
      'Replay Tour',
      'Sign in to save pieces and build a Fitting List.',
    ]) {
      await tester.scrollUntilVisible(find.text(option), 100);
      expect(find.text(option), findsOneWidget);
    }

    await tester.scrollUntilVisible(find.text('guest123456'), -100);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Change guest name'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Mia');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Mia'), findsOneWidget);
  });

  testWidgets('only a brand tag with a brand is tappable', (tester) async {
    Garment garment(String? brandId) => Garment(
      id: 'g',
      name: 'Tee',
      designer: 'Studio',
      price: 1,
      category: 'T-Shirts',
      imageUrl: '',
      color: Colors.white,
      impact: '',
      description: '',
      brandId: brandId,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              BrandTag(garment: garment(null)),
              BrandTag(garment: garment('b')),
            ],
          ),
        ),
      ),
    );

    expect(find.byType(InkWell), findsOneWidget);
  });

  testWidgets('brand header: name, then small designer byline, then meta', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const longName = 'Lumban Embroidery House and Atelier Collective Studio';
    const brand = Brand(
      id: 'b',
      name: longName,
      bio: '',
      location: 'Lumban, Laguna, Calabarzon, Philippines',
      followerCount: 1,
      designerName: 'Maria Clara de los Santos-Villanueva',
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.all(20),
            child: Row(
              children: [
                SizedBox(width: 64),
                SizedBox(width: 14),
                Expanded(child: BrandHeaderTitle(brand: brand)),
              ],
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    final title = tester.getTopLeft(find.text(longName));
    final designer = tester.getTopLeft(
      find.text('Maria Clara de los Santos-Villanueva'),
    );
    final meta = tester.getTopLeft(
      find.text('1 follower · Lumban, Laguna, Calabarzon, Philippines'),
    );
    expect(title.dy, lessThan(designer.dy));
    expect(designer.dy, lessThan(meta.dy));

    final avatar = tester.getSize(find.byType(CircleAvatar));
    expect(avatar.width, 24);
    expect(find.text('M'), findsOneWidget);
    final nameStyle = tester
        .widget<Text>(find.text('Maria Clara de los Santos-Villanueva'))
        .style!;
    expect(nameStyle.fontSize, lessThan(24));
  });

  testWidgets('brand header has no byline without designer info', (
    tester,
  ) async {
    const brand = Brand(id: 'b', name: 'Habi', bio: '', location: '');
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: BrandHeaderTitle(brand: brand)),
      ),
    );
    expect(find.byType(CircleAvatar), findsNothing);
    expect(find.text('0 followers'), findsOneWidget);
  });

  testWidgets('a guest tapping the release bell is asked to sign in', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final session = SessionStore();
    final store = ClosetStore(garments: const []);
    addTearDown(session.dispose);
    addTearDown(store.dispose);

    await tester.pumpWidget(
      SessionScope(
        store: session,
        child: ClosetStoreScope(
          store: store,
          child: MaterialApp(
            home: BrandProfileScreen(
              brandId: 'b',
              repository: _BrandRepository(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.notifications_none_rounded), findsOneWidget);
    await tester.tap(find.byTooltip('Get alerts for new releases'));
    await tester.pump();
    expect(
      find.text('Sign in to get alerts for new releases.'),
      findsOneWidget,
    );
    expect(find.widgetWithText(SnackBarAction, 'Sign in'), findsOneWidget);
    // Nothing changed for the guest.
    expect(store.brandProfile('b')!.releaseAlerts, isFalse);
  });

  testWidgets('the release bell is filled when alerts are on', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final session = SessionStore();
    final store = ClosetStore(garments: const []);
    addTearDown(session.dispose);
    addTearDown(store.dispose);

    await tester.pumpWidget(
      SessionScope(
        store: session,
        child: ClosetStoreScope(
          store: store,
          child: MaterialApp(
            home: BrandProfileScreen(
              brandId: 'b',
              repository: _BrandRepository(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    store.setBrandProfile(
      store.brandProfile('b')!.copyWith(isFollowing: true, releaseAlerts: true),
    );
    await tester.pump();

    expect(find.byIcon(Icons.notifications_active_rounded), findsOneWidget);
    expect(find.byTooltip('Turn off new release alerts'), findsOneWidget);
  });

  test(
    'release alerts follow the brand, revert on failure, end on unfollow',
    () async {
      final store = ClosetStore(garments: const []);
      addTearDown(store.dispose);
      store.setBrandProfile(
        const Brand(
          id: 'b',
          name: 'B',
          bio: '',
          location: '',
          followerCount: 2,
        ),
      );

      await store.toggleReleaseAlertsOptimistic('b', (
        enabled,
        wasFollowing,
      ) async {
        expect(enabled, isTrue);
        expect(wasFollowing, isFalse);
      });
      var brand = store.brandProfile('b')!;
      expect(brand.releaseAlerts, isTrue);
      expect(brand.isFollowing, isTrue);
      expect(brand.followerCount, 3);

      await expectLater(
        store.toggleReleaseAlertsOptimistic(
          'b',
          (_, _) async => throw StateError('no'),
        ),
        throwsStateError,
      );
      expect(store.brandProfile('b')!.releaseAlerts, isTrue);

      await store.toggleFollowOptimistic('b', (_) async {});
      brand = store.brandProfile('b')!;
      expect(brand.isFollowing, isFalse);
      expect(brand.releaseAlerts, isFalse);
      expect(brand.followerCount, 2);
    },
  );
}
