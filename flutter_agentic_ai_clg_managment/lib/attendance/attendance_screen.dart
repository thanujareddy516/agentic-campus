import 'package:flutter/material.dart';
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
  return StudentAttendanceScreen(profile: profile);
    }
    if (role == 'teacher') {
  return TeacherAttendanceScreen(service: service);
    }

    return const Center(child: Text('Attendance is available to students and teachers.'));
  }
}