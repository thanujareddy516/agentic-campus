import 'package:material_ui/material_ui.dart';

import '../services/unisphere_service.dart';
import 'assignments_screen.dart';
import 'course_materials_screen.dart';

class CourseworkScreen extends StatelessWidget {
  const CourseworkScreen({
    required this.profile,
    required this.service,
    super.key,
  });

  final Map<String, dynamic> profile;
  final UniSphereService service;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Column(
      children: [
        Material(
          color: Theme.of(context).colorScheme.surface,
          child: TabBar(
            isScrollable: true,
            tabs: [
              Tab(icon: Icon(Icons.assignment_outlined), text: 'Assignments'),
              Tab(icon: Icon(Icons.folder_open_outlined), text: 'Materials'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            children: [
              AssignmentsScreen(profile: profile, service: service),
              CourseMaterialsScreen(profile: profile, service: service),
            ],
          ),
        ),
      ],
    ),
  );
}
