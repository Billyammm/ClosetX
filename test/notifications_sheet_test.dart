import 'package:closetx/data/closetx_repository.dart';
import 'package:closetx/models/account.dart';
import 'package:closetx/screens/discover_screen.dart';
import 'package:closetx/services/system_notifications.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ShopperRepository extends ClosetXRepository {
  bool failWrites = false;

  @override
  Future<List<DesignerNotification>> loadDesignerNotifications(
    String designerId,
  ) async => [
    DesignerNotification(
      id: 'r1',
      type: 'new_release',
      createdAt: DateTime.utc(2026, 12, 11, 10),
      isRead: false,
      designTitle: 'Night Bloom',
      brandId: 'b1',
      brandName: 'Loom',
      dedupeKey: 'release:d1',
    ),
    DesignerNotification(
      id: 'u1',
      type: 'app_update',
      createdAt: DateTime.utc(2026, 12, 11, 9),
      isRead: false,
      dedupeKey: 'app_update:1.2.0',
    ),
    DesignerNotification(
      id: 'i1',
      type: 'inactivity_nudge',
      createdAt: DateTime.utc(2026, 12, 11, 8),
      isRead: true,
      dedupeKey: 'inactivity:2026-12-11',
    ),
  ];

  @override
  Future<void> markDesignerNotificationRead(String notificationId) async {}

  @override
  Future<void> markAllDesignerNotificationsRead(String designerId) async {
    if (failWrites) throw StateError('no');
  }
}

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
    DesignerNotification(
      id: 'sys',
      type: 'design_review_decision',
      status: 'approved',
      createdAt: DateTime.utc(2026, 12, 10, 9),
      isRead: true,
      designTitle: 'S1',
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
          body: NotificationHistory(
            designerId: 'd',
            repository: repository,
            onChanged: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('System'), findsOneWidget);
    expect(find.text('Saves & activity'), findsOneWidget);
    expect(find.text('Your design was approved'), findsOneWidget);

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

  testWidgets('a shopper sees System and New releases; a release opens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = _ShopperRepository();
    DesignerNotification? opened;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                opened = await showModalBottomSheet<DesignerNotification>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => NotificationHistory(
                    designerId: 's',
                    repository: repository,
                    onChanged: () async {},
                    isDesigner: false,
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('App updates and new releases'), findsOneWidget);
    expect(find.text('System'), findsOneWidget);
    expect(find.text('New releases'), findsOneWidget);
    expect(find.text('App update available'), findsOneWidget);
    expect(find.text('Version 1.2.0 is ready. Tap to update.'), findsOneWidget);
    expect(find.text('New drops are waiting'), findsOneWidget);
    expect(find.text('New from Loom'), findsOneWidget);

    // Mark all read: rolls back on failure, then sticks.
    IconButton markAll() => tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.done_all_rounded),
    );
    repository.failWrites = true;
    await tester.tap(find.byTooltip('Mark all as read'));
    await tester.pumpAndSettle();
    expect(markAll().onPressed, isNotNull);
    repository.failWrites = false;
    await tester.tap(find.byTooltip('Mark all as read'));
    await tester.pumpAndSettle();
    expect(markAll().onPressed, isNull);

    await tester.tap(find.text('New from Loom'));
    await tester.pumpAndSettle();
    expect(find.text('New releases'), findsNothing);
    expect(opened?.brandId, 'b1');
  });

  group('system notifications', () {
    late List<String> added;
    Future<bool> add(String type, {String? version}) async {
      added.add(version == null ? type : '$type:$version');
      return true;
    }

    setUp(() => added = []);

    test('nudges after three days away, not on a first visit', () async {
      SharedPreferences.setMockInitialValues({});
      final start = DateTime(2026, 12, 1);
      Future<String?> none() async => null;

      await SystemNotifications.sync(
        userId: 'u',
        add: add,
        latestVersion: none,
        now: start,
      );
      await SystemNotifications.sync(
        userId: 'u',
        add: add,
        latestVersion: none,
        now: start.add(const Duration(days: 2)),
      );
      expect(added, isEmpty);

      await SystemNotifications.sync(
        userId: 'u',
        add: add,
        latestVersion: none,
        now: start.add(const Duration(days: 5)),
      );
      expect(added, ['inactivity_nudge']);
    });

    test('adds an update notice once per version', () async {
      SharedPreferences.setMockInitialValues({});
      var version = '1.2.0';
      Future<String?> latest() async => version;

      await SystemNotifications.sync(
        userId: 'u',
        add: add,
        latestVersion: latest,
      );
      await SystemNotifications.sync(
        userId: 'u',
        add: add,
        latestVersion: latest,
      );
      expect(added, ['app_update:1.2.0']);

      version = '1.3.0';
      await SystemNotifications.sync(
        userId: 'u',
        add: add,
        latestVersion: latest,
      );
      expect(added, ['app_update:1.2.0', 'app_update:1.3.0']);
    });

    test('a failed nudge is tried again next time', () async {
      SharedPreferences.setMockInitialValues({
        SystemNotifications.lastActiveKey('u'): DateTime(
          2026,
          12,
          1,
        ).millisecondsSinceEpoch,
      });
      Future<String?> none() async => null;

      await SystemNotifications.sync(
        userId: 'u',
        add: (type, {version}) async => throw StateError('offline'),
        latestVersion: none,
        now: DateTime(2026, 12, 10),
      );
      await SystemNotifications.sync(
        userId: 'u',
        add: add,
        latestVersion: none,
        now: DateTime(2026, 12, 10, 1),
      );
      expect(added, ['inactivity_nudge']);
    });
  });
}
