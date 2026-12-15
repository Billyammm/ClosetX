import 'package:closetx/models/account.dart';
import 'package:closetx/models/garment.dart';
import 'package:closetx/screens/closet_screens.dart';
import 'package:closetx/state/closet_store.dart';
import 'package:closetx/state/session_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/garments.dart';

class _MockSessionStore extends SessionStore {
  @override
  bool get isSignedIn => true;

  @override
  bool get isShopper => true;

  @override
  String? get userId => null;

  @override
  UserProfile? get profile => const UserProfile(
    id: 'test-shopper',
    email: 'shopper@example.com',
    fullName: 'Test Shopper',
    role: AccountRole.shopper,
    designerStatus: 'approved',
  );

  @override
  Future<void> ensureProfileLoaded() async {}
}

void main() {
  late ClosetStore store;
  late SessionStore sessionStore;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = ClosetStore(garments: testGarments);
    sessionStore = _MockSessionStore();
  });

  tearDown(() {
    store.dispose();
    sessionStore.dispose();
  });

  Future<void> openProductDetail(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      SessionScope(
        store: sessionStore,
        child: ClosetStoreScope(
          store: store,
          child: MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(accessibleNavigation: false),
              child: ProductDetailScreen(garment: testGarments.first),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Add to Fitting List'));
    await tester.pumpAndSettle();
  }

  testWidgets('Sleeve shows only when the garment has one', (tester) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final (template, sleeve, shown) in [
      ('tshirt', 18.0, true),
      ('tshirt', null, false),
      ('dress_sleeveless', 18.0, false), // saved before the form dropped it
    ]) {
      await tester.pumpWidget(
        SessionScope(
          store: sessionStore,
          child: ClosetStoreScope(
            store: store,
            child: MaterialApp(
              home: ProductDetailScreen(
                key: UniqueKey(),
                garment: Garment(
                  id: 'sized',
                  name: 'Sized garment',
                  designer: 'Test Designer',
                  price: 1000,
                  category: 'Dresses',
                  imageUrl: 'https://example.com/one.jpg',
                  color: const Color(0xFFE9DDD0),
                  impact: 'Test impact',
                  description: 'Test garment fixture.',
                  garmentTemplate: template,
                  sizeChart: {'M': GarmentSizeSpec(chest: 96, sleeve: sleeve)},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Chest 96.0'), findsOneWidget);
      expect(
        find.textContaining('Sleeve '),
        shown ? findsOneWidget : findsNothing,
        reason: '$template $sleeve',
      );
    }
  });

  testWidgets('fitting-list snackbar opens the Fitting List', (tester) async {
    await openProductDetail(tester);

    expect(
      find.text('${testGarments.first.name} added to your Fitting List'),
      findsOneWidget,
    );
    expect(store.cartCount, 1);

    await tester.tap(find.text('VIEW FITTING LIST'));
    await tester.pumpAndSettle();

    expect(find.text('Fitting List'), findsOneWidget);
    expect(find.text(testGarments.first.name), findsOneWidget);
    expect(
      find.text('${testGarments.first.name} added to your Fitting List'),
      findsNothing,
    );
  });

  testWidgets('fitting-list snackbar disappears after its duration', (
    tester,
  ) async {
    await openProductDetail(tester);

    expect(
      find.text('${testGarments.first.name} added to your Fitting List'),
      findsOneWidget,
    );

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(
      find.text('${testGarments.first.name} added to your Fitting List'),
      findsNothing,
    );
  });
}
