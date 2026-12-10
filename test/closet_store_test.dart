import 'package:closetx/models/account.dart';
import 'package:closetx/state/session_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';

import 'package:closetx/state/closet_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/garments.dart';

void main() {
  test('follow updates at once and reverts when the write fails', () async {
    final store = ClosetStore(garments: testGarments);
    addTearDown(store.dispose);
    store.setBrandProfile(
      const Brand(id: 'b', name: 'B', bio: '', location: '', followerCount: 2),
    );

    await store.toggleFollowOptimistic('b', (follow) async {
      expect(follow, isTrue);
      expect(store.brandProfile('b')!.followerCount, 3);
    });
    expect(store.brandProfile('b')!.isFollowing, isTrue);

    await expectLater(
      store.toggleFollowOptimistic('b', (_) async => throw StateError('no')),
      throwsStateError,
    );
    expect(store.brandProfile('b')!.isFollowing, isTrue);
    expect(store.brandProfile('b')!.followerCount, 3);
  });

  test('guest identity persists across sessions and can be renamed', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final first = SessionStore();
    addTearDown(first.dispose);
    final created = await first.ensureGuestIdentity();
    expect(created.name, matches(RegExp(r'^guest\d{6}$')));

    await first.updateGuestDisplayName('  Mia  ');
    await expectLater(first.updateGuestDisplayName(' '), throwsArgumentError);

    final second = SessionStore();
    addTearDown(second.dispose);
    expect(await second.ensureGuestIdentity(), (
      token: created.token,
      name: 'Mia',
    ));
  });

  test('unread follows the side that is looking', () {
    final row = {
      'id': 'c',
      'shopper_id': 's',
      'designer_id': 'd',
      'designer_unread': true,
      'shopper_unread': false,
    };
    expect(Conversation.fromRow(row).isUnread, isFalse);
    expect(Conversation.fromRow(row, forDesigner: true).isUnread, isTrue);
  });

  test('inbox skips empty threads and ones deleted by the viewer', () {
    Conversation thread(String? last, {bool forDesigner = false}) =>
        Conversation.fromRow({
          'id': 'c',
          'shopper_id': 's',
          'designer_id': 'd',
          'last_message_at': last,
          'shopper_deleted_at': '2026-12-10T10:00:00Z',
        }, forDesigner: forDesigner);
    expect(thread(null).showsInInbox, isFalse);
    expect(thread('2026-12-10T09:00:00Z').showsInInbox, isFalse);
    expect(thread('2026-12-10T11:00:00Z').showsInInbox, isTrue);
    // Only the shopper deleted, so the designer's copy stays.
    expect(
      thread('2026-12-10T09:00:00Z', forDesigner: true).showsInInbox,
      isTrue,
    );
  });

  test('a message is sent until it has a read time', () {
    ChatMessage message(String? readAt) => ChatMessage.fromRow({
      'id': 'm',
      'conversation_id': 'c',
      'sender_id': 'd',
      'message_text': 'Hi',
      'created_at': '2026-12-10T10:00:00Z',
      'read_at': readAt,
    });
    expect(message(null).isRead, isFalse);
    final read = message('2026-12-10T10:01:00Z');
    expect(read.isRead, isTrue);
    expect(read.readAt, DateTime.utc(2026, 12, 10, 10, 1));
  });

  test('a profile reads its photo, and has none by default', () {
    UserProfile profile(Map<String, dynamic> extra) => UserProfile.fromRow({
      'id': 'd',
      'email': 'd@example.test',
      'role': 'designer',
      ...extra,
    });
    expect(profile({}).avatarUrl, isNull);
    final withPhoto = profile({
      'avatar_url': 'https://x.test/d/profile/avatar-1.jpg',
      'avatar_path': 'd/profile/avatar-1.jpg',
    });
    expect(withPhoto.avatarUrl, 'https://x.test/d/profile/avatar-1.jpg');
    expect(withPhoto.avatarPath, 'd/profile/avatar-1.jpg');
  });

  test('a guest thread and message parse without user ids', () {
    final thread = Conversation.fromRow({
      'id': 'c',
      'designer_id': 'd',
      'guest_display_name': 'guest123456',
    });
    expect(thread.isGuest, isTrue);
    expect(
      ChatMessage.fromRow({
        'id': 'm',
        'conversation_id': 'c',
        'sender_id': null,
        'message_text': 'Hi',
        'created_at': '2026-12-10T00:00:00Z',
      }).senderId,
      isNull,
    );
  });

  late ClosetStore store;

  setUp(() {
    store = ClosetStore(garments: testGarments);
  });

  tearDown(() {
    store.dispose();
  });

  test('saved pieces toggle by garment', () {
    final garment = testGarments.first;

    store.toggleSaved(garment);
    expect(store.savedGarments, [garment]);

    store.toggleSaved(garment);
    expect(store.savedGarments, isEmpty);
  });

  test('a failed save shows at once, then reverts', () async {
    final store = ClosetStore(garments: testGarments);
    final garment = testGarments.first;
    final server = Completer<void>();

    final save = store.toggleSavedOptimistic(garment, (_) => server.future);
    expect(store.isSaved(garment), isTrue);
    // A second tap while the first is pending changes nothing.
    await store.toggleSavedOptimistic(garment, (_) async => fail('sent twice'));
    expect(store.isSaved(garment), isTrue);

    server.completeError(StateError('offline'));
    await expectLater(save, throwsStateError);
    expect(store.isSaved(garment), isFalse);
  });

  test('saved ids can be replaced after loading shopper saves', () {
    store.replaceSavedIds(['first', 'second']);
    expect(store.savedIds, {'first', 'second'});

    store.replaceSavedIds(['second']);
    expect(store.savedIds, {'second'});
  });

  test('bag merges the same garment and updates subtotal', () {
    final garment = testGarments.first;
    final other = testGarments[1];

    store.addToCart(garment);
    store.addToCart(garment, quantity: 2);
    store.addToCart(other);

    expect(store.cartCount, 4);
    expect(store.cartItems, hasLength(2));
    expect(store.subtotal, garment.price * 3 + other.price);

    final item = store.cartItems.firstWhere((item) => item.garment == garment);
    store.setQuantity(item, 1);
    expect(store.cartCount, 2);
    expect(store.subtotal, garment.price + other.price);
  });

  test('setting a quantity below one removes the bag item', () {
    store.addToCart(testGarments.first);
    store.setQuantity(store.cartItems.single, 0);

    expect(store.cartItems, isEmpty);
    expect(store.cartCount, 0);
    expect(store.subtotal, 0);
  });

  test('replacing the catalog keeps saved item ids visible', () {
    final garment = testGarments.first;
    store.toggleSaved(garment);
    store.replaceGarments([garment]);

    expect(store.garments, [garment]);
    expect(store.savedGarments, [garment]);
  });

  test(
    'failed catalog reload clears garments from the previous catalog',
    () async {
      store.replaceGarments([testGarments.first]);

      await expectLater(
        store.loadCatalog(() async => throw Exception('network unavailable')),
        completes,
      );

      expect(store.garments, isEmpty);
      expect(store.catalogError, isNotNull);
    },
  );
}
