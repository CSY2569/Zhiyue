import 'package:flutter/material.dart';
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
    expect((decoration.border! as Border).top.color, spec.hairline);
    expect(
      decoration.color,
      Theme.of(
        tester.element(find.byType(AppPanel)),
      ).colorScheme.surfaceContainerLow,
    );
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

  test('the gutter constant is the 8px spec value', () {
    expect(readerDockGutter, 8);
  });
}
