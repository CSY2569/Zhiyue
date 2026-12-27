import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('file intents are not routed as Flutter deep links', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();

    // ACTION_VIEW carries a content:// URI. With Flutter deep linking enabled
    // that URI becomes GoRouter's initial route and the app shows
    // "Route not found" instead of importing the file.
    expect(
      manifest,
      contains('android:name="flutter_deeplinking_enabled"'),
    );
    expect(manifest, contains('android:value="false"'));
  });
}
