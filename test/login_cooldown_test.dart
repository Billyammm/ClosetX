import 'dart:async';
import 'dart:convert';

import 'package:closetx/screens/account_screens.dart';
import 'package:closetx/state/session_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _wrong = LoginFailure(
  status: 401,
  body: {'error': 'Invalid email or password'},
);

class _FakeSessionStore extends SessionStore {
  Object? failure = _wrong;
  int logins = 0;

  /// Set to hold the server's reply back until completed.
  Completer<void>? reply;

  @override
  Future<void> signIn({
    required String email,
    required String password,
    bool Function()? isAbandoned,
  }) async {
    logins++;
    await reply?.future;
    if (failure case final failure?) throw failure;
  }
}

void main() {
  late _FakeSessionStore session;
  late int continued;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    session = _FakeSessionStore();
    continued = 0;
  });
  tearDown(() => session.dispose());

  // The real sign-in code against a fake server.
  Future<LoginFailure> failedLogin(
    Future<Response> Function(Request) server,
  ) async {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient(server),
    );
    final store = SessionStore(client: client);
    addTearDown(() async {
      store.dispose();
      await client.dispose();
    });
    try {
      await store.signIn(email: 'ana@example.com', password: 'secret1');
    } on LoginFailure catch (failure) {
      return failure;
    }
    fail('The login should have failed.');
  }

  test('the server reply to a failed login reaches the app', () async {
    for (final (status, message) in [
      (401, 'Invalid email or password'),
      (403, 'Confirm your email first.'),
      (503, 'Login is temporarily unavailable.'),
    ]) {
      final failure = await failedLogin(
        (_) async => Response(
          jsonEncode({'error': message}),
          status,
          headers: {'content-type': 'application/json'},
        ),
      );
      expect(failure.status, status);
      expect(failure.body['error'], message);
    }
  });

  test('a reply that is not JSON, or no reply, is still a failure', () async {
    final gateway = await failedLogin(
      (_) async => Response('Bad gateway', 502),
    );
    expect(gateway.status, 502);
    expect(gateway.body, isEmpty);

    final offline = await failedLogin(
      (request) => throw ClientException('Failed to fetch', request.url),
    );
    expect(offline.status, 0);
  });

  // The real sign-in code, with a hook that runs while each request is open.
  Future<(SessionStore, List<String>)> slowLogin({
    void Function(String path)? during,
    bool Function()? isAbandoned,
  }) async {
    final paths = <String>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        final path = request.url.path.split('/').last;
        paths.add(path);
        during?.call(path);
        final body = switch (path) {
          'login-with-lockout' => {'accessToken': 'a', 'refreshToken': 'r'},
          'token' => {
            'access_token': 'a',
            'refresh_token': 'r',
            'token_type': 'bearer',
            'expires_in': 3600,
            'user': {
              'id': 'u1',
              'aud': 'authenticated',
              'email': 'ana@example.com',
              'created_at': '2027-01-01T00:00:00Z',
              'app_metadata': <String, dynamic>{},
              'user_metadata': <String, dynamic>{},
            },
          },
          _ => <String, dynamic>{},
        };
        return Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final store = SessionStore(client: client);
    addTearDown(() async {
      store.dispose();
      await client.dispose();
    });
    var signedIn = false;
    store.addListener(() => signedIn |= store.isSignedIn);
    await store.signIn(
      email: 'ana@example.com',
      password: 'secret1',
      isAbandoned: isAbandoned,
    );
    // Let the auth events arrive.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(signedIn, store.isSignedIn, reason: 'must not flash as signed in');
    expect(client.auth.currentSession != null, store.isSignedIn);
    return (store, paths);
  }

  test('a login that is not abandoned signs in', () async {
    final (store, paths) = await slowLogin(isAbandoned: () => false);
    expect(store.isSignedIn, isTrue);
    expect(paths, isNot(contains('logout')));
  });

  test('a login abandoned at either step signs nobody in', () async {
    for (final step in ['login-with-lockout', 'token']) {
      var abandoned = false;
      final (store, paths) = await slowLogin(
        during: (path) => abandoned |= path == step,
        isAbandoned: () => abandoned,
      );
      expect(store.isSignedIn, isFalse, reason: step);
      expect(paths.contains('token'), step == 'token');
      expect(paths.contains('logout'), step == 'token');
    }
  });

  final email = find.widgetWithText(TextFormField, 'Email address');
  final password = find.widgetWithText(TextFormField, 'Password');
  final loginButton = find.widgetWithText(FilledButton, 'Log in');
  final error = find.text('Invalid email or password');

  bool isRed(WidgetTester tester, Finder field) {
    final decoration = tester
        .widget<InputDecorator>(
          find.descendant(of: field, matching: find.byType(InputDecorator)),
        )
        .decoration;
    return decoration.error != null || decoration.errorText != null;
  }

  Future<void> open(WidgetTester tester, {bool reducedMotion = false}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reducedMotion),
          child: SessionScope(
            store: session,
            child: LoginScreen(onContinue: () => continued++),
          ),
        ),
      ),
    );
    await tester.enterText(email, 'ana@example.com');
    await tester.enterText(password, 'secret1');
    await tester.pump();
  }

  Future<void> logIn(WidgetTester tester, {int times = 1}) async {
    for (var i = 0; i < times; i++) {
      await tester.ensureVisible(loginButton);
      await tester.tap(loginButton);
      await tester.pump();
      await tester.pump();
    }
  }

  // One second at a time, like the timer.
  Future<void> wait(WidgetTester tester, int seconds) async {
    for (var i = 0; i < seconds; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  testWidgets('a wrong password shakes both fields and shows the error', (
    tester,
  ) async {
    await open(tester);
    final restingX = tester.getTopLeft(password).dx;
    await logIn(tester);

    expect(error, findsOne);
    expect(find.byType(SnackBar), findsNothing);
    expect(isRed(tester, email), isTrue);
    expect(isRed(tester, password), isTrue);
    final xs = <double>[];
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 30));
      xs.add(tester.getTopLeft(password).dx);
      expect(tester.getTopLeft(email).dx, xs.last);
    }
    expect(xs.any((x) => x > restingX + 1), isTrue);
    expect(xs.any((x) => x < restingX - 1), isTrue);

    await tester.pumpAndSettle();
    expect(tester.getTopLeft(password).dx, moreOrLessEquals(restingX));
    expect(error, findsOne);

    await tester.enterText(password, 'secret2');
    await tester.pump();
    expect(error, findsNothing);
    expect(isRed(tester, email), isFalse);
    expect(isRed(tester, password), isFalse);

    // Correcting the email clears it as well.
    await logIn(tester);
    expect(error, findsOne);
    await tester.enterText(email, 'ben@example.com');
    await tester.pump();
    expect(error, findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('reduced motion shows the error without the shake', (
    tester,
  ) async {
    await open(tester, reducedMotion: true);
    final restingX = tester.getTopLeft(password).dx;
    await logIn(tester);

    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 30));
      expect(tester.getTopLeft(password).dx, restingX);
    }
    expect(error, findsOne);
  });

  testWidgets('every third wrong password waits 15 seconds, then 30', (
    tester,
  ) async {
    await open(tester);
    await logIn(tester, times: 2);
    expect(loginButton, findsOne);

    for (final seconds in [15, 30, 30]) {
      await logIn(tester, times: session.logins == 2 ? 1 : 3);
      final waiting = find.widgetWithText(
        FilledButton,
        'Try again in ${seconds}s',
      );
      expect(waiting, findsOne);
      expect(tester.widget<FilledButton>(waiting).onPressed, isNull);

      // The keyboard's Done key must not get around the disabled button.
      final before = session.logins;
      await tester.showKeyboard(password);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(session.logins, before);

      await wait(tester, seconds - 1);
      expect(find.text('Try again in 1s'), findsOne);
      await wait(tester, 1);
      expect(loginButton, findsOne);
      expect(tester.widget<FilledButton>(loginButton).onPressed, isNotNull);
    }
  });

  testWidgets('a successful login starts the count again', (tester) async {
    await open(tester);
    await logIn(tester, times: 2);
    session.failure = null;
    await logIn(tester);
    expect(continued, 1);

    session.failure = _wrong;
    await logIn(tester, times: 2);
    expect(loginButton, findsOne);
    await logIn(tester);
    expect(find.text('Try again in 15s'), findsOne);
    await wait(tester, 15);
  });

  testWidgets('connection and confirmation errors do not count', (
    tester,
  ) async {
    await open(tester);
    session.failure = const LoginFailure(status: 0, body: {});
    await logIn(tester, times: 3);
    session.failure = const LoginFailure(
      status: 403,
      body: {'error': 'Confirm your email first.'},
    );
    await logIn(tester, times: 3);

    expect(loginButton, findsOne);
    expect(error, findsNothing);
    expect(find.byType(SnackBar), findsOne);
  });

  testWidgets('Forgot password works during a cooldown', (tester) async {
    await open(tester);
    await logIn(tester, times: 3);
    final waiting = find.widgetWithText(FilledButton, 'Try again in 15s');
    final forgot = find.widgetWithText(TextButton, 'Forgot password?');

    final gap = tester.getTopLeft(forgot).dy - tester.getBottomLeft(waiting).dy;
    expect(gap, inInclusiveRange(0, 12));

    await tester.ensureVisible(forgot);
    await tester.tap(forgot);
    await tester.pump();
    final send = find.widgetWithText(FilledButton, 'Send reset link');
    expect(tester.widget<FilledButton>(send).onPressed, isNotNull);

    // Going back does not skip the wait.
    await tester.ensureVisible(find.text('Back to sign in'));
    await tester.tap(find.text('Back to sign in'));
    await tester.pump();
    expect(waiting, findsOne);
    await wait(tester, 15);
  });

  for (final wrongPassword in [true, false]) {
    final outcome = wrongPassword ? 'failed' : 'successful';
    testWidgets('a slow $outcome login does not disturb the reset form', (
      tester,
    ) async {
      await open(tester);
      final reply = session.reply = Completer<void>();
      if (!wrongPassword) session.failure = null;
      await logIn(tester);
      expect(find.byType(CircularProgressIndicator), findsOne);

      final forgot = find.widgetWithText(TextButton, 'Forgot password?');
      await tester.ensureVisible(forgot);
      await tester.tap(forgot);
      await tester.pump();
      // The reset form is usable at once, not stuck behind the old login.
      final send = find.widgetWithText(FilledButton, 'Send reset link');
      expect(tester.widget<FilledButton>(send).onPressed, isNotNull);

      reply.complete();
      await tester.pumpAndSettle();
      expect(continued, 0);
      expect(send, findsOne);
      expect(find.byType(SnackBar), findsNothing);

      await tester.ensureVisible(find.text('Back to sign in'));
      await tester.tap(find.text('Back to sign in'));
      await tester.pumpAndSettle();
      expect(error, findsNothing);
      expect(isRed(tester, email), isFalse);

      // The ignored reply did not count towards the cooldown.
      session
        ..reply = null
        ..failure = _wrong;
      await tester.enterText(password, 'secret1');
      await logIn(tester, times: 2);
      expect(loginButton, findsOne);
    });
  }

  testWidgets('closing the screen during a slow login is safe', (tester) async {
    await open(tester);
    final reply = session.reply = Completer<void>();
    await logIn(tester);
    await tester.pumpWidget(const SizedBox());
    reply.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(continued, 0);
  });
}
