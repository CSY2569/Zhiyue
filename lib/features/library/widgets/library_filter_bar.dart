import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:rbwa/features/library/models/library_filter.dart';
import 'package:rbwa/features/library/providers/library_providers.dart';

/// File-type filter above the shelf (全部格式 / PDF / 图片).
///
/// The bar is a *type* axis only. The rail owns the library *views*
/// (所有文档 / 最近使用 / 我的收藏 / 分类), so the two no longer offer the same
/// entries -- that duplication also made one tap light up an entry in both
/// places.
///
/// Every skin uses the same Material [SegmentedButton]; the shared
/// [SegmentedButtonThemeData] supplies the 36px height, 10px radius, hairline
/// and accentContainer selection. Exactly one item is selected at any time.
class LibraryFilterBar extends ConsumerWidget {
  const LibraryFilterBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(libraryFilterProvider);
    final notifier = ref.read(libraryFilterProvider.notifier);
    return SegmentedButton<LibraryType>(
      key: const Key('library-format-filter'),
      segments: const [
        ButtonSegment(value: LibraryType.all, label: Text('全部格式')),
        ButtonSegment(value: LibraryType.pdf, label: Text('PDF')),
        ButtonSegment(value: LibraryType.image, label: Text('图片')),
      ],
      selected: {filter.type},
      showSelectedIcon: false,
      onSelectionChanged: (s) => notifier.setType(s.first),
    );
  }
}
