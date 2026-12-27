import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/features/reader/widgets/tablet_reader_chrome.dart';
import 'package:rbwa/platform/platform_host.dart';

import 'helpers/widget_harness.dart';

class _TouchHost extends PlatformHost {
  const _TouchHost();

  @override
  bool get touch => true;
}

class _MouseHost extends PlatformHost {
  const _MouseHost();

  @override
  bool get touch => false;
}

void main() {
  tearDown(() => PlatformHost.install(const _MouseHost()));

  testWidgets('tablet chrome stacks a title bar over the single reader toolbar',
      (tester) async {
    PlatformHost.install(const _TouchHost());
    tester.view.physicalSize = const Size(800, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var backs = 0;
    var hides = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          seededViewer(
            ViewerState(
              book: testBook(title: '样书'),
              pageCount: 3,
              zoom: 1.2,
              loading: false,
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SizedBox(
              width: 800,
              child: TabletReaderChrome(
                onBack: () => backs++,
                onHide: () => hides++,
                showHide: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('样书'), findsOneWidget);
    expect(find.byKey(const Key('reader-toolbar')), findsOneWidget);
    expect(find.byTooltip('返回书库'), findsOneWidget);
    expect(find.byTooltip('收起界面'), findsOneWidget);
    expect(find.byKey(const Key('tablet-reader-chrome')), findsOneWidget);
    expect(
      tester.getTopLeft(find.byTooltip('返回书库')).dy,
      greaterThanOrEqualTo(16),
      reason: 'immersive title-bar actions stay below the top gesture region',
    );

    await tester.tap(find.byTooltip('收起界面'));
    expect(hides, 1);
    await tester.tap(find.byTooltip('返回书库'));
    expect(backs, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the hide action is absent when not available', (tester) async {
    PlatformHost.install(const _TouchHost());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          seededViewer(
            ViewerState(
              book: testBook(title: '样书'),
              pageCount: 3,
              zoom: 1.2,
              loading: false,
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: TabletReaderChrome(onBack: () {}, showHide: false),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byTooltip('收起界面'), findsNothing);
    expect(find.byTooltip('返回书库'), findsOneWidget);
  });
}
