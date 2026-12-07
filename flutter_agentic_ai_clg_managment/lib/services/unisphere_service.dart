import 'dart:convert';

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
    'departments': {'name': 'Computer Science', 'code': 'CSE'},
  };

  UniSphereService(this.client, this.apiBaseUrl) : demoMode = false;

  UniSphereService.demo()
    : client = null,
      apiBaseUrl = '',
      demoMode = true;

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
          'id,full_name,email,role,roll_number,employee_id,semester,is_active,departments(name,code)',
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
          'id,title,body,created_at,courses(code),profiles!announcements_author_id_fkey(full_name)',
        )
        .order('created_at', ascending: false);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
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
      final rows = await client!
          .from('timetable_entries')
          .select('course_id')
          .eq('faculty_id', userId);
      ids = rows.map((row) => row['course_id']).toList();
    }
    ids = ids.toSet().toList();
    if (ids.isEmpty) return [];
    final courses = await client!
        .from('courses')
        .select('id,code,name,credits,semester')
        .inFilter('id', ids)
        .order('code', ascending: true);
    return courses.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<List<Map<String, dynamic>>> loadMyStudents() async {
    if (demoMode) return [];
    final rows = await client!
        .from('student_enrollments')
        .select(
          'student_id,courses(code,name),profiles!student_enrollments_student_id_fkey(full_name,roll_number,email)',
        )
        .eq('status', 'active');
    final students = <String, Map<String, dynamic>>{};
    for (final row in rows) {
      final student = row['profiles'];
      if (student is Map) {
        final id = row['student_id']?.toString() ?? '';
        students[id] = {
          ...Map<String, dynamic>.from(student),
          'course': row['courses'],
        };
      }
    }
    return students.values.toList();
  }

  Future<void> createAnnouncement({
    required String title,
    required String body,
    String? courseId,
  }) async {
    if (demoMode) throw Exception('Announcements are read-only in demo mode.');
    final announcement = <String, dynamic>{
      'title': title,
      'body': body,
    };
    if (courseId != null) {
      announcement['course_id'] = courseId;
    }
    await client!.from('announcements').insert(announcement);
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
      params: {
        'p_leave_id': requestId,
        'p_decision': decision,
        'p_note': note,
      },
    );
    if (result is Map && result['success'] != true) {
      throw Exception('This request could not be reviewed. It may have changed already.');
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
          'profiles': {'full_name': 'Aarav Sharma', 'roll_number': 'CSE-2026-014'},
        },
        {
          'from_date': '2026-11-02',
          'to_date': '2026-11-02',
          'reason': 'Medical appointment',
          'status': 'approved',
          'review_note': 'Approved by your faculty advisor.',
          'courses': {'code': 'MA203'},
          'profiles': {'full_name': 'Aarav Sharma', 'roll_number': 'CSE-2026-014'},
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

  Future<List<Map<String, dynamic>>> loadConversations() async {
    if (demoMode) return [];
    final rows = await client!
        .from('chat_conversations')
        .select('id,title,updated_at')
        .order('updated_at', ascending: false);
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<List<Map<String, dynamic>>> loadChatMessages(
    String conversationId,
  ) async {
    if (demoMode) return [];
    final rows = await client!
        .from('chat_messages')
        .select('id,role,content,metadata,created_at')
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: true); // oldest first, like a normal chat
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
