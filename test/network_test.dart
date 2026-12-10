import 'package:closetx/state/closet_store.dart';
import 'package:closetx/utils/network.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';

import 'fixtures/garments.dart';

void main() {
  const noDelay = [Duration.zero, Duration.zero];
  final dropped = ClientException(
    'SocketException: Software caused connection abort, errno = 103',
    Uri.parse('https://secret.example:443/rest/v1/designs'),
  );

  test('retries a dropped connection and then succeeds', () async {
    var calls = 0;
    final result = await retryTransient(() async {
      if (++calls < 3) throw dropped;
      return 'ok';
    }, delays: noDelay);

    expect(result, 'ok');
    expect(calls, 3);
  });

  test('gives up after the last retry', () async {
    var calls = 0;
    await expectLater(
      retryTransient<void>(() async {
        calls++;
        throw dropped;
      }, delays: noDelay),
      throwsA(isA<ClientException>()),
    );
    expect(calls, 3);
  });

  test('does not retry other errors', () async {
    var calls = 0;
    await expectLater(
      retryTransient<void>(() async {
        calls++;
        throw const FormatException('bad row');
      }, delays: noDelay),
      throwsFormatException,
    );
    expect(calls, 1);
  });

  test('a dropped reload keeps the loaded catalog', () async {
    final store = ClosetStore(garments: testGarments);
    await store.loadCatalog(() async => throw dropped);

    expect(store.garments, hasLength(testGarments.length));
    expect(store.catalogError, dropped);
  });

  test('messages never expose the URL or exception text', () {
    expect(friendlyNetworkError(dropped), connectionMessage);
    expect(
      friendlyNetworkError(StateError('https://secret.example')),
      isNot(contains('secret')),
    );
  });
}
