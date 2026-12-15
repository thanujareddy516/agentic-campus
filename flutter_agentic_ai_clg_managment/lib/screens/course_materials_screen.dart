import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/unisphere_service.dart';

class CourseMaterialsScreen extends StatefulWidget {
  const CourseMaterialsScreen({
    required this.profile,
    required this.service,
    super.key,
  });

  final Map<String, dynamic> profile;
  final UniSphereService service;

  @override
  State<CourseMaterialsScreen> createState() => _CourseMaterialsScreenState();
}

class _CourseMaterialsScreenState extends State<CourseMaterialsScreen> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  late Future<List<Map<String, dynamic>>> _materials;
  late Future<List<Map<String, dynamic>>> _courses;
  String? _courseId;
  String? _fileName;
  Uint8List? _fileBytes;
  bool _saving = false;

  String get _role => widget.profile['role']?.toString() ?? 'student';
  bool get _canUpload => _role == 'teacher' || _role == 'admin';

  @override
  void initState() {
    super.initState();
    _materials = widget.service.loadCourseMaterials();
    _courses = widget.service.loadMyCourses(_role);
  }

  Future<void> _reload() async {
    setState(() => _materials = widget.service.loadCourseMaterials());
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: [
        'pdf',
        'doc',
        'docx',
        'ppt',
        'pptx',
        'txt',
        'png',
        'jpg',
        'jpeg',
      ],
    );
    // file_picker 13 returns the chosen files directly (empty list = cancelled)
    // and reads the contents on request instead of via `withData`.
    if (result.isEmpty) return;
    final selected = result.single;
    final bytes = await selected.readAsBytes();
    if (bytes.length > 20 * 1024 * 1024) {
      _showMessage('Please choose a file smaller than 20 MB.');
      return;
    }
    setState(() {
      _fileName = selected.name;
      _fileBytes = bytes;
    });
  }

  Future<void> _upload() async {
    if (_courseId == null ||
        _title.text.trim().isEmpty ||
        _fileBytes == null) {
      _showMessage('Choose a course, add a title, and select a file.');
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.service.uploadCourseMaterial(
        courseId: _courseId!,
        title: _title.text.trim(),
        description: _description.text.trim(),
        fileName: _fileName!,
        fileBytes: _fileBytes!,
      );
      _title.clear();
      _description.clear();
      setState(() {
        _fileName = null;
        _fileBytes = null;
      });
      await _reload();
      _showMessage('Course material uploaded.');
    } catch (error) {
      _showMessage('Upload failed: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openFile(String path) async {
    try {
      final url = await widget.service.createFileLink(path);
      await launchUrl(Uri.parse(url), mode: LaunchMode.platformDefault);
    } catch (error) {
      _showMessage('Could not open this file: $error');
    }
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    final answer = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this course file?'),
        content: Text(row['title']?.toString() ?? ''),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (answer != true) return;
    try {
      await widget.service.deleteCourseMaterial(
        row['id'].toString(),
        row['file_path'].toString(),
      );
      await _reload();
    } catch (error) {
      _showMessage('Could not delete this file: $error');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(18),
    children: [
      if (_canUpload) _uploadForm(),
      const SizedBox(height: 12),
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _materials,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Column(
              children: [
                Text('Could not load course files: ${snapshot.error}'),
                TextButton(onPressed: _reload, child: const Text('Retry')),
              ],
            );
          }
          final rows = snapshot.data ?? [];
          if (rows.isEmpty) {
            return const Center(
              child: Text('No course notes or documents have been uploaded.'),
            );
          }
          return Column(children: [for (final row in rows) _materialCard(row)]);
        },
      ),
    ],
  );

  Widget _uploadForm() => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Upload course materials',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _courses,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text('Could not load courses: ${snapshot.error}');
              }
              if (!snapshot.hasData) return const LinearProgressIndicator();
              final courses = snapshot.data!;
              if (courses.isEmpty) {
                return const Text('No courses are assigned to this account.');
              }
              _courseId ??= courses.first['id'].toString();
              return DropdownButtonFormField<String>(
                initialValue: _courseId,
                decoration: const InputDecoration(labelText: 'Course'),
                items: [
                  for (final course in courses)
                    DropdownMenuItem(
                      value: course['id'].toString(),
                      child: Text('${course['code']}  ${course['name']}'),
                    ),
                ],
                onChanged: (value) => setState(() => _courseId = value),
              );
            },
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _title,
            decoration: const InputDecoration(labelText: 'File title'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _description,
            decoration: const InputDecoration(
              labelText: 'Short description (optional)',
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: _pickFile,
                icon: const Icon(Icons.attach_file),
                label: Text(_fileName ?? 'Choose file'),
              ),
              const Text('PDF, Word, PowerPoint, text, or image. Max 20 MB.'),
            ],
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _saving ? null : _upload,
            icon: const Icon(Icons.cloud_upload_outlined),
            label: Text(_saving ? 'Uploading...' : 'Upload file'),
          ),
        ],
      ),
    ),
  );

  Widget _materialCard(Map<String, dynamic> row) {
    final course = row['courses'];
    final courseName = course is Map
        ? '${course['code'] ?? ''}  ${course['name'] ?? ''}'
        : 'Course';
    return Card(
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.description_outlined)),
        title: Text(row['title']?.toString() ?? ''),
        subtitle: Text(
          '$courseName\n${row['description'] ?? ''}\n${row['original_file_name'] ?? ''}',
        ),
        isThreeLine: true,
        trailing: Wrap(
          spacing: 2,
          children: [
            IconButton(
              tooltip: 'Open or download',
              onPressed: () => _openFile(row['file_path'].toString()),
              icon: const Icon(Icons.download_outlined),
            ),
            if (_role == 'admin' ||
                row['uploaded_by']?.toString() ==
                    widget.profile['id']?.toString())
              IconButton(
                tooltip: 'Delete file',
                onPressed: () => _delete(row),
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }
}
