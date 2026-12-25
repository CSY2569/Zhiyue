import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/theme/reading_theme.dart';
import 'package:rbwa/core/widgets/app_focus_ring.dart';
import 'package:rbwa/core/widgets/app_overlay.dart';
import 'package:rbwa/features/settings/widgets/ai_reply_section.dart';
import 'package:rbwa/features/settings/widgets/settings_draft.dart';

ThemeData _theme(AppSkin skin, Brightness brightness) =>
    AppTheme.forSkin(skin, brightness, palette: ReadingPalette.paper);

Widget _app(ThemeData theme, Widget home) => MaterialApp(
  theme: theme,
  home: Scaffold(body: Center(child: home)),
);

void main() {
  for (final skin in AppSkin.values) {
    for (final brightness in Brightness.values) {
      final label = '${skin.name}/${brightness.name}';

      testWidgets('$label: focus ring follows descendant keyboard focus', (
        tester,
      ) async {
        final theme = _theme(skin, brightness);
        final spec = theme.extension<SkinSpec>()!;
        final radius = BorderRadius.circular(spec.radiusMedium);
        final node = FocusNode(debugLabel: 'focus-ring-target');
        addTearDown(node.dispose);

        await tester.pumpWidget(
          _app(
            theme,
            AppFocusRing(
              borderRadius: radius,
              child: FilledButton(
                focusNode: node,
                onPressed: () {},
                child: const Text('确认'),
              ),
            ),
          ),
        );
        expect(find.byKey(const Key('focus-ring')), findsNothing);

        node.requestFocus();
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('focus-ring')), findsOneWidget);
        final ring = tester.widget<DecoratedBox>(
          find.byKey(const Key('focus-ring')),
        );
        final decoration = ring.decoration as BoxDecoration;
        expect(decoration.borderRadius, radius);
        expect(
          (decoration.border! as Border).top.color,
          theme.colorScheme.primary,
        );

        node.unfocus();
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('focus-ring')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('$label: template chip focus ring uses the medium radius', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(1200, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final theme = _theme(skin, brightness);
        final spec = theme.extension<SkinSpec>()!;
        final draft = SettingsDraft();
        addTearDown(draft.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: AiReplySection(
                  draft: draft,
                  loadTemplateText: (_) async {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final chip = find.byKey(const Key('settings-template-chip')).first;
        final ring = tester.widget<AppFocusRing>(
          find.ancestor(of: chip, matching: find.byType(AppFocusRing)).first,
        );
        expect(ring.borderRadius, BorderRadius.circular(spec.radiusMedium));

        // Focus the chip's own ink focus node and expect its ring.
        final label = find.descendant(of: chip, matching: find.byType(Text));
        Focus.of(tester.element(label.first)).requestFocus();
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('focus-ring')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('$label: dialog actions and sheet rows are Tab-focusable', (
        tester,
      ) async {
        final theme = _theme(skin, brightness);
        var actionTaps = 0;
        var sheetTaps = 0;
        await tester.pumpWidget(
          _app(
            theme,
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppDialogAction(label: '取消', onPressed: () => actionTaps++),
                AppDialogAction(
                  label: '确定',
                  primary: true,
                  onPressed: () => actionTaps++,
                ),
                AppSheetItem(
                  icon: LucideIcons.folder,
                  label: '小说',
                  onTap: () => sheetTaps++,
                ),
              ],
            ),
          ),
        );
        expect(tester.takeException(), isNull);

        final spec = theme.extension<SkinSpec>()!;
        final rounded = BorderRadius.circular(spec.radiusMedium);
        const pill = BorderRadius.all(Radius.circular(999));
        BorderRadius ringRadius(Finder trigger) => tester
            .widget<AppFocusRing>(
              find
                  .ancestor(of: trigger, matching: find.byType(AppFocusRing))
                  .first,
            )
            .borderRadius;
        // Rings mirror the button shape: graphite's solidRounded buttons use
        // the medium token, the pill buttons and sheet rows are capsules.
        expect(ringRadius(find.widgetWithText(TextButton, '取消')), rounded);
        expect(
          ringRadius(find.widgetWithText(FilledButton, '确定')),
          skin == AppSkin.graphite ? rounded : pill,
        );
        expect(ringRadius(find.text('小说')), pill);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('focus-ring')), findsOneWidget);

        // Walking the whole focus chain keeps exactly one ring visible and
        // must not throw (the wrapper is not focusable itself).
        for (var i = 0; i < 2; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('focus-ring')), findsOneWidget);
        }
        expect(tester.takeException(), isNull);

        // Wrapping the actions must not change their tap semantics.
        await tester.tap(find.text('取消'));
        await tester.tap(find.text('确定'));
        await tester.tap(find.text('小说'));
        await tester.pumpAndSettle();
        expect(actionTaps, 2);
        expect(sheetTaps, 1);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
