import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/theme/app_skin.dart';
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
    final mode = ref.watch(themeControllerProvider);
    final readingTheme = ref.watch(readingThemeControllerProvider);
    return SettingsSection(
      title: '外观',
      icon: LucideIcons.palette,
      children: [
        SettingsControlRow(
          title: '皮肤',
          description: '界面皮肤（配色、字体与组件风格）；阅读页配色在下方单独设置',
          child: SegmentedButton<AppSkin>(
            segments: const [
              ButtonSegment(
                value: AppSkin.editorial,
                label: _SkinSegmentLabel(skin: AppSkin.editorial),
              ),
              ButtonSegment(
                value: AppSkin.graphite,
                label: _SkinSegmentLabel(skin: AppSkin.graphite),
              ),
              ButtonSegment(
                value: AppSkin.warm,
                label: _SkinSegmentLabel(skin: AppSkin.warm),
              ),
            ],
            selected: {skin},
            showSelectedIcon: false,
            onSelectionChanged: (s) =>
                ref.read(skinControllerProvider.notifier).set(s.first),
          ),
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
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: _skinDotColor(skin),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(_skinLabel(skin)),
      ],
    );
  }
}

/// Accent swatch shown next to each skin in the picker.
Color _skinDotColor(AppSkin skin) => switch (skin) {
      AppSkin.editorial => const Color(0xFFB23A2E),
      AppSkin.graphite => const Color(0xFFE0A458),
      AppSkin.warm => const Color(0xFFC2673F),
    };

String _skinLabel(AppSkin skin) => switch (skin) {
      AppSkin.editorial => '纸本编辑',
      AppSkin.graphite => '石墨工具',
      AppSkin.warm => '暖纸手账',
    };
