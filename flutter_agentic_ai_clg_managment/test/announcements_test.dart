import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_agentic_ai_clg_managment/screens/feature_screen.dart';
import 'package:flutter_agentic_ai_clg_managment/services/unisphere_service.dart';

class _Announcements extends UniSphereService {
  _Announcements() : super(null, '');
  final posts = <Map<String, dynamic>>[];

  @override
  String get userId => 'author';

  @override
  Future<List<Map<String, dynamic>>> loadAnnouncements() async => [...posts];

  @override
  Future<List<Map<String, dynamic>>> loadMyCourses(String role) async => [
    {'id': 'course', 'code': 'CS301', 'name': 'Design'},
  ];

  @override
  Future<void> createAnnouncement({
    required String title,
    required String body,
    String? courseId,
  }) async {
    posts.add({
      'title': title,
      'body': body,
      'course_id': courseId,
      'author_id': userId,
    });
  }

  Widget page(String role) => MaterialApp(
    home: Scaffold(
      body: FeatureScreen(
        page: 'Announcements',
        service: this,
        profile: {'role': role},
      ),
    ),
  );
}

void main() {
  for (final role in ['teacher', 'admin']) {
    testWidgets('$role can publish from an empty announcements list', (
      tester,
    ) async {
      final service = _Announcements();
      await tester.pumpWidget(service.page(role));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add announcement'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Class update');
      await tester.enterText(find.byType(TextField).last, 'Meet at 2 PM');
      if (role == 'teacher') {
        await tester.tap(find.text('Everyone'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('CS301 — Design').last);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Publish announcement'));
      await tester.pumpAndSettle();
      expect(
        service.posts.single['course_id'],
        role == 'teacher' ? 'course' : null,
      );
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Class update'), findsOneWidget);
      expect(find.text('Meet at 2 PM'), findsOneWidget);
      expect(find.byTooltip('Edit announcement'), findsOneWidget);
    });
  }
  testWidgets('Students can read announcements without posting controls', (
    tester,
  ) async {
    final service = _Announcements();
    service.posts.add({
      'title': 'Notice',
      'body': 'Welcome',
      'author_id': 'staff',
    });
    await tester.pumpWidget(service.page('student'));
    await tester.pumpAndSettle();
    expect(find.text('Notice'), findsOneWidget);
    expect(find.text('Add announcement'), findsNothing);
    expect(find.byTooltip('Delete announcement'), findsNothing);
  });
}
