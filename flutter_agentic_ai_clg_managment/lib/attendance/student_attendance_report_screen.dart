import 'package:material_ui/material_ui.dart';

import '../services/unisphere_service.dart';
import '../widgets/motion.dart';

class StudentAttendanceReportScreen extends StatefulWidget {
  const StudentAttendanceReportScreen({required this.service, super.key});

  final UniSphereService service;

  @override
  State<StudentAttendanceReportScreen> createState() =>
      _StudentAttendanceReportScreenState();
}

class _StudentAttendanceReportScreenState
    extends State<StudentAttendanceReportScreen> {
  late Future<List<Map<String, dynamic>>> _sessions;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _sessions = widget.service.loadAttendanceReport();
  }

  Future<void> _changeStatus(
    String sessionId,
    String studentId,
    String status,
  ) async {
    try {
      await widget.service.updateAttendanceStatus(
        sessionId: sessionId,
        studentId: studentId,
        status: status,
      );
      if (mounted) setState(_reload);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update attendance: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _sessions,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Could not load attendance: ${snapshot.error}'),
                  TextButton(
                    onPressed: () => setState(_reload),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            );
          }
          final rows = snapshot.data ?? [];
          if (rows.isEmpty) {
            return const Center(
              child: Text('No student attendance sessions have been recorded.'),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Student attendance reports',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              ...staggeredWidgets(rows, _sessionCard),
            ],
          );
        },
      );

  Widget _sessionCard(Map<String, dynamic> session) {
    final records = (session['attendance_records'] as List? ?? [])
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
    final present = records.where((row) => row['status'] == 'present').length;
    final course = session['courses'];
    final courseName = course is Map
        ? '${course['code'] ?? ''}  ${course['name'] ?? ''}'
        : 'Course';

    return Card(
      child: ExpansionTile(
        title: Text(courseName),
        subtitle: Text(
          '${session['session_date']}  •  $present present of ${records.length}',
        ),
        children: [
          if (records.isEmpty)
            const ListTile(title: Text('No enrolled students were recorded.')),
          ...staggeredWidgets(
            records,
            (record) => _studentRow(session, record),
          ),
        ],
      ),
    );
  }

  Widget _studentRow(
    Map<String, dynamic> session,
    Map<String, dynamic> record,
  ) {
    final student = record['profiles'];
    final name = student is Map
        ? '${student['full_name'] ?? 'Student'}  ${student['roll_number'] ?? ''}'
        : 'Student';
    final isPresent = record['status'] == 'present';
    return ListTile(
      leading: Icon(
        isPresent ? Icons.check_circle : Icons.cancel_outlined,
        color: isPresent ? Colors.green : Colors.redAccent,
      ),
      title: Text(name),
      subtitle: Text(isPresent ? 'Present' : 'Absent'),
      trailing: PopupMenuButton<String>(
        tooltip: 'Change attendance',
        onSelected: (status) => _changeStatus(
          session['id'].toString(),
          record['student_id']?.toString() ??
              (student is Map ? student['id']?.toString() ?? '' : ''),
          status,
        ),
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'present', child: Text('Mark present')),
          PopupMenuItem(value: 'absent', child: Text('Mark absent')),
        ],
      ),
    );
  }
}
