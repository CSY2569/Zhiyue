import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/theme/reading_theme.dart';
import 'package:rbwa/core/widgets/app_focus_ring.dart';
import 'package:rbwa/core/widgets/app_panel.dart';
import 'package:rbwa/core/widgets/nav_pill_button.dart';
import 'package:rbwa/core/widgets/page_header.dart';

Widget host(Widget child, {AppSkin skin = AppSkin.editorial}) => MaterialApp(
      theme: AppTheme.forSkin(skin, Brightness.light,
          palette: readingPaletteFor(ReadingTheme.paper)),
      home: Scaffold(body: Center(child: child)),
    );

BoxDecoration _pillDecoration(WidgetTester tester) {
  final container = tester.widget<AnimatedContainer>(
    find.descendant(
      of: find.byType(NavPillButton),
      matching: find.byType(AnimatedContainer),
    ),
  );
  return container.decoration! as BoxDecoration;
}

void main() {
  group('NavPillButton', () {
    testWidgets(
        'icon-only pill is 36x36 with a 20px icon, selected colors and a tap callback',
        (tester) async {
      var taps = 0;
      await tester.pumpWidget(host(
        NavPillButton(
          icon: LucideIcons.search,
          tooltip: '全文搜索',
          selected: true,
          onPressed: () => taps++,
        ),
      ));

      final button = find.byType(NavPillButton);
      expect(tester.getSize(button), const Size(36, 36));

      final theme = Theme.of(tester.element(button));
      final icon = tester.widget<Icon>(find.byIcon(LucideIcons.search));
      expect(icon.size, 20);
      expect(icon.color, theme.colorScheme.onPrimaryContainer);

      final decoration = _pillDecoration(tester);
      expect(decoration.color, theme.colorScheme.primaryContainer);
      expect((decoration.border! as Border).top.color,
          theme.colorScheme.primaryContainer);

      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(taps, 1);
    });

    testWidgets('title pill uses the 20px skin title face', (tester) async {
      for (final (skin, serif) in [
        (AppSkin.editorial, true),
        (AppSkin.graphite, false),
      ]) {
        await tester.pumpWidget(host(
          NavPillButton(
            label: '我的书库',
            emphasizeTitle: true,
            onPressed: () {},
          ),
          skin: skin,
        ));
        // MaterialApp animates theme changes; settle before reading the face.
        await tester.pumpAndSettle();

        final text = tester.widget<Text>(find.text('我的书库'));
        expect(text.style?.fontSize, 20, reason: skin.name);
        if (serif) {
          expect(text.style?.fontFamily, 'ZhiYueSerif', reason: skin.name);
        } else {
          expect(text.style?.fontFamily, isNot('ZhiYueSerif'),
              reason: skin.name);
        }
      }
    });

    testWidgets('interactive pill shows its focus ring on Tab', (tester) async {
      await tester.pumpWidget(host(
        NavPillButton(
          icon: LucideIcons.search,
          tooltip: '全文搜索',
          onPressed: () {},
        ),
      ));
      expect(find.byType(AppFocusRing), findsOneWidget);
      expect(find.byKey(const Key('focus-ring')), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();

      final ring = find.byKey(const Key('focus-ring'));
      expect(ring, findsOneWidget);
      final decoration =
          tester.widget<DecoratedBox>(ring).decoration as BoxDecoration;
      expect(decoration.borderRadius, BorderRadius.circular(10));
    });

    testWidgets('hovering an interactive pill turns the hairline into accent',
        (tester) async {
      await tester.pumpWidget(host(
        NavPillButton(
          icon: LucideIcons.search,
          tooltip: '全文搜索',
          onPressed: () {},
        ),
      ));
      final theme =
          Theme.of(tester.element(find.byType(NavPillButton)));
      expect((_pillDecoration(tester).border! as Border).top.color,
          theme.colorScheme.outlineVariant);

      final gesture =
          await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(gesture.removePointer);
      await gesture.addPointer(location: Offset.zero);
      await tester.pump();
      await gesture.moveTo(tester.getCenter(find.byType(NavPillButton)));
      await tester.pumpAndSettle();

      expect((_pillDecoration(tester).border! as Border).top.color,
          theme.colorScheme.primary);
    });

    testWidgets('informational pill has no ink well, focus ring or focus stop',
        (tester) async {
      await tester.pumpWidget(host(
        const NavPillButton(
          icon: LucideIcons.sparkles,
          tooltip: 'AI 对话',
          selected: true,
        ),
      ));
      expect(find.byType(InkWell), findsNothing);
      expect(find.byType(AppFocusRing), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('focus-ring')), findsNothing);
    });

    testWidgets('icon-only pill without any message builds no Tooltip',
        (tester) async {
      await tester.pumpWidget(host(
        const NavPillButton(icon: LucideIcons.sparkles),
      ));
      expect(find.byType(Tooltip), findsNothing);
    });

    testWidgets('label pill shrink-wraps so four pills stay on one row',
        (tester) async {
      const available = 400.0;
      await tester.pumpWidget(host(
        SizedBox(
          width: available,
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              NavPillButton(
                label: '我的书库',
                emphasizeTitle: true,
                onPressed: () {},
              ),
              NavPillButton(
                icon: LucideIcons.library,
                tooltip: '书库',
                selected: true,
                onPressed: () {},
              ),
              NavPillButton(
                icon: LucideIcons.sparkles,
                tooltip: 'AI 对话',
                onPressed: () {},
              ),
              NavPillButton(
                icon: LucideIcons.search,
                tooltip: '全文搜索',
                onPressed: () {},
              ),
            ],
          ),
        ),
      ));

      final pills = find.byType(NavPillButton);
      expect(pills, findsNWidgets(4));
      final titlePill = find.ancestor(
        of: find.text('我的书库'),
        matching: find.byType(NavPillButton),
      );
      expect(titlePill, findsOneWidget);
      final labelRect = tester.getRect(titlePill);
      expect(labelRect.height, 36);
      expect(labelRect.width, lessThan(available));
      expect(
        tester.getCenter(find.text('我的书库')).dy,
        closeTo(labelRect.center.dy, 0.01),
      );

      for (var i = 1; i < 4; i++) {
        final pill = pills.at(i);
        final rect = tester.getRect(pill);
        expect(rect.top, labelRect.top, reason: 'pill $i wrapped to a new row');
        expect(rect.size, const Size(36, 36));
        expect(
          tester
              .getCenter(find.descendant(
                of: pill,
                matching: find.byType(Icon),
              ))
              .dy,
          closeTo(rect.center.dy, 0.01),
        );
      }
    });
  });

  group('PageHeader', () {
    testWidgets('AI header renders title, subtitle and only the current icon',
        (tester) async {
      await tester.pumpWidget(host(const PageHeader(
        title: 'AI 对话',
        subtitle: '按书查看历史对话',
        currentIcon: LucideIcons.sparkles,
        currentIconTooltip: 'AI 对话',
      )));

      final theme = Theme.of(tester.element(find.byType(PageHeader)));
      final title = tester.widget<Text>(find.text('AI 对话'));
      expect(title.style, theme.textTheme.headlineSmall?.copyWith(height: 1.1));
      expect(find.text('按书查看历史对话'), findsOneWidget);

      final pill = find.byType(NavPillButton);
      expect(pill, findsOneWidget);
      final button = tester.widget<NavPillButton>(pill);
      expect(button.icon, LucideIcons.sparkles);
      expect(button.tooltip, 'AI 对话');
      expect(button.selected, isTrue);
      expect(button.onPressed, isNotNull);
      expect(find.byType(AppFocusRing), findsOneWidget);

      expect(find.byIcon(LucideIcons.sparkles), findsOneWidget);
      expect(find.byType(Icon), findsOneWidget);
      expect(find.byIcon(LucideIcons.library), findsNothing);
      expect(find.byIcon(LucideIcons.search), findsNothing);
      expect(find.byIcon(LucideIcons.settings), findsNothing);

      // The current-page marker is a real interactive pill with a no-op tap.
      await tester.tap(pill);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('settings header has no icon', (tester) async {
      await tester.pumpWidget(host(const PageHeader(title: '设置')));
      expect(find.text('设置'), findsOneWidget);
      expect(find.byType(NavPillButton), findsNothing);
      expect(find.byType(Icon), findsNothing);
      expect(find.byType(AppFocusRing), findsNothing);
    });
  });

  group('AppPanel', () {
    testWidgets(
        'panel has radius 16, surfaceContainerLow fill, hairline border and panelShadow',
        (tester) async {
      await tester.pumpWidget(host(
        const SizedBox(
          width: 200,
          height: 120,
          child: AppPanel(child: ColoredBox(color: Colors.red)),
        ),
      ));

      final panel = find.byType(AppPanel);
      final theme = Theme.of(tester.element(panel));
      final spec = theme.extension<SkinSpec>()!;

      final decorated = tester.widget<DecoratedBox>(
        find
            .descendant(of: panel, matching: find.byType(DecoratedBox))
            .first,
      );
      final decoration = decorated.decoration as BoxDecoration;
      expect(decoration.borderRadius, BorderRadius.circular(16));
      expect(decoration.color, theme.colorScheme.surfaceContainerLow);
      // Fill and shadow stay on the background layer; the hairline moved to a
      // foreground decoration so opaque children cannot cover it.
      expect(decoration.border, isNull);
      expect(decoration.boxShadow, spec.panelShadow);

      final foreground = tester.widget<DecoratedBox>(
        find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              w.position == DecorationPosition.foreground,
        ),
      );
      final borderDecoration = foreground.decoration as BoxDecoration;
      final border = borderDecoration.border! as Border;
      expect(border.top.color, spec.hairline);
      expect(border.top.width, 1);
      expect(borderDecoration.borderRadius, BorderRadius.circular(16));
      // The foreground layer is inside the clip and above the opaque child.
      expect(
        find.ancestor(
          of: find.byType(ColoredBox),
          matching: find.byWidgetPredicate(
            (w) =>
                w is DecoratedBox &&
                w.position == DecorationPosition.foreground,
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.ancestor(
          of: find.byWidgetPredicate(
            (w) =>
                w is DecoratedBox &&
                w.position == DecorationPosition.foreground,
          ),
          matching: find.byType(ClipRRect),
        ),
        findsOneWidget,
      );
    });

    testWidgets('child is clipped to the rounded shape', (tester) async {
      await tester.pumpWidget(host(
        const SizedBox(
          width: 200,
          height: 120,
          child: AppPanel(child: ColoredBox(color: Colors.red)),
        ),
      ));

      final clip = tester.widget<ClipRRect>(
        find
            .ancestor(
              of: find.byType(ColoredBox),
              matching: find.byType(ClipRRect),
            )
            .first,
      );
      expect(clip.borderRadius, BorderRadius.circular(16));
    });

    testWidgets('color, radius, shadow and border can be overridden',
        (tester) async {
      await tester.pumpWidget(host(
        const SizedBox(
          width: 200,
          height: 120,
          child: AppPanel(
            color: Colors.green,
            radius: 8,
            shadow: false,
            border: false,
            child: ColoredBox(color: Colors.red),
          ),
        ),
      ));

      final panel = find.byType(AppPanel);
      final decoration = tester
          .widget<DecoratedBox>(find
              .descendant(of: panel, matching: find.byType(DecoratedBox))
              .first)
          .decoration as BoxDecoration;
      expect(decoration.color, Colors.green);
      expect(decoration.borderRadius, BorderRadius.circular(8));
      expect(decoration.border, isNull);
      expect(decoration.boxShadow, isEmpty);
      // border: false removes the foreground hairline decoration entirely.
      expect(
        find.descendant(
          of: panel,
          matching: find.byWidgetPredicate(
            (w) =>
                w is DecoratedBox &&
                w.position == DecorationPosition.foreground,
          ),
        ),
        findsNothing,
      );
    });
  });
}
