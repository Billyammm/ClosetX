import 'dart:async';

import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

const connectionMessage =
    'Connection interrupted. Check your internet and try again.';

// Matched on text because dart:io exception types do not exist on web.
final _networkText = RegExp(
  'SocketException|ClientException|HandshakeException|Failed host lookup|'
  'Failed to fetch|Connection (closed|reset|refused|abort)',
);

bool isTransientNetworkError(Object error) =>
    error is TimeoutException ||
    error is ClientException ||
    error is AuthRetryableFetchException ||
    error is RealtimeSubscribeException ||
    (error is PostgrestException &&
        const {'502', '503', '504'}.contains(error.code)) ||
    _networkText.hasMatch(error.toString());

/// Retries [action] on network drops. Only for reads and read-only RPCs: a
/// write may have reached the server even though its response was lost.
Future<T> retryTransient<T>(
  Future<T> Function() action, {
  List<Duration> delays = const [
    Duration(milliseconds: 400),
    Duration(milliseconds: 1000),
  ],
  Duration timeout = const Duration(seconds: 20),
}) async {
  for (final delay in delays) {
    try {
      return await action().timeout(timeout);
    } catch (error) {
      if (!isTransientNetworkError(error)) rethrow;
      await Future<void>.delayed(delay);
    }
  }
  return action().timeout(timeout);
}

/// A message that is safe to show: never a URL, port or stack trace.
String friendlyNetworkError(Object error) {
  if (isTransientNetworkError(error)) return connectionMessage;
  if (error is AuthException) return error.message;
  if (error is PostgrestException) return error.message;
  if (error is StorageException) return error.message;
  return 'Something went wrong. Please try again.';
}
