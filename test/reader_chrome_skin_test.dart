import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/theme/reading_theme.dart';
import 'package:rbwa/data/repositories/reader_repository.dart';
import 'package:rbwa/features/annotation/models/image_mark.dart';
import 'package:rbwa/features/annotation/providers/annotation_provider.dart';
import 'package:rbwa/features/annotation/providers/image_mark_provider.dart';
import 'package:rbwa/core/widgets/app_glass_surface.dart';
import 'package:rbwa/features/reader/widgets/overlay_panel.dart';
import 'package:rbwa/features/reader/widgets/pdf_page_scroll.dart';
import 'package:rbwa/features/reader/widgets/reader_toolbar.dart';
import 'package:rbwa/features/reader/widgets/sidebars/notes_rail.dart';
import 'package:rbwa/features/reader/widgets/sidebars/thumbnail_rail.dart';
import 'package:rbwa/src/rust/api.dart' as rust;
import 'package:rbwa/src/rust/models/annotation.dart';

import 'helpers/display_calibration.dart';
import 'helpers/fake_reader_repo.dart';
import 'helpers/widget_harness.dart';

ThemeData _theme(AppSkin skin) => AppTheme.forSkin(
  skin,
  Brightness.light,
  palette: readingPaletteFor(ReadingTheme.paper),
);

Widget _host(
  AppSkin skin,
  Widget child, {
  List<Override> overrides = const [],
}) => ProviderScope(
  overrides: overrides,
  child: MaterialApp(
    theme: _theme(skin),
    home: Scaffold(body: child),
  ),
);

/// Fake annotation source (no Rust / DB) so the notes rail can render in
/// isolation.
class _FakeAnnotationNotifier extends AnnotationNotifier {
  static List<TextAnnotation> data = const [];

  @override
  Future<List<TextAnnotation>> build() async => data;
}

/// Fake image-mark source for the merged notes rail.
class _FakeImageMarkNotifier extends ImageMarkNotifier {
  @override
  Future<List<ImageMark>> build() async => const [];
}

TextAnnotation _translatedAnnotation() => TextAnnotation(
  id: 1,
  bookId: 1,
  page: 0,
  kind: TextAnnotationKind.highlight,
  source: 'translated',
  text: 'translated line',
  content: null,
  rects: const [NormRect(x: 0.1, y: 0.1, w: 0.2, h: 0.02)],
  color: null,
  createdAt: '2026-08-06 10:00:00',
  updatedAt: '2026-08-06 10:00:00',
);

/// Repository whose page renders never finish: the page item then stays on
/// its loading placeholder, which is exactly the widget under test.
class _PendingRenderRepo extends FakeReaderRepository {
  @override
  Future<rust.PageRenderResult> renderPage(
    int bookId,
    int page,
    double zoom,
    double dpiScale,
  ) => Completer<rust.PageRenderResult>().future;
}

void _noop(int page) {}

void main() {
  group('reader toolbar follows the skin', () {
    for (final skin in AppSkin.values) {
      testWidgets('${skin.name}: surface colour and bottom rule', (
        tester,
      ) async {
        final theme = _theme(skin);
        final spec = SkinSpec.of(skin, Brightness.light);
        await tester.pumpWidget(
          _host(skin, const ReaderToolbar(), overrides: [defaultViewer()]),
        );
        await tester.pump();

        final bar = tester.widget<Container>(
          find.byKey(const Key('reader-toolbar')),
        );
        final decoration = bar.decoration as BoxDecoration;
        expect(
          decoration.color,
          spec.glass?.shellFill ?? theme.colorScheme.surfaceContainerLow,
        );
        final border = decoration.border as Border?;
        expect(border, isNotNull);
        expect(border!.bottom.width, 1);
        expect(border.bottom.color, spec.glass?.shellBorder ?? spec.hairline);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('overlay panel follows the skin', () {
    for (final skin in AppSkin.values) {
      testWidgets(
        '${skin.name}: surface colour, hairline divider, title style',
        (tester) async {
          final theme = _theme(skin);
          final spec = SkinSpec.of(skin, Brightness.light);
          await tester.pumpWidget(
            _host(
              skin,
              OverlayPanel(
                title: '目录',
                onClose: () {},
                child: const SizedBox(),
              ),
            ),
          );
          await tester.pump();

          final panelFinder = find.byKey(const Key('overlay-panel'));
          if (spec.glass != null) {
            final surface = tester.widget<AppGlassSurface>(panelFinder);
            expect(surface.layer, AppGlassLayer.shell);
          } else {
            final panel = tester.widget<Container>(panelFinder);
            final decoration = panel.decoration as BoxDecoration;
            expect(decoration.color, theme.colorScheme.surfaceContainerLow);
          }

          final divider = tester.widget<Divider>(find.byType(Divider));
          expect(divider.color, spec.hairline);

          // MaterialApp localizes the text theme, so compare against the
          // effective theme the widget actually builds with.
          final effectiveTheme = Theme.of(
            tester.element(find.byKey(const Key('overlay-panel'))),
          );
          final title = tester.widget<Text>(find.text('目录'));
          expect(title.style, effectiveTheme.textTheme.titleSmall);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('sidebar radii follow the skin', () {
    for (final skin in AppSkin.values) {
      testWidgets('${skin.name}: thumbnail tile uses the small radius', (
        tester,
      ) async {
        final spec = SkinSpec.of(skin, Brightness.light);
        await tester.runAsync(() async {
          await tester.pumpWidget(
            _host(
              skin,
              const Center(
                child: SizedBox(
                  width: 180,
                  height: 600,
                  child: ThumbnailRail(onJump: _noop),
                ),
              ),
              overrides: [
                defaultViewer(),
                readerRepositoryProvider.overrideWithValue(
                  FakeReaderRepository(),
                ),
              ],
            ),
          );
          await tester.pump();
          // Let the fake thumbnail render + decode settle.
          await Future<void>.delayed(const Duration(milliseconds: 200));
          await tester.pump();

          final tile = tester.widget<Container>(
            find.byKey(const Key('thumb-tile')).first,
          );
          final decoration = tile.decoration as BoxDecoration;
          expect(
            decoration.borderRadius,
            BorderRadius.circular(spec.radiusSmall),
          );
        });
        expect(tester.takeException(), isNull);
      });

      testWidgets(
        '${skin.name}: notes rail toggles and pane badge use the medium radius',
        (tester) async {
          final spec = SkinSpec.of(skin, Brightness.light);
          _FakeAnnotationNotifier.data = [_translatedAnnotation()];
          await tester.pumpWidget(
            _host(
              skin,
              const Row(children: [NotesRail()]),
              overrides: [
                annotationProvider.overrideWith(_FakeAnnotationNotifier.new),
                imageMarkProvider.overrideWith(_FakeImageMarkNotifier.new),
              ],
            ),
          );
          await tester.pump();
          await tester.pump();

          final toggles = tester.widgetList<Container>(
            find.byKey(const Key('notes-rail-toggle')),
          );
          expect(toggles, isNotEmpty);
          for (final toggle in toggles) {
            final decoration = toggle.decoration as BoxDecoration;
            expect(
              decoration.borderRadius,
              BorderRadius.circular(spec.radiusMedium),
            );
          }

          final badge = tester.widget<Container>(
            find.byKey(const Key('notes-pane-badge')),
          );
          final badgeDecoration = badge.decoration as BoxDecoration;
          expect(
            badgeDecoration.borderRadius,
            BorderRadius.circular(spec.radiusMedium),
          );
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets('${skin.name}: page placeholder uses the small radius', (
        tester,
      ) async {
        final spec = SkinSpec.of(skin, Brightness.light);
        await tester.pumpWidget(
          _host(
            skin,
            const Center(
              child: SizedBox(width: 800, height: 600, child: PdfPageScroll()),
            ),
            overrides: [
              defaultViewer(),
              readerRepositoryProvider.overrideWithValue(_PendingRenderRepo()),
              seededDisplayCalibration(k: 1.0),
            ],
          ),
        );
        await tester.pump();

        final placeholders = tester.widgetList<Container>(
          find.byKey(const Key('page-placeholder')),
        );
        expect(placeholders, isNotEmpty);
        for (final placeholder in placeholders) {
          final decoration = placeholder.decoration as BoxDecoration;
          expect(
            decoration.borderRadius,
            BorderRadius.circular(spec.radiusSmall),
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  });
}
