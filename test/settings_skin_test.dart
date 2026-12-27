import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/theme/reading_theme.dart';
import 'package:rbwa/data/repositories/settings_repository.dart';
import 'package:rbwa/core/widgets/app_glass_surface.dart';
import 'package:rbwa/features/settings/widgets/ai_reply_section.dart';
import 'package:rbwa/features/settings/widgets/appearance_section.dart';
import 'package:rbwa/features/settings/widgets/settings_draft.dart';
import 'package:rbwa/features/settings/widgets/settings_widgets.dart';

import 'helpers/fake_settings.dart';

ThemeData _theme(AppSkin skin, Brightness brightness) => AppTheme.forSkin(
  skin,
  brightness,
  palette: readingPaletteFor(ReadingTheme.paper),
);

/// Pumps one settings section on its own in the given skin and brightness.
Future<void> _pumpSection(
  WidgetTester tester,
  AppSkin skin,
  Brightness brightness,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: _theme(skin, brightness),
      home: const Scaffold(
        body: SettingsSection(
          title: '外观',
          description: '设置界面的一般外观',
          icon: Icons.palette_outlined,
          children: [SizedBox(height: 24)],
        ),
      ),
    ),
  );
  await tester.pump();
}

/// Pumps a single settings text field in the given skin and brightness.
Future<void> _pumpTextField(
  WidgetTester tester,
  AppSkin skin,
  Brightness brightness,
) async {
  final controller = TextEditingController();
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: _theme(skin, brightness),
      home: Scaffold(
        body: SettingsTextField(controller: controller, label: '接口地址'),
      ),
    ),
  );
  await tester.pump();
}

/// Pumps the appearance section with the persisted settings faked out.
Future<void> _pumpAppearance(
  WidgetTester tester,
  AppSkin skin,
  Brightness brightness,
) async {
  tester.view.physicalSize = const Size(1200, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [settingsRepositoryProvider.overrideWithValue(FakeSettings())],
      child: MaterialApp(
        theme: _theme(skin, brightness),
        home: const Scaffold(body: AppearanceSection()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Pumps the AI reply section (which hosts the template chip) in isolation.
Future<SettingsDraft> _pumpAiReply(
  WidgetTester tester,
  AppSkin skin,
  Brightness brightness,
) async {
  tester.view.physicalSize = const Size(1200, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final draft = SettingsDraft();
  addTearDown(draft.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: _theme(skin, brightness),
      home: Scaffold(
        body: SingleChildScrollView(
          child: AiReplySection(draft: draft, loadTemplateText: (_) async {}),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return draft;
}

void main() {
  for (final skin in AppSkin.values) {
    for (final brightness in Brightness.values) {
      final label = '${skin.name}/${brightness.name}';

      group('settings section in $label', () {
        testWidgets('panel decoration follows the skin tokens', (tester) async {
          final spec = SkinSpec.of(skin, brightness);
          await _pumpSection(tester, skin, brightness);

          final section = find.byKey(const Key('settings-section'));
          expect(section, findsOneWidget);
          if (spec.glass != null) {
            final surface = tester.widget<AppGlassSurface>(section);
            expect(surface.layer, AppGlassLayer.card);
          } else {
            final decoration =
                tester.widget<DecoratedBox>(section).decoration as BoxDecoration;
            final theme = Theme.of(tester.element(section));
            expect(
              decoration.borderRadius,
              BorderRadius.circular(spec.panelRadius),
            );
            expect((decoration.border! as Border).top.color, spec.hairline);
            expect(decoration.boxShadow, spec.panelShadow);
            expect(decoration.color, theme.colorScheme.surfaceContainerLow);
          }
          expect(tester.takeException(), isNull);
        });

        testWidgets('title family and weight follow the skin', (tester) async {
          final spec = SkinSpec.of(skin, brightness);
          await _pumpSection(tester, skin, brightness);

          final title = tester.widget<Text>(find.text('外观'));
          final theme = Theme.of(
            tester.element(find.byKey(const Key('settings-section'))),
          );

          expect(
            title.style?.fontFamily,
            theme.textTheme.titleSmall?.fontFamily,
          );
          expect(
            title.style?.fontWeight,
            spec.title.overlayWeight,
          );
          if (spec.title.family != null) {
            expect(title.style?.fontFamily, spec.title.family);
          } else {
            expect(title.style?.fontFamily, isNot('ZhiYueSerif'));
          }
          expect(tester.takeException(), isNull);
        });
      });

      group('settings text field in $label', () {
        testWidgets('leaves its border to inputDecorationTheme', (
          tester,
        ) async {
          await _pumpTextField(tester, skin, brightness);

          final field = tester.widget<TextField>(find.byType(TextField));
          expect(field.decoration?.border, isNull);

          final theme = Theme.of(tester.element(find.byType(TextField)));
          final inputTheme = theme.inputDecorationTheme;
          expect(inputTheme.border, isA<OutlineInputBorder>());
          expect(inputTheme.filled, isTrue);
          expect(tester.takeException(), isNull);
        });
      });

      group('appearance section in $label', () {
        testWidgets('skin swatches derive from SkinColors light accents', (
          tester,
        ) async {
          await _pumpAppearance(tester, skin, brightness);

          for (final swatchSkin in AppSkin.values) {
            final swatch = find.byKey(Key('skin-swatch-${swatchSkin.name}'));
            expect(swatch, findsOneWidget);
            final decoration =
                tester.widget<Container>(swatch).decoration as BoxDecoration;
            expect(
              decoration.color,
              SkinColors.of(swatchSkin, Brightness.light).accent,
            );
            expect(decoration.shape, BoxShape.circle);
          }
          expect(tester.takeException(), isNull);
        });
      });

      group('template chip in $label', () {
        testWidgets('uses radiusMedium and material ink interaction', (
          tester,
        ) async {
          final spec = SkinSpec.of(skin, brightness);
          final draft = await _pumpAiReply(tester, skin, brightness);

          final chip = find.byKey(const Key('settings-template-chip'));
          expect(chip, findsOneWidget);
          final theme = Theme.of(tester.element(chip));
          final inkWell = tester.widget<InkWell>(chip);
          expect(
            inkWell.borderRadius,
            BorderRadius.circular(spec.radiusMedium),
          );
          expect(
            find.ancestor(of: chip, matching: find.byType(Material)),
            findsWidgets,
          );

          final ink = tester.widget<Ink>(
            find.descendant(of: chip, matching: find.byType(Ink)),
          );
          final inkDecoration = ink.decoration as BoxDecoration;
          expect(
            inkDecoration.borderRadius,
            BorderRadius.circular(spec.radiusMedium),
          );
          expect(
            inkDecoration.color,
            theme.colorScheme.surfaceContainerHighest,
          );

          await tester.tap(chip);
          await tester.pumpAndSettle();
          expect(draft.promptTemplate, 'custom');

          final selectedInk = tester.widget<Ink>(
            find.descendant(of: chip, matching: find.byType(Ink)),
          );
          expect(
            (selectedInk.decoration as BoxDecoration).color,
            theme.colorScheme.primaryContainer,
          );
          expect(tester.takeException(), isNull);
        });
      });
    }
  }
}
