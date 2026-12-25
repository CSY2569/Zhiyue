import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/theme/reading_theme.dart';
import 'package:rbwa/core/theme/reading_theme_controller.dart';
import 'package:rbwa/features/settings/widgets/settings_widgets.dart';

/// 外观 section: the app-wide reading theme picker. Holds no draft -- the
/// selection persists immediately through [readingThemeControllerProvider],
/// so watching it here rebuilds only this section, not the whole page.
class AppearanceSection extends ConsumerWidget {
  const AppearanceSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final readingTheme = ref.watch(readingThemeControllerProvider);
    return SettingsSection(
      title: '外观',
      icon: LucideIcons.palette,
      children: [
        SettingsControlRow(
          title: '主题',
          description: '应用整体界面与阅读页配色；「跟随亮度」随系统亮暗自动切换（亮→纸白、暗→暗夜）',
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