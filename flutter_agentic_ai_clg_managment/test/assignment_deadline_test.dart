// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_agentic_ai_clg_managment/screens/assignments_screen.dart';
import 'package:flutter_agentic_ai_clg_managment/services/unisphere_service.dart';

class _Assignments extends UniSphereService {
  _Assignments(this.due) : super.demo();
  final DateTime due;

  @override
  Future<List<Map<String, dynamic>>> loadAssignments() async => [
    {
      'id': 'task',
      'created_by': 'teacher',
      'title': 'Essay',
      'due_at': due.toUtc().toIso8601String(),
    },
  ];

  @override
  Future<Map<String, dynamic>?> loadMySubmission(String assignmentId) async =>
      null;

  Widget screen(String role) => MaterialApp(
    home: Scaffold(
      body: AssignmentsScreen(
        service: this,
        profile: {'role': role, 'id': role},
      ),
    ),
  );
}

void main() {
  testWidgets('Closed assignments disable submission', (tester) async {
    await tester.pumpWidget(
      _Assignments(DateTime.now().subtract(const Duration(minutes: 1)))
          .screen('student'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Submissions closed'), findsOneWidget);
    expect(find.text('Submit work'), findsNothing);
  });

  testWidgets('Local deadline appears on the card and submission dialog', (
    tester,
  ) async {
    final due = DateTime.now()
        .add(const Duration(days: 1))
        .copyWith(hour: 15, minute: 42);
    await tester.pumpWidget(_Assignments(due).screen('student'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit work'));
    await tester.pumpAndSettle();
    expect(find.textContaining(':42'), findsNWidgets(2));
    expect(find.textContaining('(local time)'), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Teachers can choose time separately and review overdue work', (
    tester,
  ) async {
    await tester.pumpWidget(_Assignments(DateTime(2020)).screen('teacher'));
    await tester.pumpAndSettle();
    expect(find.text('View submissions'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.schedule));
    await tester.pumpAndSettle();
    expect(find.byType(TimePickerDialog), findsOneWidget);
  });
}
