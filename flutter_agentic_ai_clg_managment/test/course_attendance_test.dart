// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_agentic_ai_clg_managment/screens/feature_screen.dart';
import 'package:flutter_agentic_ai_clg_managment/services/unisphere_service.dart';

class _Courses extends UniSphereService {
  _Courses() : super.demo();
  bool offline = false;

  @override
  Future<List<Map<String, dynamic>>> loadMyCourses(String role) async => [
    for (final id in ['CS', 'Math', 'English']) {'id': id, 'code': id},
  ];

  @override
  Future<Map<String, ({int attended, int total})>>
  loadCourseAttendance() async {
    if (offline) throw Exception('offline');
    return {'Math': (attended: 0, total: 2), 'CS': (attended: 2, total: 3)};
  }
}

void main() {
  testWidgets('Course totals distinguish zero attendance from no classes', (
    tester,
  ) async {
    final service = _Courses();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FeatureScreen(
            page: 'My Courses',
            profile: const {'role': 'student'},
            service: service,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final entry in {
      'CS': 'Attendance 67% · 2 of 3 classes',
      'Math': 'Attendance 0% · 0 of 2 classes',
      'English': 'Attendance · No completed classes',
    }.entries) {
      final card = find.ancestor(
        of: find.textContaining(entry.key),
        matching: find.byType(Card),
      );
      expect(
        find.descendant(of: card, matching: find.text(entry.value)),
        findsOneWidget,
      );
    }
    service.offline = true;
    await tester.tap(find.text('Refresh attendance'));
    await tester.pumpAndSettle();
    expect(find.text('Attendance unavailable'), findsNWidgets(3));
    expect(find.textContaining('Math'), findsOneWidget);
  });
}
