import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/layout_metrics.dart';
import 'package:rbwa/core/widgets/app_overlay.dart';
import 'package:rbwa/features/annotation/annotation_icons.dart';
import 'package:rbwa/features/annotation/providers/annotation_provider.dart';
import 'package:rbwa/features/annotation/providers/selection_provider.dart';
import 'package:rbwa/src/rust/models/annotation.dart';

/// Note popup: tapping a mark opens this editor to view / edit / delete the
/// note attached to it (FEATURES 4.4.2). Draggable (FEATURES 8.4), Esc
/// closes.
///
/// Rendered inside an OverlayPortal; returns [SizedBox.shrink] when closed.
class NotePopup extends ConsumerStatefulWidget {
  const NotePopup({super.key});

  @override
  ConsumerState<NotePopup> createState() => _NotePopupState();
}

class _NotePopupState extends ConsumerState<NotePopup> {
  final _controller = TextEditingController();
  Offset? _dragPos;
  int? _syncedId; // annotation whose content is in the editor

  static const Size _size = Size(340, 300);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Load the annotation's content into the editor whenever the popup starts
  /// showing a DIFFERENT note. Tracking the id (not a one-shot bool) matters:
  /// tapping another mark while the popup is open only swaps `noteTargetId`,
  /// so the same element is reused -- a latched flag left the previous note's
  /// text in the editor and 保存 then overwrote the new mark's note with it.
  void _syncContent(TextAnnotation? ann) {
    if (ann == null || ann.id == _syncedId) return;
    _syncedId = ann.id;
    _controller.text = ann.content ?? '';
  }

  Future<void> _save(int id) async {
    final content = _controller.text.trim();
    final ok = await ref
        .read(annotationProvider.notifier)
        .updateContent(id, content.isEmpty ? null : content);
    if (!mounted) return;
    ref.read(selectionProvider.notifier).closeNote();
    if (!ok) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('保存失败')));
    }
  }

  Future<void> _delete(int id) async {
    final ok = await ref.read(annotationProvider.notifier).delete(id);
    if (!mounted) return;
    ref.read(selectionProvider.notifier).closeNote();
    if (!ok) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('删除失败')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = ref.watch(selectionProvider.select((s) => s.noteTargetId));
    if (id == null) return const SizedBox.shrink();

    final ann = ref.watch(
      annotationProvider.select(
        (a) => a.valueOrNull?.where((x) => x.id == id).firstOrNull,
      ),
    );
    if (ann == null) return const SizedBox.shrink(); // already deleted
    _syncContent(ann);

    final screen = MediaQuery.sizeOf(context);
    final pos =
        _dragPos ??
        Offset(
          screen.width / 2 - _size.width / 2,
          screen.height / 2 - _size.height / 2 - 40,
        );
    final theme = Theme.of(context);
    final spec = theme.extension<SkinSpec>();
    final radius = BorderRadius.circular(
      spec?.radiusMedium ?? Golden.radiusMedium,
    );
    final shadow = spec?.panelShadow ?? Golden.panelShadow(theme.brightness);

    return Positioned(
      left: pos.dx,
      top: pos.dy,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onPanUpdate: (d) => setState(
          () => _dragPos = Offset(pos.dx + d.delta.dx, pos.dy + d.delta.dy),
        ),
        child: Container(
          key: const Key('note-popup-surface'),
          decoration: BoxDecoration(
            color: appOverlayColor(context),
            borderRadius: radius,
            border: Border.all(color: appOverlayBorder(context)),
            boxShadow: shadow,
          ),
          child: Material(
            type: MaterialType.transparency,
            clipBehavior: Clip.antiAlias,
            borderRadius: radius,
            child: SizedBox(
              width: _size.width,
              height: _size.height,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          textAnnotationIcon(ann.kind),
                          size: 20,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '第 ${ann.page + 1} 页 · 笔记',
                          style: theme.textTheme.titleSmall,
                        ),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(LucideIcons.x, size: 20),
                          visualDensity: VisualDensity.compact,
                          tooltip: '关闭',
                          onPressed: () =>
                              ref.read(selectionProvider.notifier).closeNote(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ann.text ?? '(无选区文本)',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        autofocus: true,
                        maxLines: null,
                        decoration: const InputDecoration(
                          isDense: true,
                          hintText: '编辑笔记…',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton.icon(
                          onPressed: () => _delete(ann.id),
                          icon: const Icon(LucideIcons.trash2, size: 20),
                          label: const Text('删除'),
                          style: TextButton.styleFrom(
                            foregroundColor: theme.colorScheme.error,
                          ),
                        ),
                        const Spacer(),
                        FilledButton(
                          onPressed: () => _save(ann.id),
                          child: const Text('保存'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
