import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:go_router/go_router.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/layout_metrics.dart';
import 'package:rbwa/core/theme/theme_controller.dart';
import 'package:rbwa/core/widgets/app_overlay.dart';
import 'package:rbwa/core/widgets/loading_state.dart';
import 'package:rbwa/features/library/models/library_filter.dart';
import 'package:rbwa/core/widgets/confirm_dialog.dart';
import 'package:rbwa/features/library/providers/library_providers.dart';
import 'package:rbwa/features/library/widgets/category_edit_dialog.dart';
import 'package:rbwa/src/rust/models/book.dart';

/// Left navigation rail (FEATURES 2.7 / 2.8).
///
/// Mirrors the reference design's organisation: a three-way segmented switch
/// at the top (导航 / 文件夹 / 标签) that swaps which *kind* of entry the list
/// below shows, then a flat list of entries. Every skin uses the same rows.
///
///  * **导航** -- the system views (所有文档 / 最近使用 / 我的收藏) plus a
///    「分类」 section listing the user categories.
///  * **文件夹** -- user categories; each is a drop target for a dragged book
///    and offers rename / delete on long-press.
///  * **标签** -- reserved: the schema has categories, not tags, so this tab
///    explains that instead of pretending to work.
///
/// The AI conversation and full-text search entries live in the title row, so
/// they are no longer repeated here.
class CategoryRail extends ConsumerStatefulWidget {
  const CategoryRail({super.key, this.width = Golden.railDefaultWidth});

  final double width;

  @override
  ConsumerState<CategoryRail> createState() => _CategoryRailState();
}

enum _RailTab { nav, folders, tags }

class _CategoryRailState extends ConsumerState<CategoryRail> {
  _RailTab _tab = _RailTab.nav;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Golden.s13,
              Golden.s13,
              Golden.s13,
              Golden.s8,
            ),
            child: SegmentedButton<_RailTab>(
              expandedInsets: EdgeInsets.zero,
              // The narrow rail cannot afford the theme's 14px segment
              // padding: 文件夹 would wrap and push the switch past 36. Keep
              // the shared height / radius / colours, only tighten padding.
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
              segments: const [
                ButtonSegment(value: _RailTab.nav, label: Text('导航')),
                ButtonSegment(value: _RailTab.folders, label: Text('文件夹')),
                ButtonSegment(value: _RailTab.tags, label: Text('标签')),
              ],
              selected: {_tab},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _tab = s.first),
            ),
          ),
          Expanded(
            child: switch (_tab) {
              _RailTab.nav => const _NavList(),
              _RailTab.folders => const _FolderList(),
              _RailTab.tags => const _TagsPlaceholder(),
            },
          ),
          const _RailFooter(),
        ],
      ),
    );
  }
}

/// Fixed footer of the rail: the global settings entry and the brightness
/// switch (the page header no longer carries them).
class _RailFooter extends ConsumerWidget {
  const _RailFooter();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final spec = theme.extension<SkinSpec>();
    final glass = spec?.glass;
    return Container(
      decoration: BoxDecoration(
        color: glass == null ? scheme.surfaceContainerLow : Colors.transparent,
        border: Border(
          top: BorderSide(
            color: glass?.shellBorder ?? spec?.hairline ?? scheme.outlineVariant,
          ),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
      child: Row(
        children: [
          Expanded(
            child: _RailFooterButton(
              icon: LucideIcons.settings,
              label: '设置',
              onTap: () {
                Scaffold.maybeOf(context)?.closeDrawer();
                context.push('/settings');
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _RailFooterButton(
              icon: LucideIcons.sunMoon,
              label: '明暗',
              onTap: () {
                final mode = ref.read(themeControllerProvider);
                final platform = MediaQuery.platformBrightnessOf(context);
                final effective = mode == ThemeMode.system
                    ? platform
                    : (mode == ThemeMode.dark
                        ? Brightness.dark
                        : Brightness.light);
                ref
                    .read(themeControllerProvider.notifier)
                    .set(toggledThemeMode(mode, effective));
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// One compact footer action: 38 high, 10 radius, 18px icon + label.
class _RailFooterButton extends StatelessWidget {
  const _RailFooterButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    final radius = BorderRadius.circular(
      theme.extension<SkinSpec>()?.radiusMedium ?? 10,
    );
    return Material(
      color: Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: SizedBox(
          height: 38,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// System views + the user categories.
class _NavList extends ConsumerWidget {
  const _NavList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(libraryFilterProvider);
    final cats = ref.watch(categoriesProvider).valueOrNull ?? const <Category>[];
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Golden.s8,
        Golden.s4,
        Golden.s8,
        Golden.s21,
      ),
      children: [
        _RailRow(
          label: '所有文档',
          selected: filter.view == LibraryView.all,
          onTap: () => ref.read(libraryFilterProvider.notifier).showAll(),
        ),
        _RailRow(
          label: '最近使用',
          selected: filter.view == LibraryView.recent,
          onTap: () => ref.read(libraryFilterProvider.notifier).showRecent(),
        ),
        _RailRow(
          label: '我的收藏',
          selected: filter.view == LibraryView.favorite,
          onTap: () => ref.read(libraryFilterProvider.notifier).showFavorites(),
        ),
        if (cats.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Golden.s13,
              vertical: Golden.s8,
            ),
            child: Divider(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Golden.s13,
              0,
              Golden.s13,
              Golden.s4,
            ),
            child: Text(
              '分类',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          for (final c in cats)
            _FolderTile(
              category: c,
              selected: filter.view == LibraryView.category &&
                  filter.categoryId == c.id,
              onTap: () =>
                  ref.read(libraryFilterProvider.notifier).setCategory(c.id),
              onRename: () => renameCategory(context, ref, c),
              onDelete: () => confirmDeleteCategory(context, ref, c),
            ),
        ],
      ],
    );
  }
}

/// User categories (folders): drag target + long-press actions.
class _FolderList extends ConsumerWidget {
  const _FolderList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(libraryFilterProvider);
    final catsAsync = ref.watch(categoriesProvider);
    final scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Golden.s8,
        Golden.s4,
        Golden.s8,
        Golden.s21,
      ),
      children: [
        catsAsync.when(
          data: (cats) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (cats.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Golden.s13,
                    Golden.s8,
                    Golden.s13,
                    Golden.s8,
                  ),
                  child: Text(
                    '还没有文件夹。\n新建一个，然后把书拖进去。',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.5,
                        ),
                  ),
                ),
              for (final c in cats)
                _FolderTile(
                  category: c,
                  selected: filter.view == LibraryView.category &&
                      filter.categoryId == c.id,
                  onTap: () =>
                      ref.read(libraryFilterProvider.notifier).setCategory(c.id),
                  onRename: () => renameCategory(context, ref, c),
                  onDelete: () => confirmDeleteCategory(context, ref, c),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Golden.s8,
                  Golden.s13,
                  Golden.s8,
                  Golden.s8,
                ),
                child: OutlinedButton.icon(
                  icon: const Icon(LucideIcons.folderPlus, size: 20),
                  label: const Text('新建文件夹'),
                  onPressed: () => createCategory(context, ref),
                ),
              ),
            ],
          ),
          loading: () => const Padding(
            padding: EdgeInsets.all(Golden.s21),
            child: Center(child: InlineSpinner(size: 16)),
          ),
          error: (_, _) => const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _TagsPlaceholder extends StatelessWidget {
  const _TagsPlaceholder();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(Golden.s13),
      children: [
        Text(
          '标签',
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: Golden.s8),
        Text(
          '暂未支持多标签。目前请用「文件夹」整理书籍：一本书可以属于一个文件夹。',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}

Future<void> createCategory(BuildContext context, WidgetRef ref) async {
  final name = await showCategoryEditDialog(context, title: '新建文件夹');
  if (name == null || name.trim().isEmpty) return;
  final created =
      await ref.read(categoriesProvider.notifier).create(name.trim());
  if (!context.mounted) return;
  if (created == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('名称已存在')),
    );
  }
}

Future<void> renameCategory(
  BuildContext context,
  WidgetRef ref,
  Category c,
) async {
  final name = await showCategoryEditDialog(
    context,
    title: '重命名文件夹',
    initial: c.name,
  );
  if (name == null || name.trim().isEmpty || name.trim() == c.name) return;
  await ref.read(categoriesProvider.notifier).rename(c.id, name.trim());
}

Future<void> confirmDeleteCategory(
  BuildContext context,
  WidgetRef ref,
  Category c,
) async {
  final ok = await showConfirmDialog(
    context,
    title: '删除文件夹',
    content: '删除「${c.name}」？其中的书会回到未分类，不会被删除。',
    confirmStyle: ConfirmButtonStyle.plain,
  );
  if (ok) {
    await ref.read(categoriesProvider.notifier).delete(c.id);
  }
}

/// One text-only rail row, shared by system views and categories on every
/// skin: 36 high, small radius corners, a 3px × 18px accent bar on the
/// selected row, and onPrimaryContainer text. No icons and no full-row accent
/// fill.
class _RailRow extends StatelessWidget {
  const _RailRow({
    required this.label,
    required this.selected,
    required this.onTap,
    this.onLongPress,
    this.hovering = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// A folder drop target may tint its row while a book is dragged over it.
  final bool hovering;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final radius = BorderRadius.circular(
      theme.extension<SkinSpec>()?.radiusSmall ?? 6,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Material(
        color: hovering
            ? scheme.primaryContainer.withValues(alpha: 0.35)
            : Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          onLongPress: onLongPress,
          child: SizedBox(
            height: 36,
            child: Row(
              children: [
                Container(
                  key: selected ? const Key('rail-active-bar') : null,
                  width: 3,
                  height: 18,
                  color: selected ? scheme.primary : Colors.transparent,
                ),
                const SizedBox(width: Golden.s13),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: selected
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A folder row: drag target, long-press to rename / delete.
class _FolderTile extends ConsumerWidget {
  const _FolderTile({
    required this.category,
    required this.selected,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
  });

  final Category category;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DragTarget<Book>(
      onAcceptWithDetails: (details) {
        ref
            .read(libraryBooksProvider.notifier)
            .assignCategory(details.data.id, category.id);
      },
      builder: (context, candidate, rejected) {
        return _RailRow(
          label: category.name,
          selected: selected,
          hovering: candidate.isNotEmpty,
          onTap: onTap,
          onLongPress: () => _actions(context),
        );
      },
    );
  }

  void _actions(BuildContext context) {
    showAppSheet<void>(
      context,
      title: category.name,
      children: [
        AppSheetItem(
          icon: LucideIcons.pen,
          label: '重命名',
          onTap: () {
            Navigator.pop(context);
            onRename();
          },
        ),
        AppSheetItem(
          icon: LucideIcons.trash2,
          label: '删除文件夹',
          danger: true,
          onTap: () {
            Navigator.pop(context);
            onDelete();
          },
        ),
      ],
    );
  }
}
