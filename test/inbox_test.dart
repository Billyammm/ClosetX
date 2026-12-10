import 'package:closetx/data/closetx_repository.dart';
import 'package:closetx/models/account.dart';
import 'package:closetx/screens/messaging_screens.dart';
import 'package:closetx/state/closet_store.dart';
import 'package:closetx/state/session_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRepository extends ClosetXRepository {
  bool failWrites = false;

  @override
  Stream<List<Conversation>> watchGuestConversations(
    String token, {
    Duration every = const Duration(seconds: 3),
  }) => Stream.value(const [
    Conversation(
      id: 'c1',
      shopperId: null,
      designerId: 'd',
      designerName: 'Studio',
      lastMessage: 'Hello there',
      isUnread: true,
    ),
  ]);

  // Newest first, as the Realtime stream used to return them.
  @override
  Stream<List<ChatMessage>> watchGuestMessages(
    String token,
    String conversationId,
  ) => Stream.value([
    // The guest's own messages: the older one has been read, the newer not.
    for (final (id, text, at, readAt) in const [
      ('m2', 'Newer', '2026-12-10T10:05:00Z', null),
      ('m1', 'Older', '2026-12-10T10:00:00Z', '2026-12-10T10:01:00Z'),
    ])
      ChatMessage.fromRow({
        'id': id,
        'conversation_id': conversationId,
        'sender_id': null,
        'message_text': text,
        'created_at': at,
        'read_at': readAt,
      }),
  ]);

  @override
  Future<void> setConversationUnread(
    String conversationId,
    bool unread, {
    GuestIdentity? guest,
  }) async {
    if (failWrites) throw StateError('no');
  }

  @override
  Future<void> deleteConversation(
    String conversationId, {
    GuestIdentity? guest,
  }) async {
    if (failWrites) throw StateError('no');
  }
}

void main() {
  testWidgets('a chat thread shows older messages above newer ones', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final session = SessionStore();
    final store = ClosetStore(garments: const []);
    addTearDown(session.dispose);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      SessionScope(
        store: session,
        child: ClosetStoreScope(
          store: store,
          child: MaterialApp(
            home: ChatThreadScreen(
              conversationId: 'c1',
              repository: _FakeRepository(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final older = tester.getTopLeft(find.text('Older')).dy;
    final newer = tester.getTopLeft(find.text('Newer')).dy;
    final input = tester.getTopLeft(find.byType(TextField)).dy;
    expect(older, lessThan(newer));
    expect(newer, lessThan(input));

    // One check for sent, two for read.
    final semantics = tester.ensureSemantics();
    await tester.pump();
    expect(find.bySemanticsLabel(RegExp(r'\bSent\b')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'\bRead\b')), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.byIcon(Icons.done_all_rounded), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the Messages tab icon counts unread conversations', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final session = SessionStore();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      SessionScope(
        store: session,
        child: MaterialApp(
          home: InboxNavIcon(
            icon: Icons.chat_bubble_outline_rounded,
            repository: _FakeRepository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('marking and deleting update the row, and revert on failure', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final session = SessionStore();
    final store = ClosetStore(garments: const []);
    addTearDown(session.dispose);
    addTearDown(store.dispose);
    final repository = _FakeRepository();

    await tester.pumpWidget(
      SessionScope(
        store: session,
        child: ClosetStoreScope(
          store: store,
          child: MaterialApp(home: InboxScreen(repository: repository)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final dot = find.byIcon(Icons.circle);
    expect(dot, findsOneWidget);

    Future<void> choose(String option) async {
      await tester.longPress(find.text('Studio'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option));
      await tester.pumpAndSettle();
    }

    await choose('Mark as read');
    expect(dot, findsNothing);

    repository.failWrites = true;
    await choose('Mark as unread');
    expect(dot, findsNothing);

    await choose('Delete conversation');
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Studio'), findsOneWidget);

    repository.failWrites = false;
    await choose('Delete conversation');
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Studio'), findsNothing);
  });
}
