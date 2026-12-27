import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('WenKai title subset is shipped within the size budget', () {
    final font = File('assets/fonts/ZhiYueKai-Regular.ttf');
    expect(font.existsSync(), isTrue);
    expect(font.lengthSync(), lessThanOrEqualTo(5 * 1024 * 1024));
    expect(File('assets/fonts/ZhiYueKai-OFL.txt').existsSync(), isTrue);
    expect(
      File('third_party/fonts/lxgw-wenkai/LXGWWenKaiScreen-Regular.ttf')
          .existsSync(),
      isTrue,
    );
  });

  test('pubspec registers the ZhiYueKai family at weight 400', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('family: ZhiYueKai'));
    expect(pubspec, contains('asset: assets/fonts/ZhiYueKai-Regular.ttf'));
    expect(pubspec, contains('weight: 400'));
    expect(pubspec, contains('family: ZhiYueSerif'));
  });
}
