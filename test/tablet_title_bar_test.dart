import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/features/shell/app_title_bar.dart';
import 'package:rbwa/features/shell/tablet_title_bar_row.dart';
import 'package:rbwa/platform/platform_host.dart';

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

  testWidgets('touch title bar shows a trailing tablet action and keeps 44dp',
      (tester) async {
    PlatformHost.install(const _TouchHost());
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppTitleBar(
            title: '智阅',
            trailing: IconButton(
              key: const Key('tablet-rail-toggle'),
              tooltip: '书库分类',
              icon: const Icon(LucideIcons.panelLeftOpen, size: 20),
              onPressed: () => taps++,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(AppTitleBar), findsOneWidget);
    expect(find.text('智阅'), findsOneWidget);
    expect(tester.getSize(find.byType(TabletTitleBarRow)).height, 44);
    expect(find.byTooltip('书库分类'), findsOneWidget);
    expect(find.byTooltip('返回书库'), findsNothing);

    await tester.tap(find.byKey(const Key('tablet-rail-toggle')));
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });
}
