import 'package:closetx/widgets/skeletons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('skeletons lay out on a small phone without spinners', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(379, 683)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    for (final skeleton in const <Widget>[
      ListSkeleton(),
      ListSkeleton.designs(),
      ChatSkeleton(),
      CustomScrollView(slivers: [SliverGridSkeleton()]),
    ]) {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: skeleton)));
      await tester.pump(const Duration(milliseconds: 700));
      expect(tester.takeException(), isNull);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    }
  });
}
