import 'dart:async';

import 'package:closetx/models/account.dart';
import 'package:closetx/models/garment.dart';
import 'package:closetx/screens/closet_screens.dart';
import 'package:closetx/screens/tryon_screen.dart';
import 'package:closetx/services/sizing_service.dart';
import 'package:closetx/state/closet_store.dart';
import 'package:closetx/state/session_store.dart';
import 'package:closetx/widgets/tryon_view.dart';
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

/// Keeps the first load waiting until [load] completes.
class _SlowSizingService extends SizingService {
  final load = Completer<FitProfile?>();

  @override
  Future<FitProfile?> loadFitProfile({String? userId}) => load.future;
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

  group('size selection', () {
    const chart = {
      'M': GarmentSizeSpec(chest: 102),
      'L': GarmentSizeSpec(chest: 112),
      'XXL': GarmentSizeSpec(chest: 132),
    };

    Future<void> open(
      WidgetTester tester, {
      double? chest,
      Map<String, GarmentSizeSpec> sizeChart = chart,
      SizingService? sizingService,
    }) async {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      if (chest != null) {
        await SizingService().saveFitProfile(FitProfile(chestCm: chest));
      }
      await tester.pumpWidget(
        SessionScope(
          store: sessionStore,
          child: ClosetStoreScope(
            store: store,
            child: MaterialApp(
              home: ProductDetailScreen(
                sizingService: sizingService,
                garment: Garment(
                  id: 'sized',
                  name: 'Sized garment',
                  designer: 'Test Designer',
                  price: 1000,
                  category: 'T-Shirts',
                  imageUrl: 'https://example.com/one.jpg',
                  frontImageUrl: 'https://example.com/front.png',
                  color: const Color(0xFFE9DDD0),
                  impact: 'Test impact',
                  description: 'Test garment fixture.',
                  sizeChart: sizeChart,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    String selected(WidgetTester tester) {
      final chips = tester
          .widgetList<ChoiceChip>(find.byType(ChoiceChip))
          .where((chip) => chip.selected);
      return (chips.single.label as Text).data!;
    }

    testWidgets('the recommended size is selected', (tester) async {
      await open(tester, chest: 104); // 104 * 1.08 = 112.3 -> L
      expect(find.textContaining('Recommended: Size L'), findsOneWidget);
      expect(selected(tester), 'L');
    });

    testWidgets('M is selected without a fit profile', (tester) async {
      await open(tester);
      expect(selected(tester), 'M');
      expect(find.textContaining('Set your fit profile'), findsOneWidget);
    });

    testWidgets('a tapped size survives a new recommendation', (tester) async {
      await open(tester, chest: 104);
      await tester.tap(find.widgetWithText(ChoiceChip, 'S'));
      await tester.pumpAndSettle();
      expect(selected(tester), 'S');

      await tester.tap(find.text('Set My Fit Profile'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '94');
      await tester.tap(find.text('Save fit profile'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Recommended: Size M'), findsOneWidget);
      expect(selected(tester), 'S');
    });

    testWidgets('saving a fit profile selects its size', (tester) async {
      await open(tester);
      await tester.tap(find.text('Set My Fit Profile'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '104');
      await tester.tap(find.text('Save fit profile'));
      await tester.pumpAndSettle();
      expect(selected(tester), 'L');
    });

    for (final (button, mode) in [
      ('View in 3D', TryOnMode.viewer3d),
      ('Try on', TryOnMode.camera),
    ]) {
      testWidgets('"$button" opens at the selected size', (tester) async {
        await open(tester, chest: 122); // 122 * 1.08 = 131.8 -> XXL
        expect(selected(tester), 'XXL');
        await tester.tap(find.text(button));
        await tester.pumpAndSettle();
        final screen = tester.widget<TryOnScreen>(find.byType(TryOnScreen));
        expect(screen.initialMode, mode);
        expect(screen.initialSize, 'XXL');
        expect(tester.widget<TryOnView>(find.byType(TryOnView)).size, 'XL');
      });
    }

    for (final fails in [false, true]) {
      testWidgets(
        'a late load ${fails ? 'error' : 'result'} is ignored after a save',
        (tester) async {
          final service = _SlowSizingService();
          await open(tester, sizingService: service);
          await tester.tap(find.text('Set My Fit Profile'));
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextFormField).first, '104');
          await tester.tap(find.text('Save fit profile'));
          await tester.pumpAndSettle();
          expect(selected(tester), 'L');

          fails
              ? service.load.completeError(Exception('offline'))
              : service.load.complete(const FitProfile(chestCm: 94)); // M
          await tester.pumpAndSettle();
          expect(selected(tester), 'L');
          expect(find.byType(SnackBar), findsNothing);
        },
      );
    }

    for (final chest in [null, 104.0]) {
      testWidgets('only the missing size chart is mentioned, chest $chest', (
        tester,
      ) async {
        await open(tester, chest: chest, sizeChart: const {});
        expect(
          find.text('No size chart provided by the designer.'),
          findsOneWidget,
        );
        expect(find.textContaining('Set your fit profile'), findsNothing);
        expect(selected(tester), 'M');
      });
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
