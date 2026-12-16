import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

const _repo = 'thanujareddy516/agentic-campus';
final _feed = Uri.https(
  'raw.githubusercontent.com',
  '/$_repo/main/apple-updates.json',
);

bool get supportsAppleUpdates =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS);

class AppleVersion implements Comparable<AppleVersion> {
  final String version;
  final int build;

  AppleVersion(this.version, this.build) {
    if (!RegExp(r'^\d+\.\d+\.\d+$').hasMatch(version) || build < 0) {
      throw const FormatException('Invalid version');
    }
  }

  static Future<AppleVersion> installed() async {
    final info = await PackageInfo.fromPlatform();
    return AppleVersion(info.version, int.parse(info.buildNumber));
  }

  @override
  int compareTo(AppleVersion other) {
    final left = version.split('.').map(int.parse).toList();
    final right = other.version.split('.').map(int.parse).toList();
    for (var i = 0; i < 3; i++) {
      final diff = left[i].compareTo(right[i]);
      if (diff != 0) return diff;
    }
    return build.compareTo(other.build);
  }

  @override
  String toString() => '$version (build $build)';
}

class AppleRelease {
  final AppleVersion version;
  final Uri url;
  final String notes;
  AppleRelease(this.version, this.url, this.notes);

  static AppleRelease? parse(String body, TargetPlatform platform) {
    final feed = jsonDecode(body) as Map<String, dynamic>;
    final key = switch (platform) {
      TargetPlatform.iOS => 'ios',
      TargetPlatform.macOS => 'macos',
      _ => throw UnsupportedError('Expected an Apple platform'),
    };
    if (!feed.containsKey(key)) throw const FormatException('Missing platform');
    final entry = feed[key] as Map<String, dynamic>?;
    if (entry == null) return null;
    final url = Uri.parse(entry['url'] as String);
    final store =
        url.host == 'apps.apple.com' &&
        RegExp(r'/id[0-9]+/?$').hasMatch(url.path);
    final beta =
        url.host == 'testflight.apple.com' && url.path.startsWith('/join/');
    final mac =
        platform == TargetPlatform.macOS &&
        url.host == 'github.com' &&
        url.path.startsWith('/$_repo/releases/download/') &&
        (url.path.endsWith('.dmg') || url.path.endsWith('.zip'));
    if (url.scheme != 'https' ||
        url.userInfo.isNotEmpty ||
        url.hasPort ||
        !(store || beta || mac)) {
      throw const FormatException('Invalid release destination');
    }
    return AppleRelease(
      AppleVersion(entry['version'] as String, entry['build'] as int),
      url,
      (entry['notes'] as String? ?? '').trim(),
    );
  }

  static Future<AppleRelease?> latest() async {
    final response = await http.get(_feed).timeout(const Duration(seconds: 10));
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw const FormatException('Release feed unavailable');
    }
    return parse(utf8.decode(response.bodyBytes), defaultTargetPlatform);
  }
}
