import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/layout_breakpoints.dart';
import 'package:rbwa/features/reader/providers/reader_chrome_autohide.dart';
import 'package:rbwa/features/reader/providers/display_calibration.dart';
import 'package:rbwa/features/reader/providers/outline_settings.dart';
import 'package:rbwa/features/settings/widgets/display_calibration_row.dart';
import 'package:rbwa/features/settings/widgets/settings_draft.dart';
import 'package:rbwa/features/settings/widgets/settings_widgets.dart';
import 'package:rbwa/platform/platform_host.dart';

/// 阅读器 section: outline expansion (persisted immediately) and the OCR
/// precision draft (saved with the AI config). setState stays local, so
/// flipping the OCR mode rebuilds only this card.
class ReaderSection extends ConsumerStatefulWidget {
  const ReaderSection({super.key, required this.draft});

  final SettingsDraft draft;

  @override
  ConsumerState<ReaderSection> createState() => _ReaderSectionState();
}

class _ReaderSectionState extends ConsumerState<ReaderSection> {
  SettingsDraft get _draft => widget.draft;

  @override
  void initState() {
    super.initState();
    // Opening the settings page refreshes the current display's automatic
    // metrics. A default, not-yet-initialized controller is a no-op here, so
    // settings tests (and startup) never touch the platform channel.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(displayCalibrationProvider.notifier).refreshIfReady());
    });
  }

  @override
  Widget build(BuildContext context) {
    final tablet = PlatformHost.current.touch &&
        !isCompactWidth(MediaQuery.sizeOf(context).width);
    return SettingsSection(
      title: '阅读器',
      icon: LucideIcons.bookOpenText,
      children: [
        SettingsSwitchRow(
          title: '目录默认全展开',
          description: '打开目录时展开全部子章节；关闭则只显示主章节，需手动展开',
          value: ref.watch(outlineExpandAllProvider),
          onChanged: (v) => ref.read(outlineExpandAllProvider.notifier).set(v),
        ),
        if (tablet)
          SettingsSwitchRow(
            title: '自动隐藏阅读工具栏',
            description: '停止操作约 3 秒后收起标题栏和工具栏，点页面中部重新显示；关闭后保持常显',
            value: ref.watch(readerChromeAutohideProvider),
            onChanged: (v) =>
                ref.read(readerChromeAutohideProvider.notifier).set(v),
          ),
        const DisplayCalibrationRow(),
        SettingsControlRow(
          title: 'OCR 识别精度',
          description: '整页扫描本地离线运行，模型已随应用内置',
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'high_precision',
                label: Text('高精度'),
                icon: Icon(LucideIcons.badgeCheck, size: 16),
              ),
              ButtonSegment(
                value: 'fast',
                label: Text('快速'),
                icon: Icon(LucideIcons.zap, size: 16),
              ),
            ],
            selected: {_draft.ocrMode},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _draft.ocrMode = s.first),
          ),
        ),
      ],
    );
  }
}
