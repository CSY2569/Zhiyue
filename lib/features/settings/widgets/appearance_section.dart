import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/glass_effects_controller.dart';
import 'package:rbwa/core/theme/reading_theme.dart';
import 'package:rbwa/core/theme/reading_theme_controller.dart';
import 'package:rbwa/core/theme/skin_controller.dart';
import 'package:rbwa/core/theme/theme_controller.dart';
import 'package:rbwa/features/settings/widgets/settings_widgets.dart';

/// Appearance section: three independent appearance preferences.
///
/// Skin (app chrome), brightness (light/dark) and page palette (PDF page
/// rendering) are deliberately separate settings. Each selection persists
/// immediately through its controller -- there is no draft -- so watching
/// these providers rebuilds only this section, not the whole page.
class AppearanceSection extends ConsumerWidget {
  const AppearanceSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final skin = ref.watch(skinControllerProvider);
    final glassEffects = ref.watch(glassEffectsProvider);
    final mode = ref.watch(themeControllerProvider);
    final readingTheme = ref.watch(readingThemeControllerProvider);
    return SettingsSection(
      title: '外观',
      icon: LucideIcons.palette,
      children: [
        SettingsControlRow(
          title: '皮肤',
          description: '界面皮肤（配色、字体与材质）；四套皮肤共用信息架构，材质、标题字体与圆角随皮肤而定；阅读页配色在下方单独设置',
          child: _SkinSelector(
            skin: skin,
            onSelected: (s) =>
                ref.read(skinControllerProvider.notifier).set(s),
          ),
        ),
        if (skin == AppSkin.glass)
          SettingsSwitchRow(
            title: '玻璃效果',
            description: '透蓝皮肤的实时背景模糊；关闭后保留配色、亮边与阴影，改用近实色磨砂',
            value: glassEffects,
            onChanged: (v) =>
                ref.read(glassEffectsProvider.notifier).set(v),
          ),
        SettingsControlRow(
          title: '明暗',
          description: '界面明暗；页面配色为「跟随亮度」时页面也随之切换',
          child: SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(
                value: ThemeMode.light,
                label: Text('浅色'),
                icon: Icon(LucideIcons.sun, size: 16),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                label: Text('深色'),
                icon: Icon(LucideIcons.moon, size: 16),
              ),
              ButtonSegment(
                value: ThemeMode.system,
                label: Text('跟随系统'),
                icon: Icon(LucideIcons.sunMoon, size: 16),
              ),
            ],
            selected: {mode},
            showSelectedIcon: false,
            onSelectionChanged: (s) =>
                ref.read(themeControllerProvider.notifier).set(s.first),
          ),
        ),
        SettingsControlRow(
          title: '页面配色',
          description: '仅影响 PDF 页面渲染与夜读反色，不影响界面皮肤',
          child: SegmentedButton<ReadingTheme>(
            segments: const [
              ButtonSegment(
                value: ReadingTheme.auto,
                label: Text('跟随亮度'),
                icon: Icon(LucideIcons.sunMoon, size: 16),
              ),
              ButtonSegment(
                value: ReadingTheme.paper,
                label: Text('纸白'),
                icon: Icon(LucideIcons.fileText, size: 16),
              ),
              ButtonSegment(
                value: ReadingTheme.parchment,
                label: Text('羊皮纸'),
                icon: Icon(LucideIcons.bookOpen, size: 16),
              ),
              ButtonSegment(
                value: ReadingTheme.night,
                label: Text('暗夜'),
                icon: Icon(LucideIcons.moon, size: 16),
              ),
            ],
            selected: {readingTheme},
            showSelectedIcon: false,
            onSelectionChanged: (s) => ref
                .read(readingThemeControllerProvider.notifier)
                .set(s.first),
          ),
        ),
      ],
    );
  }
}

/// Four skin choices. Wide layouts keep the single segmented row; narrow
/// layouts (phones, compact windows, large text) wrap into a 2×2 grid so the
/// fourth skin never overflows.
class _SkinSelector extends StatelessWidget {
  const _SkinSelector({required this.skin, required this.onSelected});

  final AppSkin skin;
  final ValueChanged<AppSkin> onSelected;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 480) {
          return SegmentedButton<AppSkin>(
            segments: [
              for (final s in AppSkin.values)
                ButtonSegment(value: s, label: _SkinSegmentLabel(skin: s)),
            ],
            selected: {skin},
            showSelectedIcon: false,
            onSelectionChanged: (s) => onSelected(s.first),
          );
        }
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in AppSkin.values)
              _SkinChoice(
                skin: s,
                selected: s == skin,
                onTap: () => onSelected(s),
              ),
          ],
        );
      },
    );
  }
}

class _SkinChoice extends StatelessWidget {
  const _SkinChoice({
    required this.skin,
    required this.selected,
    required this.onTap,
  });

  final AppSkin skin;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: selected ? scheme.primaryContainer : scheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: selected ? scheme.primary : scheme.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: _SkinSegmentLabel(skin: skin),
        ),
      ),
    );
  }
}

/// A skin segment: its accent swatch dot followed by the skin's display name.
class _SkinSegmentLabel extends StatelessWidget {
  const _SkinSegmentLabel({required this.skin});

  final AppSkin skin;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          key: Key('skin-swatch-${skin.name}'),
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: SkinColors.of(skin, Brightness.light).accent,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(_skinLabel(skin)),
      ],
    );
  }
}

String _skinLabel(AppSkin skin) => switch (skin) {
      AppSkin.editorial => '纸本编辑',
      AppSkin.graphite => '石墨工具',
      AppSkin.warm => '暖纸手账',
      AppSkin.glass => '透蓝',
    };
