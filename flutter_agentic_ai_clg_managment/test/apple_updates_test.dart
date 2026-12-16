import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_agentic_ai_clg_managment/services/apple_updates.dart';

void main() {
  const ios = 'https://testflight.apple.com/join/abcdefgh';
  const mac =
      'https://github.com/thanujareddy516/agentic-campus/releases/download/build-77/Univerze.dmg';
  Map<String, dynamic> release(String url) => {
    'version': '1.10.0',
    'build': 77,
    'url': url,
    'notes': 'Bluetooth attendance',
  };

  test('compares numeric versions before build numbers', () {
    final current = AppleVersion('1.9.0', 70);
    expect(AppleVersion('1.10.0', 1).compareTo(current), isPositive);
    expect(AppleVersion('1.9.0', 71).compareTo(current), isPositive);
    expect(AppleVersion('1.9.0', 70).compareTo(current), 0);
    expect(AppleVersion('1.8.9', 99).compareTo(current), isNegative);
  });

  test('uses separate Mac and iPhone download links and notes', () {
    final body = jsonEncode({'ios': release(ios), 'macos': release(mac)});
    final phone = AppleRelease.parse(body, TargetPlatform.iOS)!;
    expect(phone.url.toString(), ios);
    expect(phone.notes, 'Bluetooth attendance');
    expect(AppleRelease.parse(body, TargetPlatform.macOS)!.url.toString(), mac);
  });

  test('a platform without a public build does not prompt', () {
    expect(AppleRelease.parse('{"ios":null}', TargetPlatform.iOS), isNull);
  });

  test('accepts Apple App Store links', () {
    final body = jsonEncode({
      'ios': release('https://apps.apple.com/in/app/univerze/id12345'),
    });
    expect(AppleRelease.parse(body, TargetPlatform.iOS)!.version.build, 77);
  });

  test('rejects wrong platform, insecure links and unrelated downloads', () {
    for (final link in [
      mac,
      'http://testflight.apple.com/join/example',
      'https://fake.example/id123',
    ]) {
      expect(
        () => AppleRelease.parse(
          jsonEncode({'ios': release(link)}),
          TargetPlatform.iOS,
        ),
        throwsFormatException,
      );
    }
  });
}
