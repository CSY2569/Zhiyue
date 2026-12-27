import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/widgets/confirm_dialog.dart';
import 'package:rbwa/core/widgets/empty_state.dart';
import 'package:rbwa/features/annotation/annotation_icons.dart';
import 'package:rbwa/features/annotation/export_actions.dart';
import 'package:rbwa/features/annotation/models/image_mark.dart';
import 'package:rbwa/features/annotation/providers/annotation_provider.dart';
import 'package:rbwa/features/annotation/providers/image_mark_provider.dart';
import 'package:rbwa/features/reader/providers/panel_layout.dart';
import 'package:rbwa/src/rust/models/annotation.dart';

/// Unified annotations sidebar (FEATURES 3.4.3 / 4.5.1 / 5.5): text-layer
/// marks and image-layer marks (brush / shape / sticky / stamp) listed
/// together, grouped by page, tap to jump, per-item delete, per-type
/// visibility filters for image marks, clear-all, and the export bar
/// (Markdown / JSON / merged image).
class NotesRail extends ConsumerWidget {
  const NotesRail({super.key, this.onJump});

  /// Jump callback receiving a 0-indexed page.
  final void Function(int page)? onJump;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The merged, page-sorted list is derived (and sorted) once per source
    // or filter change, not on every build. The raw-list watches select
    // only the emptiness bit, so edits that keep the lists non-empty do not
    // rebuild the rail shell for the placeholder / clear-bar decisions.
    final entries = ref.watch(_railEntriesProvider);
    final hasAnns = ref.watch(
      annotationProvider.select(
        (s) => (s.valueOrNull ?? const <TextAnnotation>[]).isNotEmpty,
      ),
    );
    final hasMarks = ref.watch(
      imageMarkProvider.select(
        (s) => (s.valueOrNull ?? const <ImageMark>[]).isNotEmpty,
      ),
    );
    final empty = !hasAnns && !hasMarks;
    final width = ref.watch(
      panelLayoutProvider.select((p) => p.annotationsWidth),
    );

    return SizedBox(
      width: width,
      child: Material(
        color: Theme.of(context).extension<SkinSpec>()?.glass != null
            ? Colors.transparent
            : Theme.of(context).colorScheme.surfaceContainerLow,
        child: Column(
          children: [
            const _FilterBar(),
            Expanded(
              child: empty
                  ? const _EmptyHint()
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: entries.length,
                      itemBuilder: (context, index) {
                        final e = entries[index];
                        return e.ann != null
                            ? _AnnotationTile(ann: e.ann!, onJump: onJump)
                            : _MarkTile(mark: e.mark!, onJump: onJump);
                      },
                    ),
            ),
            if (hasMarks) const _ClearMarksBar(),
            const _ExportBar(),
          ],
        ),
      ),
    );
  }
}

/// One row of the merged rail: either a text annotation or an image mark,
/// carrying its page for ordering (each tile jumps there on tap).
typedef _RailEntry = ({int page, TextAnnotation? ann, ImageMark? mark});

/// Derived flat list of every visible mark / annotation, in page order (no
/// page grouping). Riverpod memoizes it: the merge + sort run once per
/// source-list or visibility change instead of on every rail build, and
/// the source watches select only the list reference.
final _railEntriesProvider = Provider<List<_RailEntry>>((ref) {
  final anns =
      ref.watch(annotationProvider.select((s) => s.valueOrNull)) ??
          const <TextAnnotation>[];
  final marks =
      ref.watch(imageMarkProvider.select((s) => s.valueOrNull)) ??
          const <ImageMark>[];
  final annVisible = ref.watch(annotationTypeFilterProvider);
  final markVisible = ref.watch(markVisibilityProvider);
  final entries = <_RailEntry>[
    for (final ann in anns)
      if (annVisible.contains(ann.kind))
        (page: ann.page, ann: ann, mark: null),
    for (final m in marks)
      if (markVisible.contains(m.kind)) (page: m.page, ann: null, mark: m),
  ];
  entries.sort((a, b) => a.page.compareTo(b.page));
  return entries;
});

/// Per-kind visibility bar: one fixed row of icon toggles covering the
/// text-annotation kinds (高亮 / 下划线 / 删除线 / 笔记) and image-mark kinds
/// (画笔 / 形状 / 便签 / 图章). Toggling only changes the color -- the box
/// size stays constant. Only enabled kinds show in the flat list below.
class _FilterBar extends ConsumerWidget {
  const _FilterBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watched here (not passed down from the rail) so a filter toggle
    // rebuilds this bar and the derived list, not the whole rail shell.
    final annVisibility = ref.watch(annotationTypeFilterProvider);
    final markVisibility = ref.watch(markVisibilityProvider);
    final theme = Theme.of(context);
    final spec = theme.extension<SkinSpec>();
    final primary = theme.colorScheme.primary;
    final idle = theme.colorScheme.onSurfaceVariant;
    final radius = BorderRadius.circular(spec?.radiusMedium ?? 6);

    Widget toggle({
      required IconData icon,
      required String tooltip,
      required bool selected,
      required VoidCallback onTap,
    }) {
      return Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            key: const Key('notes-rail-toggle'),
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              // Constant size: selection is conveyed by color only.
              color: selected ? primary.withValues(alpha: 0.15) : null,
              borderRadius: radius,
              border: Border.all(
                color: selected ? primary : theme.colorScheme.outlineVariant,
              ),
            ),
            child: Icon(icon, size: 16, color: selected ? primary : idle),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Text-annotation kinds.
          toggle(
            icon: textAnnotationIcon(TextAnnotationKind.highlight),
            tooltip: '高亮',
            selected: annVisibility.contains(TextAnnotationKind.highlight),
            onTap: () => ref
                .read(annotationTypeFilterProvider.notifier)
                .toggle(TextAnnotationKind.highlight),
          ),
          toggle(
            icon: textAnnotationIcon(TextAnnotationKind.underline),
            tooltip: '下划线',
            selected: annVisibility.contains(TextAnnotationKind.underline),
            onTap: () => ref
                .read(annotationTypeFilterProvider.notifier)
                .toggle(TextAnnotationKind.underline),
          ),
          toggle(
            icon: textAnnotationIcon(TextAnnotationKind.strikethrough),
            tooltip: '删除线',
            selected: annVisibility.contains(TextAnnotationKind.strikethrough),
            onTap: () => ref
                .read(annotationTypeFilterProvider.notifier)
                .toggle(TextAnnotationKind.strikethrough),
          ),
          toggle(
            icon: textAnnotationIcon(TextAnnotationKind.note),
            tooltip: '笔记',
            selected: annVisibility.contains(TextAnnotationKind.note),
            onTap: () => ref
                .read(annotationTypeFilterProvider.notifier)
                .toggle(TextAnnotationKind.note),
          ),
          // Image-mark kinds.
          for (final kind in ImageMarkKind.values)
            toggle(
              icon: switch (kind) {
                ImageMarkKind.brush => LucideIcons.brush,
                ImageMarkKind.shape => LucideIcons.squareDashed,
                ImageMarkKind.sticky => LucideIcons.stickyNote,
                ImageMarkKind.stamp => LucideIcons.image,
              },
              tooltip: switch (kind) {
                ImageMarkKind.brush => '画笔',
                ImageMarkKind.shape => '形状',
                ImageMarkKind.sticky => '便签',
                ImageMarkKind.stamp => '图章',
              },
              selected: markVisibility.contains(kind),
              onTap: () =>
                  ref.read(markVisibilityProvider.notifier).toggle(kind),
            ),
        ],
      ),
    );
  }
}

/// One text annotation row: kind icon + selected text (+ note preview), tap
/// to jump to the page, swipe-to-delete (FEATURES 4.5.1).
class _AnnotationTile extends ConsumerWidget {
  const _AnnotationTile({required this.ann, this.onJump});

  final TextAnnotation ann;
  final void Function(int page)? onJump;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final spec = theme.extension<SkinSpec>();
    return Dismissible(
      key: ValueKey('ann-${ann.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        color: theme.colorScheme.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        child: Icon(
          LucideIcons.trash2,
          color: theme.colorScheme.onErrorContainer,
        ),
      ),
      onDismissed: (_) => ref.read(annotationProvider.notifier).delete(ann.id),
      child: InkWell(
        onTap: onJump == null ? null : () => onJump!(ann.page),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                textAnnotationIcon(ann.kind),
                size: 16,
                color: theme.colorScheme.primary,
              ),
              // Marks made on the 对照 view's translated pane look identical
              // to original ones otherwise: give them a pane badge.
              if (AnnotationPane.fromSource(ann.source) ==
                  AnnotationPane.translated) ...[
                const SizedBox(width: 4),
                Container(
                  key: const Key('notes-pane-badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.secondaryContainer,
                    borderRadius:
                        BorderRadius.circular(spec?.radiusMedium ?? 6),
                  ),
                  child: Text(
                    '译',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ann.text ?? '(无选区文本)',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                    if (ann.content != null && ann.content!.isNotEmpty)
                      Text(
                        ann.content!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(LucideIcons.trash2, size: 20),
                visualDensity: VisualDensity.compact,
                tooltip: '删除标注',
                onPressed: () =>
                    ref.read(annotationProvider.notifier).delete(ann.id),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One image-layer mark row: kind icon + summary, tap to jump, delete
/// button (FEATURES 5.5).
class _MarkTile extends ConsumerWidget {
  const _MarkTile({required this.mark, this.onJump});

  final ImageMark mark;
  final void Function(int page)? onJump;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final label = switch (mark.kind) {
      ImageMarkKind.brush => '画笔（${mark.brushPoints.length} 点）',
      ImageMarkKind.shape =>
        '形状：${switch (mark.shapeType) {
          'ellipse' => '椭圆',
          'arrow' => '箭头',
          _ => '矩形',
        }}',
      ImageMarkKind.sticky => mark.stickyText ?? '便签',
      ImageMarkKind.stamp => mark.stampFile?.split('/').last ?? '图章',
    };
    return InkWell(
      onTap: onJump == null ? null : () => onJump!(mark.page),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Icon(
              switch (mark.kind) {
                ImageMarkKind.brush => LucideIcons.brush,
                ImageMarkKind.shape => LucideIcons.squareDashed,
                ImageMarkKind.sticky => LucideIcons.stickyNote,
                ImageMarkKind.stamp => LucideIcons.image,
              },
              size: 16,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ),
            IconButton(
              icon: const Icon(LucideIcons.x, size: 16),
              tooltip: '删除标记',
              visualDensity: VisualDensity.compact,
              onPressed: () =>
                  ref.read(imageMarkProvider.notifier).delete(mark.id),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint();

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: LucideIcons.penLine,
      iconSize: 48,
      title: '暂无标注',
      titleStyle: Theme.of(context).textTheme.titleSmall,
      message: '在页面中拖选文字添加标注，\n或使用工具栏的批注工具（画笔 / 形状 / 便签 / 图章）',
    );
  }
}

/// Clear-all for image-layer marks (FEATURES 5.5: 整体清空).
class _ClearMarksBar extends ConsumerWidget {
  const _ClearMarksBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
      child: TextButton.icon(
        onPressed: () async {
          // 二次确认：清空不可撤销（FEATURES 5.5 整体清空）。
          final ok = await showConfirmDialog(
            context,
            title: '清空全部标记？',
            content: '将删除本书所有的画笔、形状、便签与图章标记，此操作不可撤销。',
            confirmLabel: '清空',
            confirmStyle: ConfirmButtonStyle.filled,
          );
          if (ok) {
            await ref.read(imageMarkProvider.notifier).clearAll();
          }
        },
        icon: const Icon(LucideIcons.broom, size: 16),
        label: const Text('清空全部标记'),
      ),
    );
  }
}

/// Bottom export bar: Markdown / JSON export buttons (FEATURES 4.5.2/4.5.3)
/// plus the merged-image export (5.6: page bitmap + marks -> PNG).
class _ExportBar extends ConsumerWidget {
  const _ExportBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () =>
                      exportAnnotations(context, ref, format: 'markdown'),
                  icon: const Icon(LucideIcons.fileText, size: 16),
                  label: const Text('Markdown', style: TextStyle(fontSize: 12)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () =>
                      exportAnnotations(context, ref, format: 'json'),
                  icon: const Icon(LucideIcons.braces, size: 16),
                  label: const Text('JSON', style: TextStyle(fontSize: 12)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => exportMergedImage(context, ref),
              icon: const Icon(LucideIcons.image, size: 16),
              label: const Text('导出拼合图片（含批注）'),
            ),
          ),
        ],
      ),
    );
  }
}
