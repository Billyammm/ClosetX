import 'package:closetx/data/closetx_repository.dart';
import 'package:closetx/models/account.dart';
import 'package:closetx/screens/discover_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRepository extends ClosetXRepository {
  bool failWrites = false;

  @override
  Future<List<DesignerNotification>> loadDesignerNotifications(
    String designerId,
  ) async => [
    for (var i = 1; i <= 7; i++)
      DesignerNotification(
        id: 'n$i',
        type: 'design_saved',
        createdAt: DateTime.utc(2026, 12, 10, 10, i),
        isRead: i > 2,
        designTitle: 'D$i',
      ),
  ];

  @override
  Future<void> markAllDesignerNotificationsRead(String designerId) async {
    if (failWrites) throw StateError('no');
  }
}

void main() {
  testWidgets('shows the latest five, expands, and marks all read', (
    tester,
  ) async {
    // Tall enough that the list builds every card.
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = _FakeRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DesignerNotificationHistory(
            designerId: 'd',
            repository: repository,
            onChanged: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final cards = find.textContaining('was added to a shopper');
    expect(cards, findsNWidgets(5));
    await tester.tap(find.text('Show 2 older notifications'));
    await tester.pumpAndSettle();
    expect(cards, findsNWidgets(7));
    await tester.tap(find.text('Show less'));
    await tester.pumpAndSettle();
    expect(cards, findsNWidgets(5));

    IconButton markAll() => tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.done_all_rounded),
    );
    expect(markAll().onPressed, isNotNull);

    // A failed write puts the unread ones back.
    repository.failWrites = true;
    await tester.tap(find.byTooltip('Mark all as read'));
    await tester.pumpAndSettle();
    expect(markAll().onPressed, isNotNull);

    repository.failWrites = false;
    await tester.tap(find.byTooltip('Mark all as read'));
    await tester.pumpAndSettle();
    expect(markAll().onPressed, isNull);
  });
}
