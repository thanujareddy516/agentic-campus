import 'package:flutter_agentic_ai_clg_managment/attendance/manual_attendance_screen.dart';
import 'package:flutter_agentic_ai_clg_managment/services/unisphere_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class FakeManualAttendanceService extends UniSphereService {
  FakeManualAttendanceService({this.existingSession = false}) : super.demo();

  final bool existingSession;
  String? startedCourse;
  String? updatedSession;
  String? closedSession;
  Set<String> presentIds = {};
  Set<String> absentIds = {};

  @override
  Future<List<Map<String, dynamic>>> loadActiveCourseStudents(
    String courseId,
  ) async {
    expect(courseId, 'course-1');
    return [
      {
        'student_id': 'alice',
        'full_name': 'Alice',
        'roll_number': 'A01',
        'status': 'absent',
      },
      {
        'student_id': 'bob',
        'full_name': 'Bob',
        'roll_number': 'B02',
        'status': 'absent',
      },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> loadAttendanceSessionRecords(
    String sessionId,
  ) async => [
    {
      'student_id': 'alice',
      'full_name': 'Alice',
      'roll_number': 'A01',
      'status': 'present',
    },
    {
      'student_id': 'bob',
      'full_name': 'Bob',
      'roll_number': 'B02',
      'status': 'absent',
    },
  ];

  @override
  Future<String> startAttendanceSession(String courseId) async {
    startedCourse = courseId;
    return 'new-session';
  }

  @override
  Future<void> updateAttendanceStatuses({
    required String sessionId,
    required Set<String> presentStudentIds,
    required Set<String> absentStudentIds,
  }) async {
    updatedSession = sessionId;
    presentIds = {...presentStudentIds};
    absentIds = {...absentStudentIds};
  }

  @override
  Future<void> closeAttendanceSession(String sessionId) async {
    closedSession = sessionId;
  }
}

Future<void> openManualPage(
  WidgetTester tester,
  FakeManualAttendanceService service, {
  String? existingSessionId,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ManualAttendanceScreen(
                  service: service,
                  courseId: 'course-1',
                  courseName: 'Math',
                  existingSessionId: existingSessionId,
                ),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'manual attendance saves only present students and closes its session',
    (tester) async {
      final service = FakeManualAttendanceService();
      await openManualPage(tester, service);

      expect(find.text('Alice'), findsOneWidget);
      expect(find.text('Bob'), findsOneWidget);
      await tester.tap(find.byType(Switch).first);
      await tester.pump();
      await tester.tap(find.text('Save attendance'));
      await tester.pumpAndSettle();

      expect(service.startedCourse, 'course-1');
      expect(service.updatedSession, 'new-session');
      expect(service.presentIds, {'alice'});
      expect(service.absentIds, isEmpty);
      expect(service.closedSession, 'new-session');
    },
  );

  testWidgets('manual correction reuses the Bluetooth session', (tester) async {
    final service = FakeManualAttendanceService(existingSession: true);
    await openManualPage(tester, service, existingSessionId: 'ble-session');

    await tester.tap(find.byType(Switch).first);
    await tester.tap(find.byType(Switch).last);
    await tester.pump();
    await tester.tap(find.text('Save attendance'));
    await tester.pumpAndSettle();

    expect(service.startedCourse, isNull);
    expect(service.updatedSession, 'ble-session');
    expect(service.presentIds, {'bob'});
    expect(service.absentIds, {'alice'});
    expect(service.closedSession, isNull);
  });
}
