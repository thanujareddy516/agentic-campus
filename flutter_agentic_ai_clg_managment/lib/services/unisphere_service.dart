import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Keeps the app's real backend calls in one place.
class UniSphereService {
  static const Map<String, dynamic> demoProfile = {
    'id': 'demo-student',
    'full_name': 'Aarav Sharma',
    'email': 'aarav@example.edu',
    'role': 'student',
    'roll_number': 'CSE-2026-014',
    'employee_id': null,
    'semester': 3,
    'is_active': true,
    'approval_status': 'approved',
    'departments': {'name': 'Computer Science', 'code': 'CSE'},
  };

  UniSphereService(this.client, this.apiBaseUrl) : demoMode = false;

  UniSphereService.demo() : client = null, apiBaseUrl = '', demoMode = true;

  final SupabaseClient? client;
  final String apiBaseUrl;
  final bool demoMode;

  String get userId => demoMode ? 'demo-student' : client!.auth.currentUser!.id;
  String get accessToken => client!.auth.currentSession!.accessToken;

  Future<Map<String, dynamic>> loadProfile() async {
    if (demoMode) return demoProfile;
    final row = await client!
        .from('profiles')
        .select(
          'id,full_name,email,role,roll_number,employee_id,semester,is_active,approval_status,departments(name,code)',
        )
        .eq('id', userId)
        .single();
    return Map<String, dynamic>.from(row);
  }

  Future<List<Map<String, dynamic>>> loadTimetable(String role) async {
    if (demoMode) {
      return [
        {
          'day_of_week': 1,
          'start_time': '09:00',
          'end_time': '10:00',
          'courses': {'code': 'CS201', 'name': 'Data Structures'},
          'classrooms': {'name': 'Room 204'},
          'profiles': {'full_name': 'Dr. Meera Rao'},
        },
        {
          'day_of_week': 1,
          'start_time': '11:00',
          'end_time': '12:00',
          'courses': {'code': 'MA203', 'name': 'Discrete Mathematics'},
          'classrooms': {'name': 'Room 105'},
          'profiles': {'full_name': 'Prof. Kiran Das'},
        },
        {
          'day_of_week': 3,
          'start_time': '10:00',
          'end_time': '11:00',
          'courses': {'code': 'CS205', 'name': 'Database Systems'},
          'classrooms': {'name': 'Lab 2'},
          'profiles': {'full_name': 'Dr. Leena Iyer'},
        },
      ];
    }
    var query = client!
        .from('timetable_entries')
        .select(
          'id,course_id,faculty_id,classroom_id,day_of_week,start_time,end_time,'
          'courses(code,name),classrooms(name,building),'
          'profiles!timetable_entries_faculty_id_fkey(full_name)',
        );
    if (role == 'student') {
      final enrollments = await client!
          .from('student_enrollments')
          .select('course_id')
          .eq('student_id', userId)
          .eq('status', 'active');
      final ids = enrollments.map((row) => row['course_id'] as String).toList();
      if (ids.isEmpty) return [];
      query = query.inFilter('course_id', ids);
    } else if (role == 'teacher') {
      query = query.eq('faculty_id', userId);
    }
    // Supabase's .order() sorts descending unless told otherwise: Monday first, earliest class first.
    final rows = await query
        .order('day_of_week', ascending: true)
        .order('start_time', ascending: true);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<List<Map<String, dynamic>>> loadAnnouncements() async {
    if (demoMode) {
      return [
        {
          'title': 'Mid-semester timetable',
          'body': 'The mid-semester timetable is now available in the student portal.',
          'created_at': '2026-12-05T09:00:00Z',
          'courses': {'code': null},
          'profiles': {'full_name': 'Campus Office'},
        },
        {
          'title': 'Computer Science workshop',
          'body': 'Join the department workshop this Friday at 2:00 PM.',
          'created_at': '2026-12-03T12:30:00Z',
          'courses': {'code': 'CSE'},
          'profiles': {'full_name': 'Dr. Meera Rao'},
        },
      ];
    }
    final rows = await client!
        .from('announcements')
        .select(
          'id,author_id,title,body,created_at,courses(code),profiles!announcements_author_id_fkey(full_name)',
        )
        .order('created_at', ascending: false);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<List<Map<String, dynamic>>> loadTeacherSubmissionsToReview() async {
    if (demoMode) return [];
    final rows = await client!
        .from('assignment_submissions')
        .select(
          'id,assignment_id,submitted_at,'
          'profiles!assignment_submissions_student_id_fkey(full_name,roll_number),'
          'assignments!inner(title,courses(code,name))',
        )
        .isFilter('grade', null)
        .order('submitted_at', ascending: false)
        .limit(30);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<Map<String, int>> loadCampusSnapshot() async {
    if (demoMode) {
      return {'students': 0, 'faculty': 0, 'courses': 0};
    }
    final studentsFuture = client!
        .from('profiles')
        .select('id')
        .eq('role', 'student')
        .eq('is_active', true)
        .count(CountOption.exact);
    final facultyFuture = client!
        .from('profiles')
        .select('id')
        .eq('role', 'teacher')
        .eq('is_active', true)
        .count(CountOption.exact);
    final coursesFuture = client!
        .from('courses')
        .select('id')
        .count(CountOption.exact);
    final counts = await Future.wait([
      studentsFuture,
      facultyFuture,
      coursesFuture,
    ]);
    return {
      'students': counts[0].count,
      'faculty': counts[1].count,
      'courses': counts[2].count,
    };
  }

  Future<List<Map<String, dynamic>>> loadPendingAccounts() async {
    if (demoMode) return [];
    final result = await manageUser({'action': 'list_pending'});
    return (result['users'] as List? ?? [])
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  Future<List<Map<String, dynamic>>> loadCourseDepartments() async {
    if (demoMode) return [];
    return await client!
        .from('departments')
        .select('id,code,name')
        .order('name');
  }

  Future<List<Map<String, dynamic>>> loadAccountCourseCatalog() async {
    if (demoMode) return [];
    final rows = await client!.from('courses').select('code,name').order('code');
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> createCourse({
    required String code,
    required String name,
    required int credits,
    int? semester,
    String? departmentId,
  }) async {
    await client!.from('courses').insert({
      'code': code,
      'name': name,
      'credits': credits,
      'semester': semester,
      'department_id': departmentId,
      'created_by': userId,
    });
  }

  Future<void> deleteCourse(String id) async {
    final removed = await client!
        .from('courses')
        .delete()
        .eq('id', id)
        .select('id');
    if (removed.isEmpty) {
      throw StateError('Course no longer exists or deletion is not allowed.');
    }
  }

  Future<List<Map<String, dynamic>>> loadMyCourses(String role) async {
    if (demoMode) return [];
    if (role == 'admin') {
      final allCourses = await client!
          .from('courses')
          .select('id,code,name,credits,semester')
          .order('code', ascending: true);
      return allCourses.map((row) => Map<String, dynamic>.from(row)).toList();
    }
    List<dynamic> ids = [];
    if (role == 'student') {
      final rows = await client!
          .from('student_enrollments')
          .select('course_id')
          .eq('student_id', userId)
          .eq('status', 'active');
      ids = rows.map((row) => row['course_id']).toList();
    } else if (role == 'teacher') {
      final scheduledCourses = client!
          .from('timetable_entries')
          .select('course_id')
          .eq('faculty_id', userId)
          .then((rows) => rows);
      // Courses this teacher created (they may not have classes yet).
      final createdCourses = client!
          .from('courses')
          .select('id')
          .eq('created_by', userId)
          .then((rows) => rows);
      final rows = await scheduledCourses;
      final created = await createdCourses;
      ids = rows.map((row) => row['course_id']).toList();
      ids.addAll(created.map((row) => row['id']));
    }
    ids = ids.toSet().toList();
    if (ids.isEmpty) return [];
    final courses = await client!
        .from('courses')
        .select(
          role == 'teacher'
              ? 'id,code,name,credits,semester,created_by'
              : 'id,code,name,credits,semester',
        )
        .inFilter('id', ids)
        .order('code', ascending: true);
    return courses.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<List<Map<String, dynamic>>> loadClassrooms() async {
    final rows = await client!
        .from('classrooms')
        .select('id,name,building')
        .order('name');
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<List<Map<String, dynamic>>> loadTeachers() async {
    final rows = await client!
        .from('profiles')
        .select('id,full_name')
        .eq('role', 'teacher')
        .eq('is_active', true)
        .order('full_name');
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> saveTimetableEntry({
    String? id,
    required String courseId,
    required String teacherId,
    String? classroomId,
    required int dayOfWeek,
    required String startTime,
    required String endTime,
  }) async {
    final entry = {
      'course_id': courseId,
      'faculty_id': teacherId,
      'classroom_id': classroomId,
      'day_of_week': dayOfWeek,
      'start_time': startTime,
      'end_time': endTime,
    };
    if (id == null) {
      await client!.from('timetable_entries').insert(entry);
    } else {
      await client!.from('timetable_entries').update(entry).eq('id', id);
    }
  }

  Future<void> deleteTimetableEntry(String id) async {
    await client!.from('timetable_entries').delete().eq('id', id);
  }

  Future<void> updateEnrollmentSection({
    required String enrollmentId,
    required String section,
  }) async {
    final value = section.trim();
    await client!
        .from('student_enrollments')
        .update({'section': value.isEmpty ? null : value})
        .eq('id', enrollmentId);
  }

  Future<List<Map<String, dynamic>>> loadAdminCourseSections() async {
    final courseRowsFuture = client!
        .from('courses')
        .select('id,code,name,semester,credits')
        .order('code')
        .then((rows) => rows);
    final enrollmentRowsFuture = client!
        .from('student_enrollments')
        .select(
          'id,student_id,course_id,section,'
          'profiles!student_enrollments_student_id_fkey(full_name,roll_number)',
        )
        .eq('status', 'active')
        .then((rows) => rows);
    final courseRows = await courseRowsFuture;
    final enrollmentRows = await enrollmentRowsFuture;

    final studentsByCourse = <String, List<Map<String, dynamic>>>{};
    for (final row in enrollmentRows) {
      final courseId = row['course_id']?.toString();
      final profile = row['profiles'];
      if (courseId == null || profile is! Map) continue;
      studentsByCourse.putIfAbsent(courseId, () => []).add({
        'enrollment_id': row['id'],
        'section': row['section'],
        ...Map<String, dynamic>.from(profile),
      });
    }

    return courseRows.map((row) {
      final course = Map<String, dynamic>.from(row);
      course['students'] = studentsByCourse[course['id']] ?? [];
      return course;
    }).toList();
  }

  Future<List<Map<String, dynamic>>> loadAssignments() async {
    final rows = await client!
        .from('assignments')
        .select(
          'id,course_id,title,description,due_at,created_at,created_by,'
          'courses(code,name),profiles!assignments_created_by_fkey(full_name)',
        )
        .order('due_at');
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> createAssignment({
    required String courseId,
    required String title,
    required String description,
    required DateTime dueAt,
  }) async {
    await client!.from('assignments').insert({
      'course_id': courseId,
      'title': title,
      'description': description,
      'due_at': dueAt.toUtc().toIso8601String(),
    });
  }

  Future<void> deleteAssignment(String id) async {
    await client!.from('assignments').delete().eq('id', id);
  }

  Future<List<Map<String, dynamic>>> loadSubmissions(
    String assignmentId,
  ) async {
    final rows = await client!
        .from('assignment_submissions')
        .select(
          'id,assignment_id,student_id,response,file_path,submitted_at,grade,feedback,'
          'profiles!assignment_submissions_student_id_fkey(full_name,roll_number)',
        )
        .eq('assignment_id', assignmentId)
        .order('submitted_at', ascending: false);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<Map<String, dynamic>?> loadMySubmission(String assignmentId) async {
    final rows = await client!
        .from('assignment_submissions')
        .select('id,response,file_path,submitted_at,grade,feedback')
        .eq('assignment_id', assignmentId)
        .eq('student_id', userId);
    if (rows.isEmpty) return null;
    return Map<String, dynamic>.from(rows.first);
  }

  Future<void> submitAssignment({
    required String assignmentId,
    required String courseId,
    required String response,
    String? fileName,
    Uint8List? fileBytes,
  }) async {
    String? filePath;
    final oldSubmission = await loadMySubmission(assignmentId);
    if (fileName != null && fileBytes != null) {
      final safeName = _safeFileName(fileName);
      filePath =
          'submissions/$courseId/$userId/${DateTime.now().microsecondsSinceEpoch}_$safeName';
      await client!.storage
          .from('course-files')
          .uploadBinary(
            filePath,
            fileBytes,
            fileOptions: FileOptions(contentType: _fileContentType(fileName)),
          );
    }

    try {
      await client!.from('assignment_submissions').upsert({
        'assignment_id': assignmentId,
        'student_id': userId,
        'response': response,
        'file_path': filePath,
        'submitted_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'assignment_id,student_id');
      final oldPath = oldSubmission?['file_path']?.toString();
      if (oldPath != null && oldPath != filePath) {
        await client!.storage.from('course-files').remove([oldPath]);
      }
    } catch (_) {
      if (filePath != null) {
        await client!.storage.from('course-files').remove([filePath]);
      }
      rethrow;
    }
  }

  Future<void> gradeSubmission({
    required String id,
    required String grade,
    required String feedback,
  }) async {
    await client!
        .from('assignment_submissions')
        .update({
          'grade': double.tryParse(grade),
          'feedback': feedback,
          'graded_by': userId,
          'graded_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', id);
  }

  Future<String> createFileLink(String path) {
    return client!.storage.from('course-files').createSignedUrl(path, 3600);
  }

  Future<void> uploadCourseMaterial({
    required String courseId,
    required String title,
    required String description,
    required String fileName,
    required Uint8List fileBytes,
  }) async {
    final safeName = _safeFileName(fileName);
    final path =
        'materials/$courseId/${DateTime.now().microsecondsSinceEpoch}_$safeName';
    await client!.storage
        .from('course-files')
        .uploadBinary(
          path,
          fileBytes,
          fileOptions: FileOptions(contentType: _fileContentType(fileName)),
        );
    try {
      await client!.from('course_materials').insert({
        'course_id': courseId,
        'title': title,
        'description': description,
        'original_file_name': fileName,
        'file_path': path,
      });
    } catch (_) {
      await client!.storage.from('course-files').remove([path]);
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> loadCourseMaterials() async {
    final rows = await client!
        .from('course_materials')
        .select(
          'id,course_id,uploaded_by,title,description,original_file_name,file_path,created_at,'
          'courses(code,name),profiles!course_materials_uploaded_by_fkey(full_name)',
        )
        .order('created_at', ascending: false);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> deleteCourseMaterial(String id, String filePath) async {
    await client!.from('course_materials').delete().eq('id', id);
    await client!.storage.from('course-files').remove([filePath]);
  }

  Future<String> startAttendanceSession(String courseId) async {
    final session = await client!
        .from('attendance_sessions')
        .insert({'course_id': courseId, 'teacher_id': userId})
        .select('id')
        .single();
    final students = await client!
        .from('student_enrollments')
        .select('student_id')
        .eq('course_id', courseId)
        .eq('status', 'active');
    if (students.isNotEmpty) {
      await client!.from('attendance_records').insert([
        for (final student in students)
          {
            'session_id': session['id'],
            'student_id': student['student_id'],
            'status': 'absent',
          },
      ]);
    }
    return session['id'].toString();
  }

  Future<List<Map<String, dynamic>>> loadActiveCourseStudents(
    String courseId,
  ) async {
    final rows = await client!
        .from('student_enrollments')
        .select(
          'student_id,profiles!student_enrollments_student_id_fkey(full_name,roll_number)',
        )
        .eq('course_id', courseId)
        .eq('status', 'active');
    return rows.map((row) {
      final profile = row['profiles'];
      return {
        'student_id': row['student_id'],
        'full_name': profile is Map ? profile['full_name'] : null,
        'roll_number': profile is Map ? profile['roll_number'] : null,
        'status': 'absent',
      };
    }).toList();
  }

  Future<List<Map<String, dynamic>>> loadAttendanceSessionRecords(
    String sessionId,
  ) async {
    final rows = await client!
        .from('attendance_records')
        .select(
          'student_id,status,profiles!attendance_records_student_id_fkey(full_name,roll_number)',
        )
        .eq('session_id', sessionId);
    return rows.map((row) {
      final profile = row['profiles'];
      return {
        'student_id': row['student_id'],
        'full_name': profile is Map ? profile['full_name'] : null,
        'roll_number': profile is Map ? profile['roll_number'] : null,
        'status': row['status'],
      };
    }).toList();
  }

  Future<void> updateAttendanceStatuses({
    required String sessionId,
    required Set<String> presentStudentIds,
    required Set<String> absentStudentIds,
  }) async {
    Future<void> update(Set<String> ids, String status) async {
      if (ids.isEmpty) return;
      final rows = await client!
          .from('attendance_records')
          .update({
            'status': status,
            'checked_in_at': status == 'present'
                ? DateTime.now().toUtc().toIso8601String()
                : null,
          })
          .eq('session_id', sessionId)
          .inFilter('student_id', ids.toList())
          .select('student_id');
      if (rows.length != ids.length) {
        throw Exception('Some attendance records could not be updated.');
      }
    }

    await update(presentStudentIds, 'present');
    await update(absentStudentIds, 'absent');
  }

  Future<Map<String, dynamic>?> issueAttendanceBeacon() async {
    final result = await client!.rpc('issue_attendance_beacon');
    if (result is! List || result.isEmpty) return null;
    return Map<String, dynamic>.from(result.first as Map);
  }

  Future<String> recordAttendanceCheckIn({
    required String sessionId,
    required String token,
  }) async {
    final roll = await client!.rpc(
      'confirm_attendance_beacon',
      params: {'p_session_id': sessionId, 'p_token': token},
    );
    return roll.toString();
  }

  Future<void> closeAttendanceSession(String sessionId) async {
    await client!
        .from('attendance_sessions')
        .update({'closed_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', sessionId);
  }

  Future<Map<String, ({int attended, int total})>>
  loadCourseAttendance() async {
    if (demoMode) return {};
    final rows = await client!.rpc('my_course_attendance');
    return {
      for (final row in rows)
        row['course_id'] as String: (
          attended: row['attended'] as int,
          total: row['total'] as int,
        ),
    };
  }

  Future<List<Map<String, dynamic>>> loadMyAttendance() async {
    final rows = await client!
        .from('attendance_records')
        .select(
          'session_id,status,checked_in_at,attendance_sessions(session_date,closed_at,courses(code,name))',
        )
        .eq('student_id', userId)
        .order('created_at', ascending: false);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<List<Map<String, dynamic>>> loadAttendanceReport() async {
    final rows = await client!
        .from('attendance_sessions')
        .select(
          'id,session_date,opened_at,closed_at,courses(code,name),'
          'profiles!attendance_sessions_teacher_id_fkey(full_name),'
          'attendance_records(id,session_id,student_id,status,checked_in_at,'
          'profiles!attendance_records_student_id_fkey(full_name,roll_number))',
        )
        .order('opened_at', ascending: false);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<List<Map<String, dynamic>>> loadAtRiskStudents({
    double attendanceThreshold = 0.75,
  }) async {
    if (demoMode) return [];
    final rows = await client!
        .from('attendance_records')
        .select(
          'student_id,status,attendance_sessions(closed_at),'
          'profiles!attendance_records_student_id_fkey(full_name,roll_number)',
        );
    final totals = <String, ({int attended, int recorded, Map profile})>{};
    for (final row in rows) {
      final session = row['attendance_sessions'];
      if (session is! Map || session['closed_at'] == null) continue;
      final studentId = row['student_id']?.toString();
      if (studentId == null) continue;
      final previous = totals[studentId];
      final profile = row['profiles'] is Map
          ? Map<String, dynamic>.from(row['profiles'] as Map)
          : <String, dynamic>{};
      totals[studentId] = (
        attended:
            (previous?.attended ?? 0) + (row['status'] == 'present' ? 1 : 0),
        recorded: (previous?.recorded ?? 0) + 1,
        profile: profile.isNotEmpty ? profile : (previous?.profile ?? profile),
      );
    }
    return [
      for (final entry in totals.entries)
        if (entry.value.recorded > 0 &&
            entry.value.attended / entry.value.recorded < attendanceThreshold)
          {
            'student_id': entry.key,
            'full_name': entry.value.profile['full_name'] ?? 'Student',
            'roll_number': entry.value.profile['roll_number'] ?? '',
            'attendance_percent':
                (entry.value.attended / entry.value.recorded * 100).round(),
          },
    ]..sort(
      (a, b) => (a['attendance_percent'] as int).compareTo(
        b['attendance_percent'] as int,
      ),
    );
  }

  Future<void> updateAttendanceStatus({
    required String sessionId,
    required String studentId,
    required String status,
  }) async {
    await client!
        .from('attendance_records')
        .update({
          'status': status,
          'checked_in_at': status == 'present'
              ? DateTime.now().toUtc().toIso8601String()
              : null,
        })
        .eq('session_id', sessionId)
        .eq('student_id', studentId);
  }

  String _safeFileName(String name) {
    return name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  }

  String _fileContentType(String name) {
    switch (name.split('.').last.toLowerCase()) {
      case 'pdf':
        return 'application/pdf';
      case 'png':
        return 'image/png';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'doc':
        return 'application/msword';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'ppt':
        return 'application/vnd.ms-powerpoint';
      case 'pptx':
        return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
      default:
        return 'application/octet-stream';
    }
  }

  Future<List<Map<String, dynamic>>> loadMyStudents() async {
    if (demoMode) return [];
    final rows = await client!
        .from('student_enrollments')
        .select(
          'id,student_id,section,courses(code,name),'
          'profiles!student_enrollments_student_id_fkey(full_name,roll_number)',
        )
        .eq('status', 'active');
    return rows.map((row) {
      final enrollment = Map<String, dynamic>.from(row);
      final profile = row['profiles'];
      if (profile is Map) enrollment.addAll(Map<String, dynamic>.from(profile));
      enrollment['course'] = row['courses'];
      return enrollment;
    }).toList();
  }

  Future<void> createAnnouncement({
    required String title,
    required String body,
    String? courseId,
  }) async {
    if (demoMode) throw Exception('Announcements are read-only in demo mode.');
    final announcement = <String, dynamic>{'title': title, 'body': body};
    if (courseId != null) {
      announcement['course_id'] = courseId;
    }
    await client!.from('announcements').insert(announcement);
  }

  Future<void> updateAnnouncement({
    required String id,
    required String title,
    required String body,
  }) async {
    await client!
        .from('announcements')
        .update({'title': title, 'body': body})
        .eq('id', id);
  }

  Future<void> deleteAnnouncement(String id) async {
    await client!.from('announcements').delete().eq('id', id);
  }

  Future<void> applyForLeave({
    required String fromDate,
    required String toDate,
    required String reason,
  }) async {
    if (demoMode) throw Exception('Leave requests are read-only in demo mode.');
    await client!.from('leave_requests').insert({
      'from_date': fromDate,
      'to_date': toDate,
      'reason': reason,
    });
  }

  Future<void> cancelLeaveRequest(String requestId) async {
    if (demoMode) throw Exception('Leave requests are read-only in demo mode.');
    await client!
        .from('leave_requests')
        .delete()
        .eq('id', requestId)
        .eq('status', 'pending');
  }

  Future<void> reviewLeaveRequest({
    required String requestId,
    required String decision,
    String? note,
  }) async {
    if (demoMode) throw Exception('Leave requests are read-only in demo mode.');
    final result = await client!.rpc(
      'review_leave_request',
      params: {'p_leave_id': requestId, 'p_decision': decision, 'p_note': note},
    );
    if (result is Map && result['success'] != true) {
      throw Exception(
        'This request could not be reviewed. It may have changed already.',
      );
    }
  }

  Future<List<Map<String, dynamic>>> loadLeaveRequests(String role) async {
    if (demoMode) {
      return [
        {
          'from_date': '2026-12-12',
          'to_date': '2026-12-13',
          'reason': 'Family event',
          'status': 'pending',
          'review_note': null,
          'courses': {'code': 'CS201'},
          'profiles': {
            'full_name': 'Aarav Sharma',
            'roll_number': 'CSE-2026-014',
          },
        },
        {
          'from_date': '2026-11-02',
          'to_date': '2026-11-02',
          'reason': 'Medical appointment',
          'status': 'approved',
          'review_note': 'Approved by your faculty advisor.',
          'courses': {'code': 'MA203'},
          'profiles': {
            'full_name': 'Aarav Sharma',
            'roll_number': 'CSE-2026-014',
          },
        },
      ];
    }
    var query = client!
        .from('leave_requests')
        .select(
          'id,from_date,to_date,reason,status,review_note,course_id,'
          'courses(code),profiles!leave_requests_student_id_fkey(full_name,roll_number)',
        );
    if (role == 'student') query = query.eq('student_id', userId);
    final rows = await query.order('created_at', ascending: false);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<List<Map<String, dynamic>>> loadMessages() async {
    if (demoMode) {
      return [
        {
          'sender_id': 'demo-faculty',
          'recipient_id': userId,
          'body': 'Please bring your project outline to class tomorrow.',
          'read_at': '2026-12-06T08:00:00Z',
          'created_at': '2026-12-06T08:00:00Z',
          'sender': {'full_name': 'Dr. Meera Rao'},
          'recipient': {'full_name': 'Aarav Sharma'},
        },
        {
          'sender_id': userId,
          'recipient_id': 'demo-faculty',
          'body': 'Thank you, I will bring it.',
          'read_at': null,
          'created_at': '2026-12-05T14:15:00Z',
          'sender': {'full_name': 'Aarav Sharma'},
          'recipient': {'full_name': 'Dr. Meera Rao'},
        },
      ];
    }
    final rows = await client!
        .from('messages')
        .select(
          'id,sender_id,recipient_id,body,read_at,created_at,'
          'sender:profiles!messages_sender_id_fkey(full_name),'
          'recipient:profiles!messages_recipient_id_fkey(full_name)',
        )
        .or('sender_id.eq.$userId,recipient_id.eq.$userId')
        .order('created_at', ascending: false);
    final messages = rows.map((row) => Map<String, dynamic>.from(row)).toList();
    final unreadIds = messages
        .where((row) => row['recipient_id'] == userId && row['read_at'] == null)
        .map((row) => row['id'])
        .toList();
    if (unreadIds.isNotEmpty) {
      await client!.rpc('mark_messages_read', params: {'p_ids': unreadIds});
    }
    return messages;
  }

  Future<List<Map<String, dynamic>>> loadMessageRecipients() async {
    if (demoMode) return [];
    final profiles = await client!
        .from('profiles')
        .select('id,full_name,role')
        .neq('id', userId)
        .eq('is_active', true)
        .order('full_name');
    final recipients = <Map<String, dynamic>>[];
    for (final profile in profiles) {
      final recipient = Map<String, dynamic>.from(profile);
      final allowed = await client!.rpc(
        'can_message',
        params: {'p_recipient': recipient['id']},
      );
      if (allowed == true) recipients.add(recipient);
    }
    return recipients;
  }

  Future<void> sendMessage({
    required String recipientId,
    required String body,
  }) async {
    if (demoMode) {
      throw Exception('Sending messages is unavailable in demo mode.');
    }
    final message = body.trim();
    if (message.isEmpty || message.length > 2000) {
      throw Exception('Messages must contain 1 to 2000 characters.');
    }
    await client!.from('messages').insert({
      'recipient_id': recipientId,
      'body': message,
    });
  }

  Future<List<Map<String, dynamic>>> loadConversations() async {
    if (demoMode) return [];
    final rows = await client!
        .from('chat_conversations')
        .select('id,title,updated_at')
        .order('updated_at', ascending: false);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> deleteConversation(String conversationId) async {
    if (demoMode) {
      throw Exception('Deleting chat history is unavailable in demo mode.');
    }
    await client!.from('chat_conversations').delete().eq('id', conversationId);
  }

  Future<List<Map<String, dynamic>>> loadChatMessages(
    String conversationId,
  ) async {
    if (demoMode) return [];
    final rows = await client!
        .from('chat_messages')
        .select('id,role,content,metadata,created_at')
        .eq('conversation_id', conversationId)
        .order(
          'created_at',
          ascending: true,
        ); // oldest first, like a normal chat
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<List<Map<String, dynamic>>> loadPendingActions(
    String conversationId,
  ) async {
    if (demoMode) return [];
    final rows = await client!
        .from('ai_actions')
        .select('id,tool,summary,expires_at,conversation_id,status')
        .eq('conversation_id', conversationId)
        .eq('status', 'pending')
        .order('created_at', ascending: false);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<Map<String, dynamic>> askAgent(
    String message, {
    String? conversationId,
  }) {
    if (demoMode) {
      throw Exception('AI chat is disabled in demo mode.');
    }
    final body = <String, dynamic>{'message': message};
    if (conversationId != null) body['conversation_id'] = conversationId;
    return _post('/agent', body);
  }

  Future<Map<String, dynamic>> decideAction(String actionId, String decision) {
    if (demoMode) {
      throw Exception('AI actions are disabled in demo mode.');
    }
    return _post('/agent', {'action_id': actionId, 'decision': decision});
  }

  /// Uploads a PDF / Word / text file into an AI chat (POST /documents).
  /// The AI can then answer questions about it in that conversation.
  Future<Map<String, dynamic>> uploadChatDocument({
    String? conversationId,
    required String fileName,
    required Uint8List fileBytes,
  }) async {
    if (demoMode) {
      throw Exception('AI chat is disabled in demo mode.');
    }
    final request =
        http.MultipartRequest(
            'POST',
            Uri.parse(
              '${apiBaseUrl.replaceFirst(RegExp(r'/+$'), '')}/documents',
            ),
          )
          ..headers['Authorization'] = 'Bearer $accessToken'
          ..files.add(
            http.MultipartFile.fromBytes('file', fileBytes, filename: fileName),
          );
    if (conversationId != null) {
      request.fields['conversation_id'] = conversationId;
    }
    final response = await http.Response.fromStream(
      await request.send().timeout(const Duration(seconds: 90)),
    );
    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      decoded = null;
    }
    final data = decoded is Map<String, dynamic>
        ? decoded
        : <String, dynamic>{
            'error': 'The server returned an unexpected response.',
          };
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        data['error'] ?? 'Upload failed (${response.statusCode}).',
      );
    }
    return data;
  }

  Future<Map<String, dynamic>> manageUser(Map<String, dynamic> body) {
    if (demoMode) {
      throw Exception('Account management is disabled in demo mode.');
    }
    return _post('/admin/users', body);
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final response = await http
        .post(
          Uri.parse('${apiBaseUrl.replaceFirst(RegExp(r'/+$'), '')}$path'),
          headers: {
            'Authorization': 'Bearer $accessToken',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 90));
    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      decoded = null;
    }
    final data = decoded is Map<String, dynamic>
        ? decoded
        : <String, dynamic>{
            'error': 'The server returned an unexpected response.',
          };
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        data['error'] ?? 'Request failed (${response.statusCode}).',
      );
    }
    return data;
  }
}
