import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_agentic_ai_clg_managment/screens/feature_screen.dart';
import 'package:flutter_agentic_ai_clg_managment/services/unisphere_service.dart';

class _Courses extends UniSphereService {
  _Courses() : super.demo();
  final rows = <Map<String, dynamic>>[];

  @override
  Future<List<Map<String, dynamic>>> loadMyCourses(String role) async => rows;
  @override
  Future<List<Map<String, dynamic>>> loadAdminCourseSections() async => rows;

  @override
  Future<void> createCourse({
    required String code,
    required String name,
    required int credits,
    int? semester,
    String? departmentId,
  }) async {
    rows.add({
      'id': code,
      'name': name,
      'code': code,
      'credits': credits,
      'created_by': userId,
    });
  }

  @override
  Future<void> deleteCourse(String id) async {
    rows.removeWhere((row) => row['id'] == id);
  }

  Widget screen(String role) => MaterialApp(
    home: Scaffold(
      body: FeatureScreen(
        page: 'My Courses',
        profile: {'role': role},
        service: this,
      ),
    ),
  );
}

void main() {
  for (final role in ['teacher', 'admin']) {
    testWidgets('$role can add the first course, cancel and confirm deletion', (
      tester,
    ) async {
      final service = _Courses();
      await tester.pumpWidget(service.screen(role));
      await tester.pumpAndSettle();
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Add course'));
      await tap(find.text('Create course'));
      expect(find.text('Enter a course code.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(0), 'cs 123');
      await tester.enterText(find.byType(TextFormField).at(1), 'Design');
      await tap(find.text('Create course'));
      expect(service.rows.single['code'], 'CS123');
      expect(service.rows.single['credits'], 3);
      if (role == 'admin') await tap(find.textContaining('Design'));
      await tap(find.byTooltip('Delete course'));
      await tap(find.text('Cancel'));
      expect(service.rows, hasLength(1));
      await tap(find.byTooltip('Delete course'));
      await tap(find.text('Delete course'));
      expect(service.rows, isEmpty);
      expect(find.textContaining('No courses yet'), findsOneWidget);
    });
  }
  for (final role in ['teacher', 'student']) {
    testWidgets('$role cannot delete another teacher’s course', (tester) async {
      final service = _Courses();
      service.rows.add({'id': 'C', 'code': 'CS', 'created_by': 'other'});
      await tester.pumpWidget(service.screen(role));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Delete course'), findsNothing);
      if (role == 'student') expect(find.text('Add course'), findsNothing);
    });
  }
}
