import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_agentic_ai_clg_managment/screens/admin_account_tools.dart';
import 'package:flutter_agentic_ai_clg_managment/screens/manage_accounts_screen.dart';
import 'package:flutter_agentic_ai_clg_managment/services/unisphere_service.dart';

class _AccountService extends UniSphereService {
  _AccountService() : super.demo();

  Map<String, dynamic>? submitted;
  final calls = <Map<String, dynamic>>[];

  @override
  Future<List<Map<String, dynamic>>> loadAccountCourseCatalog() async => [
    {'code': 'CS101', 'name': 'Programming'},
  ];

  @override
  Future<List<Map<String, dynamic>>> loadCourseDepartments() async => [
    {'code': 'CSE', 'name': 'Computer Science'},
  ];

  @override
  Future<Map<String, dynamic>> manageUser(Map<String, dynamic> body) async {
    submitted = body;
    calls.add(body);
    if (body['action'] == 'list_users') {
      return {
        'success': true,
        'users': [
          {
            'full_name': 'Asha Rao',
            'email': 'asha@atriauniversity.edu.in',
            'role': 'student',
            'is_active': true,
          },
        ],
        'has_more': false,
      };
    }
    if (body['action'] == 'get_user') {
      return {
        'success': true,
        'user': {
          'full_name': 'Asha Rao',
          'email': body['email'],
          'role': 'student',
          'roll_number': 'CSE23001',
          'semester': 3,
          'department_code': 'CSE',
          'course_codes': ['CS101'],
          'is_active': true,
          'approval_status': 'approved',
        },
      };
    }
    return {'success': true, 'email': body['new_email'] ?? body['email']};
  }
}

void main() {
  testWidgets('admin can open requests, creation, and existing accounts', (tester) async {
    final service = _AccountService();
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: ManageAccountsScreen(service: service))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Manage account requests'), findsOneWidget);

    await tester.tap(find.text('Create account').first);
    await tester.pumpAndSettle();
    expect(find.text('Create a student or teacher login. New accounts are active immediately.'), findsOneWidget);

    await tester.tap(find.text('Existing accounts').first);
    await tester.pumpAndSettle();
    expect(find.text('Asha Rao'), findsOneWidget);
  });

  testWidgets('admin creates a student with a selected course', (tester) async {
    tester.view.physicalSize = const Size(1000, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final service = _AccountService();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AdminCreateAccountPanel(service: service)),
      ),
    );
    await tester.pumpAndSettle();

    Finder field(String label) => find.widgetWithText(TextFormField, label);

    await tester.enterText(field('Full name'), 'Asha Rao');
    await tester.enterText(
      field('College email'),
      'asha@atriauniversity.edu.in',
    );
    await tester.enterText(field('Roll number'), 'CSE23001');
    await tester.tap(find.text('CS101 · Programming'));
    await tester.enterText(field('Password'), 'secret123');
    await tester.enterText(field('Confirm password'), 'secret123');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();

    expect(service.submitted?['action'], 'create_user');
    expect(service.submitted?['role'], 'student');
    expect(service.submitted?['roll_number'], 'CSE23001');
    expect(service.submitted?['course_codes'], ['CS101']);
  });

  testWidgets('admin creates a teacher with an employee ID', (tester) async {
    tester.view.physicalSize = const Size(1000, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final service = _AccountService();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AdminCreateAccountPanel(service: service)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('student').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('teacher').last);
    await tester.pumpAndSettle();
    Finder field(String label) => find.widgetWithText(TextFormField, label);
    await tester.enterText(field('Full name'), 'Prof. Meera Rao');
    await tester.enterText(
      field('College email'),
      'meera@atriauniversity.edu.in',
    );
    await tester.enterText(field('Employee ID'), 'FAC100');
    await tester.enterText(field('Password'), 'secret123');
    await tester.enterText(field('Confirm password'), 'secret123');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();

    expect(service.submitted?['action'], 'create_user');
    expect(service.submitted?['role'], 'teacher');
    expect(service.submitted?['employee_id'], 'FAC100');
    expect(service.submitted?.containsKey('course_codes'), isFalse);
  });

  testWidgets('admin edits an existing account and changes its access', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final service = _AccountService();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AdminExistingAccountsPanel(service: service)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Asha Rao').first);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Full name'),
      'Asha K Rao',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save changes'));
    await tester.pumpAndSettle();
    final update = service.calls.lastWhere(
      (call) => call['action'] == 'update_user',
    );
    expect(update['full_name'], 'Asha K Rao');
    expect(update.containsKey('course_codes'), isFalse);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Deactivate'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Deactivate'));
    await tester.pumpAndSettle();
    final status = service.calls.lastWhere(
      (call) => call['action'] == 'set_active',
    );
    expect(status['email'], 'asha@atriauniversity.edu.in');
    expect(status['active'], isFalse);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Change password'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'New password'),
      'newsecret123',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Confirm password'),
      'newsecret123',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Change password'));
    await tester.pumpAndSettle();
    final password = service.calls.lastWhere(
      (call) => call['action'] == 'set_password',
    );
    expect(password['password'], 'newsecret123');
  });
}
