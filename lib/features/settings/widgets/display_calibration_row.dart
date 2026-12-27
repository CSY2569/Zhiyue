import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:window_manager/window_manager.dart';

import 'package:rbwa/features/reader/providers/display_calibration.dart';
import 'package:rbwa/features/settings/widgets/display_calibration_page.dart';
import 'package:rbwa/features/settings/widgets/settings_widgets.dart';

/// The status line shown in the settings row for [state].
///
/// While calibration is still loading it says so; once ready it names the
/// current monitor and mode (auto/manual) with the effective PPI, or explains
/// that the physical dimensions are unknown and the 96 PPI fallback is used.
String calibrationStatusLabel(DisplayCalibrationState state) {
  if (!state.ready) return '正在检测当前屏幕…';
  if (!state.autoAvailable && !state.manualOverride) {
    return '未识别物理尺寸 · 按 ${kFallbackLogicalPpi.round()} PPI 估算';
  }
  final label = state.monitorLabel?.trim();
  final monitor = label == null || label.isEmpty || label == 'unknown'
      ? '当前屏幕'
      : label;
  final mode = state.manualOverride ? '手动' : '自动';
  return '$monitor · $mode ≈${state.lppi.round()} PPI';
}

/// Settings row for the physical-size calibration entry point.
class DisplayCalibrationRow extends ConsumerWidget {
  const DisplayCalibrationRow({super.key});

  Future<void> _open(BuildContext context) async {
    final navigator = Navigator.of(context);
    bool? wasFullScreen;
    try {
      wasFullScreen = await windowManager.isFullScreen();
    } catch (_) {
      // window_manager may not be available (tests, unsupported platforms);
      // the page still opens, just without the full-screen view.
    }
    if (wasFullScreen != null) {
      try {
        await windowManager.setFullScreen(true);
      } catch (_) {
        // Ignore: the calibration page remains usable in the normal window.
      }
    }
    try {
      if (!context.mounted) return;
      await navigator.push(
        MaterialPageRoute<void>(builder: (_) => const DisplayCalibrationPage()),
      );
    } finally {
      if (wasFullScreen != null) {
        try {
          await windowManager.setFullScreen(wasFullScreen);
        } catch (_) {
          // Best effort: never let a window-manager failure bubble up.
        }
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final state = ref.watch(displayCalibrationProvider);
    return SettingsControlRow(
      title: '实际大小校准',
      description: '100% 按当前屏幕显示实际纸张大小（A4 约 210×297 mm）',
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            calibrationStatusLabel(state),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          OutlinedButton.icon(
            key: const Key('calibration-open'),
            onPressed: state.ready ? () => _open(context) : null,
            icon: const Icon(LucideIcons.ruler, size: 16),
            label: const Text('校准…'),
          ),
        ],
      ),
    );
  }
}
