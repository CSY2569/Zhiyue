import 'dart:convert' show base64Decode;
import 'dart:typed_data' show Uint8List;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/theme/reading_theme.dart';
import 'package:rbwa/core/widgets/app_overlay.dart';
import 'package:rbwa/data/repositories/ai_repository.dart';
import 'package:rbwa/features/ai/providers/ai_provider.dart';
import 'package:rbwa/features/ai/widgets/ai_composer_field.dart';
import 'package:rbwa/features/ai/widgets/ai_panel_side.dart';
import 'package:rbwa/features/ai/widgets/message_bubble.dart';
import 'package:rbwa/features/ai/widgets/result_card.dart';
import 'package:rbwa/src/rust/models/ai.dart';

import 'helpers/fake_ai_repo.dart';

/// 1x1 transparent PNG used as a fake vision capture.
final _tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

ThemeData _theme(AppSkin skin) => AppTheme.forSkin(
  skin,
  Brightness.light,
  palette: readingPaletteFor(ReadingTheme.paper),
);

/// Pumps the floating result card in the given skin and opens an answer so
/// the card is actually drawn.
Future<void> _pumpResultCard(WidgetTester tester, AppSkin skin) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [aiRepositoryProvider.overrideWithValue(FakeAiRepo())],
      child: MaterialApp(
        theme: _theme(skin),
        home: const Scaffold(body: Stack(children: [ResultCard()])),
      ),
    ),
  );
  final container = ProviderScope.containerOf(
    tester.element(find.byType(ResultCard)),
  );
  await container
      .read(aiProvider.notifier)
      .startAction(AiActionType.explain, 'q', bookId: null, bookTitle: null);
  await tester.pumpAndSettle();
}

/// Pumps one bubble on its own so the shared `message-bubble` key stays
/// unique among siblings.
Future<void> _pumpBubble(
  WidgetTester tester,
  AppSkin skin, {
  required AiRole role,
  Uint8List? imagePng,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: _theme(skin),
      home: Scaffold(
        body: AiMessageBubble(role: role, content: '消息', imagePng: imagePng),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('result card follows the skin', () {
    for (final skin in AppSkin.values) {
      testWidgets('${skin.name}: panel radius, shadow, surface and border', (
        tester,
      ) async {
        final spec = SkinSpec.of(skin, Brightness.light);
        final theme = _theme(skin);

        await _pumpResultCard(tester, skin);

        final surface = find.byKey(const Key('result-card-surface'));
        expect(surface, findsOneWidget);
        final context = tester.element(surface);
        final decoration =
            tester.widget<DecoratedBox>(surface).decoration as BoxDecoration;
        expect(
          decoration.borderRadius,
          BorderRadius.circular(spec.panelRadius),
        );
        expect(decoration.boxShadow, spec.panelShadow);
        expect(decoration.color, appOverlayColor(context));
        expect(
          (decoration.border! as Border).top.color,
          appOverlayBorder(context),
        );
        // The overlay colour must come from the theme, not a hardcoded fill.
        expect(decoration.color, theme.colorScheme.surfaceContainerLow);
        expect(tester.takeException(), isNull);
      });

      testWidgets('${skin.name}: title family follows serifTitles', (
        tester,
      ) async {
        final spec = SkinSpec.of(skin, Brightness.light);

        await _pumpResultCard(tester, skin);

        final title = tester.widget<Text>(find.text('AI 结果'));
        if (spec.serifTitles) {
          expect(title.style?.fontFamily, 'ZhiYueSerif');
        } else {
          expect(title.style?.fontFamily, isNot('ZhiYueSerif'));
        }
        // The legacy literal 'serif' family must be gone from the card.
        for (final text in tester.widgetList<Text>(
          find.descendant(
            of: find.byType(ResultCard),
            matching: find.byType(Text),
          ),
        )) {
          expect(
            text.style?.fontFamily,
            isNot('serif'),
            reason: 'legacy serif family still used by "${text.data}"',
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('message bubble follows the skin', () {
    for (final skin in AppSkin.values) {
      testWidgets('${skin.name}: user and assistant bubbles use radiusMedium', (
        tester,
      ) async {
        final spec = SkinSpec.of(skin, Brightness.light);

        for (final role in [AiRole.user, AiRole.assistant]) {
          await _pumpBubble(tester, skin, role: role);
          final bubble = find.byKey(const Key('message-bubble'));
          expect(bubble, findsOneWidget);
          final decoration =
              tester.widget<Container>(bubble).decoration as BoxDecoration;
          expect(
            decoration.borderRadius,
            BorderRadius.circular(spec.radiusMedium),
          );
          expect(tester.takeException(), isNull);
        }
      });

      testWidgets('${skin.name}: attached image uses radiusSmall', (
        tester,
      ) async {
        final spec = SkinSpec.of(skin, Brightness.light);

        await _pumpBubble(tester, skin, role: AiRole.user, imagePng: _tinyPng);
        await tester.pumpAndSettle();

        final clip = find.descendant(
          of: find.byKey(const Key('message-bubble')),
          matching: find.byType(ClipRRect),
        );
        expect(clip, findsOneWidget);
        expect(
          tester.widget<ClipRRect>(clip).borderRadius,
          BorderRadius.circular(spec.radiusSmall),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('AI composer field lets the theme own the border', () {
    for (final skin in AppSkin.values) {
      testWidgets('${skin.name}: decoration border is null and theme decides', (
        tester,
      ) async {
        final theme = _theme(skin);

        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: AiComposerField(hint: '向 AI 提问…', onSend: (_) {}),
            ),
          ),
        );

        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.decoration?.border, isNull);
        final border = theme.inputDecorationTheme.border;
        expect(border, isA<OutlineInputBorder>());
        expect(theme.inputDecorationTheme.filled, isTrue);
        expect(
          tester.getSize(find.byType(AiComposerField)).height,
          greaterThanOrEqualTo(38),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('AI side panel smoke', () {
    for (final skin in AppSkin.values) {
      testWidgets('${skin.name}: panel chrome follows the theme surface', (
        tester,
      ) async {
        final theme = _theme(skin);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [aiRepositoryProvider.overrideWithValue(FakeAiRepo())],
            child: MaterialApp(
              theme: theme,
              home: const Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 320,
                    height: 600,
                    child: AiPanelSide(),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final material = tester.widget<Material>(
          find
              .descendant(
                of: find.byType(AiPanelSide),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(material.color, theme.colorScheme.surfaceContainerLow);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
