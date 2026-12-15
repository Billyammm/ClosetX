import 'package:closetx/screens/account_screens.dart';
import 'package:closetx/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (garment, own) in [
    ('T-Shirt', 'Pattern mode'),
    ('Dress', 'Pattern size'),
    ('Sleeveless Dress', 'Pattern size'),
    ('Flared Gown', 'Pattern size'),
  ]) {
    testWidgets('every $garment upload field is reachable on a narrow phone', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(379, 683);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildClosetTheme(),
          home: const UploadDesignScreen(),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('garment_model_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(garment).last);
      await tester.pumpAndSettle();
      final list = tester.state<ScrollableState>(find.byType(Scrollable).first);

      // Scroll by position: drags can be swallowed by sliders and text fields.
      final seen = <String>{};
      final labels = {
        'Design name',
        'Price',
        'Category',
        'Gender target',
        own,
        'Fit cut',
        'Made to order',
        'Size chart builder',
        'Description (optional)',
        'Submit for review',
      };
      for (var offset = 0.0; ; offset += 150) {
        list.position.jumpTo(offset.clamp(0, list.position.maxScrollExtent));
        await tester.pump();
        for (final label in labels) {
          if (find.text(label).evaluate().isNotEmpty) seen.add(label);
        }
        expect(tester.takeException(), isNull);
        if (offset >= list.position.maxScrollExtent) break;
      }

      expect(seen, containsAll(labels));
    });
  }
}
