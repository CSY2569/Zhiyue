import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:go_router/go_router.dart';

import 'package:rbwa/core/layout_breakpoints.dart';
import 'package:rbwa/core/theme/layout_metrics.dart';
import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/widgets/confirm_dialog.dart';
import 'package:rbwa/core/widgets/app_glass_surface.dart';
import 'package:rbwa/core/widgets/empty_state.dart';
import 'package:rbwa/core/widgets/loading_state.dart';
import 'package:rbwa/core/widgets/nav_pill_button.dart';
import 'package:rbwa/core/widgets/search_field.dart';
import 'package:rbwa/features/library/library_drawer_key.dart';
import 'package:rbwa/features/library/providers/library_providers.dart';
import 'package:rbwa/features/library/providers/library_selection_provider.dart';
import 'package:rbwa/features/library/widgets/book_grid.dart';
import 'package:rbwa/features/library/widgets/category_assign_dialog.dart';
import 'package:rbwa/features/library/widgets/category_rail.dart';
import 'package:rbwa/features/library/widgets/library_filter_bar.dart';
import 'package:rbwa/features/library/widgets/library_selection_bar.dart';
import 'package:rbwa/platform/platform_host.dart';
import 'package:rbwa/src/rust/models/book.dart';

/// Library / bookshelf page (FEATURES §2).
///
/// Docked shell: the category rail sits flush against the content area behind
/// a single hairline (no floating panels). The content stacks the four-button
/// title row, the shared search/filter toolbar and the shelf. On compact
/// widths the rail becomes a drawer opened from the window bar. The import
/// FAB opens a multi-select file picker; books are copied into the app data
/// dir and de-duplicated by original path in Rust.
class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key});

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  /// Keeps the shelf subtree alive when the Scaffold is rebuilt with or
  /// without the shared drawer key as the route becomes current / offstage.
  final GlobalKey _contentKey = GlobalKey(debugLabel: 'library-content');

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = isCompactWidth(width);
    final tablet = PlatformHost.current.tabletLayout(width);
    // GoRouter keeps earlier library routes mounted (offstage) when a detail
    // page is pushed. Only the current route may own the shared drawer key;
    // a retained route would otherwise attach the same GlobalKey twice.
    final route = ModalRoute.of(context);
    final scaffoldKey = (route?.isCurrent ?? true)
        ? ref.watch(libraryScaffoldKeyProvider)
        : null;
    // On the tablet the category rail is an overlay; choosing a filter should
    // reveal the filtered shelf immediately instead of leaving the rail on
    // top. Phone and narrow-desktop drawers keep their existing behavior.
    ref.listen(libraryFilterProvider, (_, _) {
      if (!tablet) return;
      final state = scaffoldKey?.currentState;
      if (state != null && state.isDrawerOpen) state.closeDrawer();
    });
    final allBooks = ref.watch(libraryBooksProvider).valueOrNull;
    final shownBooks = ref.watch(filteredBooksProvider);
    final scheme = Theme.of(context).colorScheme;
    final spec = Theme.of(context).extension<SkinSpec>();
    final glass = spec?.glass;
    final selecting = ref.watch(
      librarySelectionProvider.select((s) => s.active),
    );
    final side = compact ? 16.0 : 24.0;

    final content = KeyedSubtree(
      key: _contentKey,
      child: Column(
        // Stretch so the title row and toolbar fill the content width and
        // their shrink-wrapping children align to the page's left margin
        // instead of being centered by the Column's default center alignment.
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _LibraryHeader(
            total: allBooks?.length,
            shown: shownBooks.length,
            horizontalPadding: side,
          ),
          _LibraryToolbar(horizontalPadding: side),
          Expanded(
            child: _Body(
              onBookTap: (b) => _openBook(context, ref, b),
              horizontalPadding: side,
            ),
          ),
        ],
      ),
    );

    final Widget? drawer;
    if (compact) {
      drawer = Drawer(
        width: 280,
        backgroundColor: glass?.shellFallbackFill ?? scheme.surfaceContainerLow,
        child: const SafeArea(child: CategoryRail(width: 280)),
      );
    } else if (tablet) {
      drawer = Drawer(
        width: 232,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: AppGlassSurface(
              layer: AppGlassLayer.shell,
              radius: spec?.panelRadius,
              blur: true,
              child: const CategoryRail(width: 208),
            ),
          ),
        ),
      );
    } else {
      drawer = null;
    }

    return Scaffold(
      key: scaffoldKey,
      backgroundColor: glass != null ? Colors.transparent : scheme.surface,
      drawer: drawer,
      drawerEnableOpenDragGesture: !tablet,
      drawerScrimColor: tablet
          ? scheme.scrim.withValues(alpha: 0.32)
          : null,
      body: compact || tablet
          ? content
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (glass != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 0, 12),
                    child: AppGlassSurface(
                      layer: AppGlassLayer.shell,
                      radius: 24,
                      blur: false,
                      child: const CategoryRail(width: 208),
                    ),
                  )
                else
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      border: Border(
                        right: BorderSide(
                          color: spec?.hairline ?? scheme.outlineVariant,
                        ),
                      ),
                    ),
                    child: const CategoryRail(width: 208),
                  ),
                Expanded(child: content),
              ],
            ),
      // Bulk-selection actions replace the import entry while selecting.
      floatingActionButton: selecting
          ? null
          : Padding(
              padding: const EdgeInsets.only(right: 8, bottom: 8),
              child: _ImportButton(onPressed: () => _import(context, ref)),
            ),
      bottomNavigationBar: const LibrarySelectionBar(),
    );
  }

  /// Guards against a double tap pushing two reader routes (a `push` no
  /// longer collapses duplicates the way the old `go` did).
  static DateTime? _lastOpenAt;

  void _openBook(BuildContext context, WidgetRef ref, Book book) {
    final now = DateTime.now();
    if (_lastOpenAt != null &&
        now.difference(_lastOpenAt!).inMilliseconds < 400) {
      return;
    }
    _lastOpenAt = now;
    // Record the open for the recent-open sort (FEATURES 2.3).
    ref.read(libraryBooksProvider.notifier).touchLastOpened(book.id);
    if (context.mounted) {
      // Push (not go): the Android back gesture must return to the library.
      context.push('/reader/${book.id}');
    }
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const [
        'pdf',
        'png',
        'jpg',
        'jpeg',
        'webp',
        'bmp',
        'gif',
        'tiff',
        'tif',
      ],
      allowMultiple: true,
    );
    if (result == null || result.files.isEmpty) return;

    final paths =
        result.files.where((f) => f.path != null).map((f) => f.path!).toList();
    if (paths.isEmpty) return;

    final summary =
        await ref.read(libraryBooksProvider.notifier).importFiles(paths);
    if (!context.mounted) return;

    final parts = <String>[];
    if (summary.imported > 0) parts.add('导入 ${summary.imported} 本');
    if (summary.alreadyExisted > 0) {
      parts.add('已存在 ${summary.alreadyExisted} 本');
    }
    if (summary.failed > 0) parts.add('失败 ${summary.failed} 本');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(parts.isEmpty ? '未导入任何文档' : parts.join('，'))),
    );
  }
}

/// Body: shows the empty-state guide when the library has no books, the grid
/// when it does, or a loading indicator while fetching.
class _Body extends ConsumerWidget {
  const _Body({
    required this.onBookTap,
    required this.horizontalPadding,
  });

  final void Function(Book book) onBookTap;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final booksAsync = ref.watch(libraryBooksProvider);

    // Full-text index status refresh + pre-build (M6, 3.5.1) now lives inside
    // the notifier (it listens to the book list), so this widget no longer
    // schedules an FFI sweep on every rebuild.

    return booksAsync.when(
      loading: () => const LoadingState(),
      error: (e, _) => EmptyState(
        icon: LucideIcons.circleAlert,
        title: '加载书库失败',
        message: '$e',
      ),
      data: (books) {
        if (books.isEmpty) {
          return const _EmptyLibraryGuide();
        }
        return BookGrid(
          horizontalPadding: horizontalPadding,
          onBookTap: onBookTap,
          onToggleFavorite: (b) =>
              ref.read(libraryBooksProvider.notifier).toggleFavorite(b.id),
          onAssignCategory: (b) => _assignCategory(context, ref, b),
          onDelete: (b) => _confirmDelete(context, ref, b),
        );
      },
    );
  }

  /// Assign (or clear) the category of a book via the context menu
  /// (FEATURES 2.8).
  Future<void> _assignCategory(
    BuildContext context,
    WidgetRef ref,
    Book book,
  ) async {
    final result = await showCategoryAssignDialog(context, book);
    if (result == null) return; // cancelled
    await ref
        .read(libraryBooksProvider.notifier)
        .assignCategory(book.id, result.$1);
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Book book,
  ) async {
    final ok = await showConfirmDialog(
      context,
      title: '删除书籍',
      content: '确定删除「${book.title}」？\n阅读进度、标注、OCR 缓存将一并清除。\n'
          'AI 对话将保留，可在书库菜单或 AI 面板中查看。',
    );
    if (ok) {
      await ref.read(libraryBooksProvider.notifier).deleteBook(book.id);
    }
  }
}

/// The import entry: the primary filled FAB at the bottom-right of the shelf.
class _ImportButton extends StatelessWidget {
  const _ImportButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '导入文档',
      child: FilledButton.icon(
        key: const Key('import-button'),
        onPressed: onPressed,
        icon: const Icon(LucideIcons.plus, size: 20),
        label: const Text('导入'),
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          // Keep the designed 44-high pill on desktop too (the adaptive
          // density would otherwise shrink it) and let the button's visible
          // bounds match the FAB's 24dp inset.
          visualDensity: VisualDensity.standard,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
    );
  }
}

/// Empty-state guide (FEATURES 2.2): explains supported formats + import entry.
class _EmptyLibraryGuide extends StatelessWidget {
  const _EmptyLibraryGuide();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Golden.s34),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // A soft disc behind the glyph gives the empty state a focal
            // point without adding an illustration asset.
            Container(
              width: 128,
              height: 128,
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: Icon(
                LucideIcons.bookOpenText,
                size: 56,
                color: theme.colorScheme.outline,
              ),
            ),
            const SizedBox(height: Golden.s34),
            Text('书库为空', style: theme.textTheme.headlineSmall),
            const SizedBox(height: Golden.s13),
            Text(
              '导入 PDF 或图片开始阅读。\n长按书籍可以分类、收藏或删除。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: Golden.s21),
            Text(
              '支持 PDF / PNG / JPG / WEBP / BMP / GIF / TIFF',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Home title row: the 「我的书库」 title pill followed by the library, AI and
/// search pills, with the holdings count underneath.
class _LibraryHeader extends StatelessWidget {
  const _LibraryHeader({
    required this.total,
    required this.shown,
    required this.horizontalPadding,
  });

  final int? total;
  final int shown;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitle = total == null
        ? null
        : (total != shown ? '$shown / $total 本' : '共 $total 本');
    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPadding, 16, horizontalPadding, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              NavPillButton(
                label: '我的书库',
                tooltip: '我的书库',
                emphasizeTitle: true,
                onPressed: () {},
              ),
              NavPillButton(
                icon: LucideIcons.library,
                tooltip: '书库',
                selected: true,
                onPressed: () {},
              ),
              NavPillButton(
                icon: LucideIcons.sparkles,
                tooltip: 'AI 对话',
                onPressed: () => context.push('/ai-chat'),
              ),
              NavPillButton(
                icon: LucideIcons.search,
                tooltip: '全文搜索',
                onPressed: () => context.push('/search'),
              ),
            ],
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                subtitle,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Shared toolbar below the title row: book search + the file-type filter.
class _LibraryToolbar extends ConsumerWidget {
  const _LibraryToolbar({required this.horizontalPadding});

  final double horizontalPadding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPadding, 12, horizontalPadding, 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final searchWidth =
              constraints.maxWidth < 420 ? constraints.maxWidth : 420.0;
          return Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: searchWidth,
                child: DebouncedSearchField(
                  hint: '搜索书名…',
                  onChanged: (value) => ref
                      .read(libraryFilterProvider.notifier)
                      .setSearchQuery(value),
                ),
              ),
              const LibraryFilterBar(),
            ],
          );
        },
      ),
    );
  }
}
