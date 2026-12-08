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

  testWidgets('sign in uses email and password without Google option', (
    tester,
  ) async {
    await tester.pumpWidget(const ClosetXApp());

    expect(find.text('Continue with Google'), findsNothing);
    expect(find.text('Email address'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
  });

  testWidgets('new accounts can choose shopper or designer signup', (
    tester,
  ) async {
    await tester.pumpWidget(const ClosetXApp());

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

  testWidgets('ClosetX showroom and navigation render', (tester) async {
    await tester.pumpWidget(const ClosetXApp());
    await tester.tap(find.text('Continue browsing as a guest'));
    await tester.pumpAndSettle();

    expect(find.text('Find your next\nfavourite.'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Featured designs'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Featured designs'), findsOneWidget);
    if (!isSupabaseConfigured) {
      await tester.scrollUntilVisible(
        find.text('No designs available yet'),
        300,
        scrollable: find.byType(Scrollable).first,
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
    await tester.tap(find.text('Continue browsing as a guest'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Saved'));
    await tester.pumpAndSettle();

    expect(find.text('Saved pieces'), findsOneWidget);
    expect(find.text('Your edit is waiting'), findsOneWidget);
  });
}
