import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/theme/reading_theme.dart';
import 'package:rbwa/core/widgets/app_panel.dart';
import 'package:rbwa/features/reader/widgets/reader_dock_panel.dart';

ThemeData _theme() => AppTheme.forSkin(
  AppSkin.editorial,
  Brightness.light,
  palette: readingPaletteFor(ReadingTheme.paper),
);

void main() {
  testWidgets('ReaderDockPanel wraps AppPanel chrome inside an 8px gutter', (
    tester,
  ) async {
    final spec = SkinSpec.of(AppSkin.editorial, Brightness.light);
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: const Scaffold(
          body: Center(
            child: ReaderDockPanel(child: SizedBox(width: 180, height: 200)),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(AppPanel), findsOneWidget);
    // The gutter is outside the panel: 8 on every side, so the whole dock is
    // 16 wider and 16 taller than the panel content.
    expect(tester.getSize(find.byType(ReaderDockPanel)), const Size(196, 216));
    expect(tester.getSize(find.byType(AppPanel)), const Size(180, 200));
    final panel = tester.getRect(find.byType(AppPanel));
    final dock = tester.getRect(find.byType(ReaderDockPanel));
    expect(panel.left - dock.left, readerDockGutter);
    expect(panel.top - dock.top, readerDockGutter);

    final decorated = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(ReaderDockPanel),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final decoration = decorated.decoration as BoxDecoration;
    expect(decoration.borderRadius, BorderRadius.circular(spec.panelRadius));
    expect(decoration.borderRadius, BorderRadius.circular(16));
    expect(decoration.boxShadow, spec.panelShadow);
    expect(decoration.border, isNull);
    expect(
      decoration.color,
      Theme.of(
        tester.element(find.byType(AppPanel)),
      ).colorScheme.surfaceContainerLow,
    );
    // The hairline is a foreground decoration, so the opaque sidebar/AI
    // surfaces inside the dock cannot cover it.
    final foreground = tester.widget<DecoratedBox>(
      find.descendant(
        of: find.byType(ReaderDockPanel),
        matching: find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox && w.position == DecorationPosition.foreground,
        ),
      ),
    );
    final foregroundDecoration = foreground.decoration as BoxDecoration;
    expect((foregroundDecoration.border! as Border).top.color, spec.hairline);
    expect((foregroundDecoration.border! as Border).top.width, 1);
    expect(foregroundDecoration.borderRadius, BorderRadius.circular(16));
    final clip = tester.widget<ClipRRect>(
      find
          .descendant(
            of: find.byType(ReaderDockPanel),
            matching: find.byType(ClipRRect),
          )
          .first,
    );
    expect(clip.borderRadius, BorderRadius.circular(16));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the hairline paints above an opaque dock panel child', (
    tester,
  ) async {
    const probeKey = Key('dock-hairline-probe');
    const opaque = Color(0xFFFF0000);
    final theme = _theme();
    final hairline = theme.extension<SkinSpec>()!.hairline;

    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Center(
            child: RepaintBoundary(
              key: probeKey,
              child: ReaderDockPanel(
                // Stands in for the opaque surfaceContainerLow sidebar / AI
                // panel child that used to cover the AppPanel background
                // border.
                child: const SizedBox(
                  width: 200,
                  height: 120,
                  child: ColoredBox(color: opaque),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(probeKey),
    );
    // Capture the rendered pixels at 1:1 (logical pixels) so the 1px hairline
    // is a single row we can sample directly.
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1.0);
      try {
        return await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      } finally {
        image.dispose();
      }
    });
    expect(bytes, isNotNull);
    final data = bytes!;
    final width = boundary.size.width.round();
    int channel(int x, int y, int c) => data.getUint8((y * width + x) * 4 + c);

    // Dock padding is 8; the panel is 200x120 with its rounded corners far
    // from the sampled top-edge midpoint, so the border row is fully solid.
    const edgeX = 8 + 100;
    const edgeY = 8;
    final edge = [
      channel(edgeX, edgeY, 0),
      channel(edgeX, edgeY, 1),
      channel(edgeX, edgeY, 2),
    ];
    final inside = [
      channel(edgeX, 40, 0),
      channel(edgeX, 40, 1),
      channel(edgeX, 40, 2),
    ];
    // The child is opaque red inside the panel.
    expect(inside, [255, 0, 0]);

    // The hairline is a 1px foreground stroke: the edge pixel must be the
    // hairline color source-over the opaque red, not the bare red child.
    double mix(double src, double dst, double alpha) =>
        src * alpha + dst * (1 - alpha);
    final alpha = hairline.a;
    final expected = [
      (mix(hairline.r, opaque.r, alpha) * 255).round(),
      (mix(hairline.g, opaque.g, alpha) * 255).round(),
      (mix(hairline.b, opaque.b, alpha) * 255).round(),
    ];
    expect(
      expected[0],
      lessThan(250),
      reason: 'probe must distinguish the edge',
    );
    for (var i = 0; i < 3; i++) {
      expect(edge[i], closeTo(expected[i], 3), reason: 'edge channel $i');
    }
    expect(tester.takeException(), isNull);
  });

  test('the gutter constant is the 8px spec value', () {
    expect(readerDockGutter, 8);
  });
}
