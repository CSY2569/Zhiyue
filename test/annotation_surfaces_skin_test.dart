import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/theme/reading_theme.dart';
import 'package:rbwa/features/annotation/models/selection.dart';
import 'package:rbwa/features/annotation/providers/annotation_provider.dart';
import 'package:rbwa/features/annotation/providers/char_box_cache.dart';
import 'package:rbwa/features/annotation/providers/image_mark_provider.dart';
import 'package:rbwa/features/annotation/providers/selection_provider.dart';
import 'package:rbwa/features/annotation/widgets/floating_toolbar.dart';
import 'package:rbwa/features/annotation/widgets/highlight_layer.dart'
    show parseHexColor;
import 'package:rbwa/features/annotation/widgets/mark_toolbar.dart';
import 'package:rbwa/features/annotation/widgets/note_composer.dart';
import 'package:rbwa/features/annotation/widgets/note_popup.dart';
import 'package:rbwa/features/annotation/widgets/selection_layer.dart';
import 'package:rbwa/src/rust/models/annotation.dart';
import 'package:rbwa/src/rust/pdf/types.dart' show CharBox;

ThemeData _theme(AppSkin skin) => AppTheme.forSkin(
  skin,
  Brightness.light,
  palette: readingPaletteFor(ReadingTheme.paper),
);

Selection _selection() => const Selection(
  page: 0,
  anchorIndex: 0,
  currentIndex: 2,
  text: 'hello world',
  lineRects: [NormRect(x: 0.1, y: 0.1, w: 0.5, h: 0.03)],
);

Selection _composerSelection() => const Selection(
  page: 0,
  anchorIndex: 0,
  currentIndex: 2,
  text: 'selected line',
  lineRects: [NormRect(x: 0.1, y: 0.1, w: 0.5, h: 0.03)],
);

/// The overlay fill/border contract from `app_overlay.dart`. Read from the
/// theme so the test fails if a hardcoded colour creeps back in.
Color _overlayColor(ThemeData theme) =>
    theme.extension<SkinSpec>()?.glass?.shellFill ??
    theme.colorScheme.surfaceContainerLow;

Color _overlayBorder(ThemeData theme) =>
    theme.extension<SkinSpec>()?.glass?.shellBorder ??
    theme.colorScheme.outlineVariant.withValues(alpha: 0.6);

BoxDecoration _decoration(WidgetTester tester, Key key) {
  final container = tester.widget<Container>(find.byKey(key));
  return container.decoration! as BoxDecoration;
}

final _popupNote = TextAnnotation(
  id: 1,
  bookId: 1,
  page: 0,
  kind: TextAnnotationKind.highlight,
  source: 'original',
  text: '第一段',
  content: '第一条笔记',
  rects: const [NormRect(x: 0.1, y: 0.1, w: 0.2, h: 0.02)],
  color: null,
  createdAt: '2026-08-06 10:00:00',
  updatedAt: '2026-08-06 10:00:00',
);

class _FakeAnnotations extends AnnotationNotifier {
  @override
  Future<List<TextAnnotation>> build() async => [_popupNote];
}

class _EmptyCharBoxCache extends CharBoxCache {
  @override
  Map<int, List<CharBox>> build() => const {};

  @override
  Future<List<CharBox>> getOrFetch(int bookId, int page) async => const [];
}

/// Reads the colour the selection preview painter was built with. The painter
/// is private, so the public `selection`/`color` fields are read dynamically
/// (same approach as `test/translated_selection_test.dart`).
Color? _selectionPreviewColor(WidgetTester tester) {
  for (final paint in tester.widgetList<CustomPaint>(
    find.byType(CustomPaint),
  )) {
    final painter = paint.painter;
    if (painter == null) continue;
    try {
      // ignore: avoid_dynamic_calls
      final Object? selection = (painter as dynamic).selection;
      if (selection is! Selection) continue;
      // ignore: avoid_dynamic_calls
      final Object? color = (painter as dynamic).color;
      if (color is Color) return color;
    } catch (_) {
      // Painter without the selection fields: not the preview painter.
    }
  }
  return null;
}

const _markPalette = [
  '#e53935', // red
  '#fb8c00', // orange
  '#fdd835', // yellow
  '#43a047', // green
  '#1e88e5', // blue
  '#8e24aa', // purple
  '#5d4037', // brown
  '#212121', // black
];

void main() {
  group('selection toolbar follows the skin', () {
    for (final skin in AppSkin.values) {
      testWidgets(
        '${skin.name}: panel radius, panel shadow and overlay colours',
        (tester) async {
          final theme = _theme(skin);
          final spec = SkinSpec.of(skin, Brightness.light);
          final container = ProviderContainer();
          addTearDown(container.dispose);

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                theme: theme,
                home: const Scaffold(body: FloatingToolbar()),
              ),
            ),
          );
          container
              .read(selectionProvider.notifier)
              .commitSelection(
                _selection(),
                const Rect.fromLTWH(100, 100, 200, 20),
              );
          await tester.pump();

          final decoration = _decoration(
            tester,
            const Key('selection-toolbar-surface'),
          );
          expect(
            decoration.borderRadius,
            BorderRadius.circular(spec.panelRadius),
          );
          // Graphite ships no panel shadow; editorial/warm use their own.
          expect(decoration.boxShadow, spec.panelShadow);
          expect(decoration.color, _overlayColor(theme));
          final border = decoration.border! as Border;
          expect(border.top.color, _overlayBorder(theme));
          final inks = tester.widgetList<InkWell>(
            find.descendant(
              of: find.byKey(const Key('selection-toolbar-surface')),
              matching: find.byType(InkWell),
            ),
          );
          expect(inks, isNotEmpty);
          for (final ink in inks) {
            expect(
              ink.borderRadius,
              BorderRadius.circular(spec.radiusSmall),
            );
          }
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      'without a SkinSpec it uses literal panel fallbacks',
      (tester) async {
        final theme = ThemeData();
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: theme,
              home: const Scaffold(body: FloatingToolbar()),
            ),
          ),
        );
        container.read(selectionProvider.notifier).commitSelection(
              _selection(),
              const Rect.fromLTWH(100, 100, 200, 20),
            );
        await tester.pump();

        final decoration = _decoration(
          tester,
          const Key('selection-toolbar-surface'),
        );
        expect(decoration.borderRadius, BorderRadius.circular(18));
        // No SkinSpec means no panel shadow: the fallback is the neutral
        // empty list, not the old Golden shadow.
        expect(decoration.boxShadow, isEmpty);
        final inks = tester.widgetList<InkWell>(
          find.descendant(
            of: find.byKey(const Key('selection-toolbar-surface')),
            matching: find.byType(InkWell),
          ),
        );
        expect(inks, isNotEmpty);
        for (final ink in inks) {
          expect(ink.borderRadius, BorderRadius.circular(8));
        }
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('note popup follows the skin', () {
    for (final skin in AppSkin.values) {
      testWidgets('${skin.name}: medium radius and overlay surface', (
        tester,
      ) async {
        final theme = _theme(skin);
        final spec = SkinSpec.of(skin, Brightness.light);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [annotationProvider.overrideWith(_FakeAnnotations.new)],
            child: MaterialApp(
              theme: theme,
              home: const Scaffold(body: Stack(children: [NotePopup()])),
            ),
          ),
        );
        final container = ProviderScope.containerOf(
          tester.element(find.byType(NotePopup)),
        );
        container.read(selectionProvider.notifier).openNote(_popupNote.id);
        await tester.pumpAndSettle();

        final decoration = _decoration(tester, const Key('note-popup-surface'));
        expect(
          decoration.borderRadius,
          BorderRadius.circular(spec.radiusMedium),
        );
        expect(decoration.boxShadow, spec.panelShadow);
        expect(decoration.color, _overlayColor(theme));
        final border = decoration.border! as Border;
        expect(border.top.color, _overlayBorder(theme));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('note composer follows the skin', () {
    for (final skin in AppSkin.values) {
      testWidgets('${skin.name}: docked composer uses the panel radius', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final theme = _theme(skin);
        final spec = SkinSpec.of(skin, Brightness.light);
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: theme,
              home: const Scaffold(body: Stack(children: [NoteComposer()])),
            ),
          ),
        );
        container
            .read(selectionProvider.notifier)
            .commitSelection(
              _composerSelection(),
              const Rect.fromLTWH(40, 200, 120, 18),
            );
        container
            .read(selectionProvider.notifier)
            .openComposer(const Offset(0, 800));
        await tester.pump();

        final decoration = _decoration(
          tester,
          const Key('note-composer-surface'),
        );
        expect(
          decoration.borderRadius,
          BorderRadius.circular(spec.panelRadius),
        );
        expect(decoration.boxShadow, spec.panelShadow);
        expect(decoration.color, _overlayColor(theme));
        final border = decoration.border! as Border;
        expect(border.top.color, _overlayBorder(theme));
        expect(tester.takeException(), isNull);
      });

      testWidgets('${skin.name}: floating composer uses the medium radius', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(1000, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final theme = _theme(skin);
        final spec = SkinSpec.of(skin, Brightness.light);
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: theme,
              home: const Scaffold(body: Stack(children: [NoteComposer()])),
            ),
          ),
        );
        container
            .read(selectionProvider.notifier)
            .commitSelection(
              _composerSelection(),
              const Rect.fromLTWH(40, 200, 120, 18),
            );
        container
            .read(selectionProvider.notifier)
            .openComposer(const Offset(100, 100));
        await tester.pump();

        final decoration = _decoration(
          tester,
          const Key('note-composer-surface'),
        );
        expect(
          decoration.borderRadius,
          BorderRadius.circular(spec.radiusMedium),
        );
        expect(decoration.boxShadow, spec.panelShadow);
        expect(decoration.color, _overlayColor(theme));
        final border = decoration.border! as Border;
        expect(border.top.color, _overlayBorder(theme));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('mark palette follows the skin', () {
    for (final skin in AppSkin.values) {
      testWidgets('${skin.name}: unselected swatches use the outline colour', (
        tester,
      ) async {
        final theme = _theme(skin);
        final spec = SkinSpec.of(skin, Brightness.light);
        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(markToolProvider.notifier).setTool(MarkTool.brush);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: theme,
              home: const Scaffold(body: MarkToolOptions(showExit: false)),
            ),
          ),
        );
        await tester.pump();

        final paletteColors = [
          for (final hex in _markPalette) parseHexColor(hex)!,
        ];
        final dotFinder = find.byWidgetPredicate((widget) {
          if (widget is! Container) return false;
          final decoration = widget.decoration;
          return decoration is BoxDecoration &&
              decoration.shape == BoxShape.circle &&
              paletteColors.contains(decoration.color);
        });
        expect(dotFinder, findsNWidgets(paletteColors.length));

        final selectedColor = parseHexColor('#e53935');
        for (final element in dotFinder.evaluate()) {
          final dot = element.widget as Container;
          final decoration = dot.decoration! as BoxDecoration;
          final border = decoration.border! as Border;
          final selected = decoration.color == selectedColor;
          expect(
            border.top.color,
            selected ? theme.colorScheme.primary : theme.colorScheme.outline,
            reason: 'swatch ${decoration.color} selected=$selected',
          );
          expect(border.top.width, selected ? 2 : 1);

          final ink = tester.widget<InkWell>(
            find
                .ancestor(
                  of: find.byWidget(dot),
                  matching: find.byType(InkWell),
                )
                .first,
          );
          expect(ink.borderRadius, BorderRadius.circular(spec.radiusMedium));
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('semantic colours stay fixed', () {
    for (final skin in AppSkin.values) {
      testWidgets(
        '${skin.name}: selection preview still uses colorScheme.primary',
        (tester) async {
          final theme = _theme(skin);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                charBoxCacheProvider.overrideWith(_EmptyCharBoxCache.new),
              ],
              child: MaterialApp(
                theme: theme,
                home: const Scaffold(
                  body: SizedBox(
                    width: 300,
                    height: 300,
                    child: SelectionLayer(bookId: 0, page: 0, annotations: []),
                  ),
                ),
              ),
            ),
          );
          final container = ProviderScope.containerOf(
            tester.element(find.byType(SelectionLayer)),
          );
          container
              .read(selectionProvider.notifier)
              .commitSelection(
                _selection(),
                const Rect.fromLTWH(10, 10, 50, 10),
              );
          await tester.pump();

          expect(_selectionPreviewColor(tester), theme.colorScheme.primary);
          expect(tester.takeException(), isNull);
        },
      );
    }

    test('amber search-hit / low-confidence markers use fixed colours', () {
      // The two painters are private, so guard the semantic literals at the
      // source level: no skin token may replace them.
      final hit = File(
        'lib/features/reader/widgets/hit_highlight_layer.dart',
      ).readAsStringSync();
      expect(hit, contains('0x59FFC107'));

      final low = File(
        'lib/features/annotation/widgets/low_confidence_layer.dart',
      ).readAsStringSync();
      expect(low, contains('0x33FFC107'));
      expect(low, contains('0x66FF9800'));
    });
  });
}
