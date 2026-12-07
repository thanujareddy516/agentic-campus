// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.


import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_agentic_ai_clg_managment/main.dart';

void main() {
  testWidgets('UniSphere explains required setup when keys are missing',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const UniSphereApp(configured: false, demoMode: false),
    );

    expect(find.text('UniSphere needs its public connection settings'),
        findsOneWidget);
    expect(find.textContaining('SUPABASE_PUBLISHABLE_KEY'), findsOneWidget);
  });
}
