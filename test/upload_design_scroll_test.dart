import 'package:closetx/screens/account_screens.dart';
import 'package:closetx/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('every upload field is reachable on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(379, 683);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(theme: buildClosetTheme(), home: const UploadDesignScreen()),
    );
    final list = tester.state<ScrollableState>(find.byType(Scrollable).first);

    // Scroll by position: drags can be swallowed by sliders and text fields.
    final seen = <String>{};
    const labels = {
      'Design name',
      'Price',
      'Category',
      'Gender target',
      'Pattern mode',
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
