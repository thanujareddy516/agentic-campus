import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Build number of this APK, set by GitHub Actions (build.yml).
/// It is 0 for local `flutter run` builds, which never ask to update.
const appBuild = int.fromEnvironment('APP_BUILD');

/// Always the newest APK published by build.yml.
const latestApkUrl =
    'https://github.com/thanujareddy516/agentic-campus/releases/latest/download/app-release.apk';

const _latestReleaseApi =
    'https://api.github.com/repos/thanujareddy516/agentic-campus/releases/latest';

/// Returns the newest build number if it is newer than this app, otherwise null.
/// Only the Android app checks; the website always serves the newest version.
Future<int?> newerBuildAvailable() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android || appBuild == 0) {
    return null;
  }
  try {
    final response = await http
        .get(
          Uri.parse(_latestReleaseApi),
          headers: {'Accept': 'application/vnd.github+json'},
        )
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) return null;
    final tag = (jsonDecode(response.body) as Map)['tag_name']?.toString() ?? '';
    final latest = int.tryParse(tag.replaceFirst('build-', ''));
    return latest != null && latest > appBuild ? latest : null;
  } catch (_) {
    return null; // No internet or GitHub busy: try again next time the app opens.
  }
}
