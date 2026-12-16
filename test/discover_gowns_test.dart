import 'package:closetx/models/garment.dart';
import 'package:closetx/screens/closet_screens.dart';
import 'package:closetx/screens/discover_screen.dart';
import 'package:closetx/state/closet_store.dart';
import 'package:closetx/state/session_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Garment _design(String name, String category) => Garment(
  id: name,
  name: name,
  designer: 'Loom',
  price: 1000,
  category: category,
  imageUrl: 'https://example.com/one.jpg',
  color: const Color(0xFFE9DDD0),
  impact: '',
  description: '',
  genderTarget: 'women',
  garmentTemplate: 'dress_sleeveless',
);

void main() {
  for (final (name, screen) in [
    ('Discover', const DiscoverScreen()),
    ('Search', const SearchScreen()),
  ]) {
    testWidgets('$name has one Gowns filter for both gowns', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1200, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final session = SessionStore();
      final store = ClosetStore(
        garments: [
          _design('Slim one', 'Slim Gowns'),
          _design('Flared one', 'Flared Gowns'),
          _design('Short one', 'Dresses'),
        ],
      );
      addTearDown(session.dispose);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        SessionScope(
          store: session,
          child: ClosetStoreScope(
            store: store,
            child: MaterialApp(home: Scaffold(body: screen)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> filter(String label) async {
        await tester.tap(find.widgetWithText(ChoiceChip, label));
        await tester.pumpAndSettle();
      }

      expect(find.widgetWithText(ChoiceChip, 'Slim Gowns'), findsNothing);
      expect(find.widgetWithText(ChoiceChip, 'Flared Gowns'), findsNothing);
      await filter('Gowns');
      expect(find.text('Slim one'), findsOneWidget);
      expect(find.text('Flared one'), findsOneWidget);
      expect(find.text('Short one'), findsNothing);
      await filter('Dresses');
      expect(find.text('Slim one'), findsNothing);
      expect(find.text('Short one'), findsOneWidget);
    });
  }
}
