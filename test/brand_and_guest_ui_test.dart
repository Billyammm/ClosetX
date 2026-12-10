import 'package:closetx/models/garment.dart';
import 'package:closetx/screens/closet_screens.dart';
import 'package:closetx/screens/messaging_screens.dart';
import 'package:closetx/state/closet_store.dart';
import 'package:closetx/state/session_store.dart';
import 'package:closetx/widgets/closet_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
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
    ]) {
      await tester.scrollUntilVisible(find.text(option), 100);
      expect(find.text(option), findsOneWidget);
    }

    await tester.scrollUntilVisible(find.text('guest123456'), -100);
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
}
