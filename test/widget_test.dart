import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:closetx/main.dart';
import 'package:closetx/supabase/supabase_config.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    if (isSupabaseConfigured) await initializeSupabase();
  });

  testWidgets('sign in offers email/password and Google', (
    tester,
  ) async {
    await tester.pumpWidget(const ClosetXApp());

    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Email address'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
  });

  testWidgets('new accounts can choose shopper or designer signup', (
    tester,
  ) async {
    await tester.pumpWidget(const ClosetXApp());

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

  // The tab PageView is a horizontal Scrollable too; Discover scrolls down.
  final verticalScrollable = find
      .byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      )
      .first;

  testWidgets('ClosetX showroom and navigation render', (tester) async {
    await tester.pumpWidget(const ClosetXApp());
    await tester.ensureVisible(find.text('Continue browsing as a guest'));
    await tester.tap(find.text('Continue browsing as a guest'));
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
    await tester.ensureVisible(find.text('Continue browsing as a guest'));
    await tester.tap(find.text('Continue browsing as a guest'));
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
    await tester.ensureVisible(find.text('Continue browsing as a guest'));
    await tester.tap(find.text('Continue browsing as a guest'));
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
    await tester.ensureVisible(find.text('Continue browsing as a guest'));
    await tester.tap(find.text('Continue browsing as a guest'));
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
}
