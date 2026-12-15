import 'package:material_ui/material_ui.dart';

import 'student_attendance_report_screen.dart';
import 'student_attendance_screen.dart';
import '../services/unisphere_service.dart';
import 'teacher_attendance_screen.dart';

class AttendanceScreen extends StatelessWidget {
  const AttendanceScreen({
    required this.profile,
    required this.service,
    super.key,
  });

  final Map<String, dynamic> profile;
  final UniSphereService service;

  @override
  Widget build(BuildContext context) {
    final role = profile['role']?.toString();

    if (role == 'student') {
      return StudentAttendanceScreen(profile: profile, service: service);
    }
    if (role == 'teacher') {
      return TeacherAttendanceScreen(service: service);
    }
    if (role == 'admin') {
      return StudentAttendanceReportScreen(service: service);
    }

    return const Center(
      child: Text('Attendance is not available for this account.'),
    );
  }
}
