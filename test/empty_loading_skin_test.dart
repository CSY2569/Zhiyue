import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/theme/reading_theme.dart';
import 'package:rbwa/core/widgets/empty_state.dart';
import 'package:rbwa/core/widgets/loading_state.dart';

ThemeData _theme(AppSkin skin, Brightness brightness) =>
    AppTheme.forSkin(skin, brightness, palette: ReadingPalette.paper);

void main() {
  for (final skin in AppSkin.values) {
    for (final brightness in Brightness.values) {
      final label = '${skin.name}/${brightness.name}';

      testWidgets('$label: empty state title and icon follow the skin', (
        tester,
      ) async {
        final theme = _theme(skin, brightness);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: const Scaffold(
              body: EmptyState(
                title: '没有内容',
                message: '换一本书试试',
                icon: LucideIcons.bookOpen,
              ),
            ),
          ),
        );

        final title = tester.widget<Text>(find.text('没有内容'));
        expect(
          title.style?.fontFamily,
          theme.textTheme.titleMedium?.fontFamily,
        );
        if (skin == AppSkin.editorial) {
          expect(title.style?.fontFamily, 'ZhiYueSerif');
        } else {
          expect(title.style?.fontFamily, isNot('ZhiYueSerif'));
        }
        final icon = tester.widget<Icon>(find.byIcon(LucideIcons.bookOpen));
        expect(icon.color, theme.colorScheme.outline);
        expect(tester.takeException(), isNull);
      });

      testWidgets('$label: loading indicators use the skin primary colour', (
        tester,
      ) async {
        final theme = _theme(skin, brightness);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: const Scaffold(
              body: Column(
                children: [
                  Expanded(child: LoadingState(label: '加载中')),
                  InlineSpinner(),
                ],
              ),
            ),
          ),
        );

        final loading = tester.widget<CircularProgressIndicator>(
          find.descendant(
            of: find.byType(LoadingState),
            matching: find.byType(CircularProgressIndicator),
          ),
        );
        expect(loading.color, theme.colorScheme.primary);
        final inline = tester.widget<CircularProgressIndicator>(
          find.descendant(
            of: find.byType(InlineSpinner),
            matching: find.byType(CircularProgressIndicator),
          ),
        );
        expect(inline.color, theme.colorScheme.primary);
        expect(find.text('加载中'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
