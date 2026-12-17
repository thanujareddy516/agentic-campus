import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_agentic_ai_clg_managment/screens/password_request.dart';

void main() {
  for (final message in [
    'update my password',
    'Could you please update my password for me?',
    'I want to change my own password now',
    'Forgot password?',
    'Can I reset my account password?',
    'Please send my password reset link',
    'Password reset',
  ]) {
    test(message, () => expect(isPasswordResetRequest(message), isTrue));
  }
  for (final message in [
    "Reset another student's password",
    "Change Alex's password",
    'Update password for another user',
    'Update my profile',
    'Show my password',
  ]) {
    test(message, () => expect(isPasswordResetRequest(message), isFalse));
  }
}
