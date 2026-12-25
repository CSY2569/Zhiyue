import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/layout_metrics.dart';
import 'package:rbwa/features/library/models/library_filter.dart';
import 'package:rbwa/features/library/providers/library_providers.dart';

/// File-type filter above the shelf (全部格式 / PDF / 图片).
///
/// The bar is a *type* axis only. The rail owns the library *views*
/// (所有文档 / 最近使用 / 我的收藏 / 文件夹), so the two no longer offer the
/// same five entries -- that duplication also made one tap light up an entry
/// in both places.
///
/// The skin decides the structure: the editorial and graphite skins draw
/// underlined text tabs with one sliding rule, while the warm skin draws
/// pill chips with a solid accent selection. Exactly one item is selected at
/// any time.
class LibraryFilterBar extends ConsumerWidget {
  const LibraryFilterBar({super.key});

  static const _items = [
    (label: '全部格式', type: LibraryType.all),
    (label: 'PDF', type: LibraryType.pdf),
    (label: '图片', type: LibraryType.image),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(libraryFilterProvider);
    final notifier = ref.read(libraryFilterProvider.notifier);
    final theme = Theme.of(context);
    final selected = _items.indexWhere((it) => it.type == filter.type);
    final style = theme.extension<SkinSpec>()?.filterStyle ??
        SkinFilterStyle.underlineTabs;
    return switch (style) {
      SkinFilterStyle.underlineTabs =>
        _underlineTabs(theme, selected, notifier.setType),
      SkinFilterStyle.pillChips =>
        _pillChips(theme, selected, notifier.setType),
    };
  }

  /// Underlined tabs (editorial and graphite): plain labels over a single
  /// sliding accent rule. The previous implementation gave every item its own
  /// animated pill; while the fade ran, the outgoing and incoming pills were
  /// both visibly tinted. One indicator keeps exactly one entry lit.
  Widget _underlineTabs(
    ThemeData theme,
    int selected,
    ValueChanged<LibraryType> onSelected,
  ) {
    final scheme = theme.colorScheme;
    final selectedType = selected >= 0 ? _items[selected].type : null;
    return SizedBox(
      key: const Key('filter-tab'),
      height: 44,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final slot = constraints.maxWidth / _items.length;
          return Stack(
            children: [
              Row(
                children: [
                  for (final item in _items)
                    Expanded(
                      child: GestureDetector(
                        key: Key('filter-tab-${item.type.name}'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onSelected(item.type),
                        child: Center(
                          child: Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: item.type == selectedType
                                  ? scheme.onSurface
                                  : scheme.onSurfaceVariant,
                              fontWeight: item.type == selectedType
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (selected >= 0)
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  left: selected * slot,
                  bottom: 0,
                  width: slot,
                  height: 2,
                  child: Center(
                    child: Container(
                      key: const Key('filter-tab-indicator'),
                      width: 28,
                      height: 2,
                      color: scheme.primary,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// Pill chips (warm): a solid accent pill for the selection and a soft
  /// accent container for the rest.
  Widget _pillChips(
    ThemeData theme,
    int selected,
    ValueChanged<LibraryType> onSelected,
  ) {
    final scheme = theme.colorScheme;
    return SizedBox(
      key: const Key('filter-chip'),
      height: 44,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (var i = 0; i < _items.length; i++) ...[
            if (i > 0) const SizedBox(width: Golden.s8),
            Material(
              key: Key('filter-chip-${_items[i].type.name}'),
              color: i == selected
                  ? scheme.primary
                  : scheme.primaryContainer,
              borderRadius: BorderRadius.circular(999),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => onSelected(_items[i].type),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Golden.s13,
                    vertical: Golden.s8,
                  ),
                  child: Text(
                    _items[i].label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: i == selected
                          ? scheme.onPrimary
                          : scheme.onPrimaryContainer,
                      fontWeight:
                          i == selected ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Row of the filter bar plus the result count, used by the shelf header.
class LibraryFilterHeader extends StatelessWidget {
  const LibraryFilterHeader({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Golden.s21,
        Golden.s13,
        Golden.s21,
        Golden.s8,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Expanded(child: LibraryFilterBar()),
          const SizedBox(width: Golden.s13),
          Text(
            '$count 本',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
