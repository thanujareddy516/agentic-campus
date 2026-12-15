import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_agentic_ai_clg_managment/main.dart';

void main() {
  testWidgets('Coursework opens with Material localizations', (tester) async {
    await tester.pumpWidget(
      const UniSphereApp(configured: false, demoMode: true),
    );

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Coursework'));
    await tester.pumpAndSettle();

    expect(find.text('Assignments'), findsWidgets);
    expect(find.text('Materials'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
