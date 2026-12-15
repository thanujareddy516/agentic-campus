import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_agentic_ai_clg_managment/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Coursework opens with Material localizations', (tester) async {
    SharedPreferences.setMockInitialValues({
      'unisphere_first_guide_demo-student': true,
    });
    await tester.pumpWidget(
      const UniSphereApp(configured: false, demoMode: true),
    );

    await tester.tap(find.byTooltip('Open features'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Coursework'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Assignments'), findsWidgets);
    expect(find.text('Materials'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
