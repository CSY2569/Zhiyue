import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('app.dart resolves the skin and theme mode into the global theme',
      () {
    final src = File('lib/app.dart').readAsStringSync();
    expect(src.contains('forSkin('), isTrue,
        reason:
            'app.dart must build the app-wide theme from AppTheme.forSkin so '
            'the whole UI follows the active skin and light/dark mode');
    expect(src.contains('forReadingTheme('), isFalse,
        reason: 'the legacy reading-theme entry point was removed');
  });

  test('reader page no longer applies a local reading-theme scope', () {
    final src =
        File('lib/features/reader/reader_page.dart').readAsStringSync();
    expect(src.contains('ReadingThemeScope('), isFalse,
        reason: 'the reader route follows the global theme; the local '
            'ReadingThemeScope wrap was removed');
  });
}
