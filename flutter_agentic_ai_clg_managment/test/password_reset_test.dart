import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_agentic_ai_clg_managment/screens/sign_in_screen.dart';

void main() {
  testWidgets(
    'Reset carries over email, rejects invalid input and allows back',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SignInScreen(url: 'https://example.com', publicKey: 'test'),
        ),
      );
      await tester.enterText(find.byType(TextField).first, 'invalid');
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      expect(find.text('invalid'), findsOneWidget);
      await tester.tap(find.text('Send reset code'));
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
