import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/widgets/app_overlay.dart';
import 'package:rbwa/features/reader/providers/viewer_provider.dart';

/// Shared zoom sheet for the tablet reader's tappable zoom percentage.
///
/// Phones keep their Android-only 「更多 → 缩放」 sheet; the desktop toolbar
/// keeps its non-tappable percentage and +/- buttons.
Future<void> showReaderZoomSheet(BuildContext context) async {
  await showAppSheet<void>(
    context,
    title: '缩放',
    children: [
      Consumer(
        builder: (context, ref, _) {
          final zoom = ref.watch(viewerProvider.select((s) => s.zoom));
          final notifier = ref.read(viewerProvider.notifier);
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 21),
            child: Row(
              children: [
                IconButton(
                  tooltip: '缩小',
                  icon: const Icon(LucideIcons.zoomOut, size: 20),
                  onPressed: notifier.zoomOut,
                ),
                Expanded(
                  child: Slider(
                    value: zoom.clamp(0.3, 4.0),
                    min: 0.3,
                    max: 4.0,
                    divisions: 37,
                    label: '${(zoom * 100).round()}%',
                    onChanged: notifier.setZoom,
                  ),
                ),
                IconButton(
                  tooltip: '放大',
                  icon: const Icon(LucideIcons.zoomIn, size: 20),
                  onPressed: notifier.zoomIn,
                ),
                IconButton(
                  tooltip: '恢复到 100%（实际大小）',
                  icon: const Icon(LucideIcons.rotateCcw, size: 20),
                  onPressed: notifier.resetZoom,
                ),
              ],
            ),
          );
        },
      ),
    ],
  );
}
