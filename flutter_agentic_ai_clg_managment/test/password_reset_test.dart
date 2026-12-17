import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_agentic_ai_clg_managment/screens/sign_in_screen.dart';

void main() {
  for (final lookup in [false, true]) {
    testWidgets('Atria recovery via Supabase with lookup enabled: $lookup', (
      tester,
    ) async {
      final paths = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: ResetPasswordScreen(
            url: 'https://example.com',
            publicKey: 'test',
            backendUrl: lookup ? 'https://example.com' : null,
            email: ' Student@AtriaUniversity.edu.in ',
            httpClient: MockClient((request) async {
              paths.add(request.url.path);
              if (request.url.path == '/password-reset') {
                return http.Response('{}', 404);
              }
              expect(request.body, contains('student@atriauniversity.edu.in'));
              return http.Response('{}', 200);
            }),
          ),
        ),
      );
      await tester.tap(find.text('Send reset link'));
      await tester.pumpAndSettle();
      expect(paths, [if (lookup) '/password-reset', '/auth/v1/recover']);
      expect(find.textContaining('Reset requested.'), findsOneWidget);
    });
  }

  for (final (status, body, expected) in [
    (200, '{"registered":true}', 'is registered. Check your inbox'),
    (200, '{"registered":false}', 'This email is not registered'),
    (503, '{}', 'Could not verify this email'),
  ]) {
    testWidgets('Recovery shows $expected', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ResetPasswordScreen(
            url: 'https://example.com',
            publicKey: 'test',
            backendUrl: 'https://example.com',
            email: 'student@atriauniversity.edu.in',
            httpClient: MockClient(
              (request) async => http.Response(body, status),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Send reset link'));
      await tester.pumpAndSettle();
      expect(find.textContaining(expected), findsOneWidget);
      expect(
        find.text('Resend reset link'),
        body.contains('true') ? findsOneWidget : findsNothing,
      );
    });
  }

  testWidgets('Personal reset locks the signed-in email', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ResetPasswordScreen(
          url: 'https://example.com',
          publicKey: 'test',
          email: 'student@example.edu',
          signedIn: true,
        ),
      ),
    );
    expect(find.text('student@example.edu'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
    expect(find.text('Send reset link'), findsOneWidget);
  });

  testWidgets(
    'Reset carries over email, rejects invalid input and allows back',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SignInScreen(
            backendUrl: 'https://example.com',
            url: 'https://example.com',
            publicKey: 'test',
          ),
        ),
      );
      await tester.enterText(find.byType(TextField).first, 'invalid');
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      expect(find.text('invalid'), findsOneWidget);
      await tester.tap(find.text('Send reset link'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid email.'), findsOneWidget);
      await tester.pageBack();
      // The login animation repeats, so only advance the route transition.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Sign in'), findsOneWidget);
    },
  );
}
