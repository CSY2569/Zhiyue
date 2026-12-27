import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/theme/reading_theme.dart';
import 'package:rbwa/core/widgets/app_overlay.dart';
import 'package:rbwa/core/widgets/confirm_dialog.dart';
import 'package:rbwa/core/widgets/text_input_dialog.dart';

ThemeData _theme(AppSkin skin) => AppTheme.forSkin(
      skin,
      Brightness.light,
      palette: ReadingPalette.paper,
    );

Widget _app(Widget home, ThemeData theme) => ProviderScope(
      child: MaterialApp(
        theme: theme,
        home: Scaffold(body: Center(child: home)),
      ),
    );

Widget _opener(ThemeData theme, void Function(BuildContext) open) => _app(
      Builder(
        builder: (context) => FilledButton(
          onPressed: () => open(context),
          child: const Text('open'),
        ),
      ),
      theme,
    );

/// The one overlay panel painting [radius], with its decoration inspected.
BoxDecoration _panel(
  WidgetTester tester,
  Finder scope, {
  required BorderRadius radius,
}) {
  final panels = tester
      .widgetList<DecoratedBox>(
        find.descendant(of: scope, matching: find.byType(DecoratedBox)),
      )
      .map((box) => box.decoration)
      .whereType<BoxDecoration>()
      .where((decoration) => decoration.borderRadius == radius)
      .toList();
  expect(panels, hasLength(1), reason: 'one panel with radius $radius');
  return panels.single;
}

void main() {
  test('panel radius and shadow follow the skin tokens', () {
    const expectedRadius = {
      AppSkin.editorial: 16.0,
      AppSkin.graphite: 16.0,
      AppSkin.warm: 16.0,
      AppSkin.glass: 24.0,
    };
    for (final skin in AppSkin.values) {
      final spec = SkinSpec.of(skin, Brightness.light);
      final colors = SkinColors.of(skin, Brightness.light);
      expect(spec.panelRadius, expectedRadius[skin]);
      expect(spec.panelRadius, colors.radiusPanel);
      expect(spec.panelShadow, colors.panelShadow);
    }
  });

  for (final skin in AppSkin.values) {
    testWidgets('AppDialog uses the ${skin.name} panel shell', (tester) async {
      final theme = _theme(skin);
      final spec = theme.extension<SkinSpec>()!;
      await tester.pumpWidget(_opener(
        theme,
        (context) => showConfirmDialog(
          context,
          title: '删除书籍',
          content: '确定删除？',
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      // Material's stock AlertDialog must not be used.
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(AppDialog), findsOneWidget);

      final panel = _panel(
        tester,
        find.byType(AppDialog),
        radius: BorderRadius.circular(spec.panelRadius),
      );
      expect(panel.color,
          spec.glass?.shellFill ?? theme.colorScheme.surfaceContainerLow);
      expect(panel.boxShadow, spec.panelShadow);

      final title = tester.widget<Text>(find.text('删除书籍'));
      expect(title.style?.fontFamily, theme.textTheme.titleMedium?.fontFamily);
      expect(title.style?.fontWeight, spec.title.overlayWeight);
      if (skin == AppSkin.editorial) {
        expect(title.style?.fontFamily, 'ZhiYueSerif');
      } else if (skin == AppSkin.glass) {
        expect(title.style?.fontFamily, 'ZhiYueKai');
      } else {
        expect(title.style?.fontFamily, isNot('ZhiYueSerif'));
      }

      // Action shape comes from the button theme, not a local StadiumBorder.
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, '取消'))
            .style
            ?.shape,
        isNull,
      );
      expect(find.text('删除'), findsOneWidget);
      expect(find.text('取消'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'text input dialog leaves field chrome to the ${skin.name} theme',
        (tester) async {
      final theme = _theme(skin);
      await tester.pumpWidget(_opener(
        theme,
        (context) => showTextInputDialog(
          context,
          title: '新建文件夹',
          label: '名称',
          hint: '输入名称',
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(AppDialog), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.decoration?.border, isNull);
      expect(field.decoration?.filled, isNull);
      expect(field.decoration?.labelText, isNull);
      expect(find.text('名称'), findsOneWidget);
      expect(field.decoration?.hintText, '输入名称');
      // The single-line label sits above a 36 high field.
      expect(tester.getSize(find.byType(TextField)).height, 36);

      final inputTheme = theme.inputDecorationTheme;
      expect(inputTheme.border, isA<OutlineInputBorder>());
      expect(inputTheme.filled, isTrue);

      // The primary action shape comes from the filled-button theme too.
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '确定'))
            .style
            ?.shape,
        isNull,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('AppSheet uses the ${skin.name} panel shell', (tester) async {
      final theme = _theme(skin);
      final spec = theme.extension<SkinSpec>()!;
      var tapped = false;
      await tester.pumpWidget(_opener(
        theme,
        (context) => showAppSheet<void>(
          context,
          title: '移动到文件夹',
          children: [
            AppSheetItem(
              icon: LucideIcons.folder,
              label: '小说',
              onTap: () => tapped = true,
            ),
          ],
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.byType(AppSheet), findsOneWidget);
      final panel = _panel(
        tester,
        find.byType(AppSheet),
        radius: BorderRadius.vertical(top: Radius.circular(spec.panelRadius)),
      );
      expect(panel.color,
          spec.glass?.shellFill ?? theme.colorScheme.surfaceContainerLow);
      expect(panel.boxShadow, spec.panelShadow);

      final title = tester.widget<Text>(find.text('移动到文件夹'));
      expect(title.style?.fontFamily, theme.textTheme.titleSmall?.fontFamily);
      expect(title.style?.fontWeight, spec.title.overlayWeight);
      // showClose defaults to false.
      expect(find.byIcon(LucideIcons.x), findsNothing);

      await tester.tap(find.text('小说'));
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  group('without a SkinSpec', () {
    testWidgets('AppDialog falls back to radius 16 and no shadow',
        (tester) async {
      final theme = ThemeData();
      await tester.pumpWidget(_opener(
        theme,
        (context) => showConfirmDialog(
          context,
          title: '删除书籍',
          content: '确定删除？',
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.byType(AppDialog), findsOneWidget);
      final panel = _panel(
        tester,
        find.byType(AppDialog),
        radius: BorderRadius.circular(16),
      );
      expect(panel.color, theme.colorScheme.surfaceContainerLow);
      // The fallback is the neutral empty list, not the old Golden shadow.
      expect(panel.boxShadow, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('AppSheet falls back to radius 16 and no shadow', (tester) async {
      final theme = ThemeData();
      await tester.pumpWidget(_opener(
        theme,
        (context) => showAppSheet<void>(
          context,
          title: '标题',
          children: const [SizedBox(height: 8)],
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.byType(AppSheet), findsOneWidget);
      final panel = _panel(
        tester,
        find.byType(AppSheet),
        radius: BorderRadius.vertical(top: const Radius.circular(16)),
      );
      expect(panel.color, theme.colorScheme.surfaceContainerLow);
      expect(panel.boxShadow, isEmpty);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('showAppSheet forwards showClose to the shared shell',
      (tester) async {
    await tester.pumpWidget(_opener(
      _theme(AppSkin.editorial),
      (context) => showAppSheet<void>(
        context,
        title: '标题',
        showClose: true,
        children: const [SizedBox(height: 8)],
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(AppSheet), findsOneWidget);
    expect(find.byIcon(LucideIcons.x), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('theme themes popup menus and snackbars to the panel language',
      (tester) async {
    final theme = AppTheme.light();
    final scheme = theme.colorScheme;
    final lightSkin = SkinColors.of(AppSkin.editorial, Brightness.light);
    expect(theme.popupMenuTheme.color, scheme.surfaceContainerLow);
    expect(
      (theme.popupMenuTheme.shape as RoundedRectangleBorder).borderRadius,
      BorderRadius.circular(lightSkin.radiusPanel),
    );
    expect(theme.snackBarTheme.behavior, SnackBarBehavior.floating);
    expect(theme.bottomSheetTheme.backgroundColor, lightSkin.surface);
    final chipShape = theme.chipTheme.shape;
    expect(chipShape, isA<RoundedRectangleBorder>());
    expect((chipShape as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(lightSkin.radiusSmall));
  });
}
