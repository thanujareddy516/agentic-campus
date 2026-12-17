import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_agentic_ai_clg_managment/main.dart';
import 'package:material_ui/material_ui.dart';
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

  testWidgets('wide screens show an expandable feature rail', (tester) async {
    SharedPreferences.setMockInitialValues({
      'unisphere_first_guide_demo-student': true,
    });
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const UniSphereApp(configured: false, demoMode: true),
    );
    await tester.pump();

    expect(find.byTooltip('Expand navigation'), findsOneWidget);
    expect(find.byTooltip('Overview'), findsOneWidget);
    expect(find.byTooltip('AI Assistant'), findsOneWidget);

    await tester.tap(find.byTooltip('Expand navigation'));
    await tester.pump(const Duration(milliseconds: 240));
    await tester.pump();

    expect(find.text('Overview'), findsWidgets);
    expect(find.text('AI Assistant'), findsWidgets);
    final exception = tester.takeException();
    expect(exception, isNull);
  });

  testWidgets('app guide moves through all six highlights smoothly', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const UniSphereApp(configured: false, demoMode: true),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(find.text('1 of 6'), findsOneWidget);

    for (var step = 1; step < 6; step++) {
      await tester.tap(find.widgetWithText(FilledButton, 'Next'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(find.text('${step + 1} of 6'), findsOneWidget);
      final exception = tester.takeException();
      expect(exception, isNull);
    }
  });

  testWidgets('app guide can finish on a phone layout', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const UniSphereApp(configured: false, demoMode: true),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(find.text('1 of 6'), findsOneWidget);

    for (var step = 1; step < 6; step++) {
      await tester.tap(find.widgetWithText(FilledButton, 'Next'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(find.text('${step + 1} of 6'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
