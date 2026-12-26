import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/layout_breakpoints.dart';
import 'package:rbwa/core/widgets/app_panel.dart';
import 'package:rbwa/core/widgets/confirm_dialog.dart';
import 'package:rbwa/core/widgets/empty_state.dart';
import 'package:rbwa/core/widgets/page_header.dart';
import 'package:rbwa/features/ai/providers/ai_provider.dart';
import 'package:rbwa/features/ai/widgets/ai_thread_tile.dart';
import 'package:rbwa/features/ai/widgets/message_bubble.dart';
import 'package:rbwa/platform/platform_host.dart';

/// 「AI 对话」page (entry: the library toolbar button): every per-book
/// conversation window -- one window per book (6.5.4) -- in a two-pane
/// layout. The left pane lists the books; tapping one shows that book's
/// full conversation on the right. Deletion is centralized here (per book,
/// with confirmation): the reader side panel only chats and never removes
/// messages.
class AiConversationsPage extends ConsumerStatefulWidget {
  const AiConversationsPage({super.key});

  @override
  ConsumerState<AiConversationsPage> createState() =>
      _AiConversationsPageState();
}

class _AiConversationsPageState extends ConsumerState<AiConversationsPage> {
  int? _selectedId;

  @override
  Widget build(BuildContext context) {
    // Window metadata only (C2/M3): the threads reference changes on
    // add/remove/lazy load, never on a streaming tick.
    final threads = ref.watch(aiProvider.select((s) => s.threads));
    // The selection survives window deletion (the right pane falls back to
    // the hint below); a stale id is harmless.
    final selected = threads.where((t) => t.id == _selectedId).firstOrNull;

    // Phones: a 280dp list plus a conversation pane leaves neither usable.
    // Show the list, and open a conversation as its own screen.
    final width = MediaQuery.sizeOf(context).width;
    final compact = PlatformHost.current.compactUi(width);
    final pagePadding = isCompactWidth(width) ? 16.0 : 24.0;
    final header = PageHeader(
      title: 'AI 对话',
      subtitle: '按书查看历史对话',
      currentIcon: LucideIcons.sparkles,
      currentIconTooltip: 'AI 对话',
    );
    if (compact) {
      if (selected == null) {
        return Scaffold(
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(pagePadding, 16, pagePadding, 0),
                  child: header,
                ),
                const SizedBox(height: 12),
                Expanded(child: _threadList(threads, compact: true)),
              ],
            ),
          ),
        );
      }
      return Column(
        children: [
          Material(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            child: SafeArea(
              bottom: false,
              child: Row(
                children: [
                  IconButton(
                    tooltip: '返回列表',
                    icon: const Icon(LucideIcons.arrowLeft, size: 20),
                    onPressed: () => setState(() => _selectedId = null),
                  ),
                  Expanded(
                    child: Text(
                      selected.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  IconButton(
                    tooltip: '删除对话',
                    icon: const Icon(LucideIcons.trash2, size: 20),
                    onPressed: () => _confirmDelete(selected),
                  ),
                ],
              ),
            ),
          ),
          Expanded(child: _conversation(selected)),
        ],
      );
    }

    // The desktop page is not inside a Scaffold, so it must paint its own
    // surface. AppPanel supplies the surface, border, radius and shadow for
    // the two-pane content below the page header.
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: EdgeInsets.fromLTRB(pagePadding, 16, pagePadding, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            const SizedBox(height: 12),
            Expanded(
              child: AppPanel(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Left: books with conversations.
                    _threadList(threads, compact: false),
                    // Right: the selected book's full conversation.
                    Expanded(
                      child: selected == null
                          ? const _NoSelection()
                          : _conversation(selected),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The list of conversation windows (left pane on desktop, whole screen on
  /// phones).
  Widget _threadList(List<AiThreadState> threads, {required bool compact}) {
    final list = threads.isEmpty
        ? const _EmptyGuide()
        : ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              const AiThreadListHeader(),
              for (final t in threads)
                AiThreadTile(
                  thread: t,
                  selected: t.id == _selectedId,
                  trailing: IconButton(
                    icon: const Icon(LucideIcons.trash2, size: 20),
                    tooltip: '删除对话',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _confirmDelete(t),
                  ),
                  onTap: () {
                    setState(() => _selectedId = t.id);
                    // Messages load on demand (M3); the page's selection is
                    // independent of the reader's active thread.
                    ref.read(aiProvider.notifier).loadThreadMessages(t.id);
                  },
                ),
            ],
          );
    if (!compact) {
      return SizedBox(
        width: 280,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              right: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
          ),
          // The panel paints the surface above the page's Material; give the
          // rows their own transparent ink surface so ripples and backgrounds
          // are not hidden behind the panel's DecoratedBox.
          child: Material(
            type: MaterialType.transparency,
            child: list,
          ),
        ),
      );
    }
    return list;
  }

  /// One window's messages.
  Widget _conversation(AiThreadState selected) {
    return SelectionArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        children: [
          Text(
            selected.title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            // Unloaded windows (M3 lazy history) fetch their messages on
            // selection; the count appears once the load lands.
            selected.messagesLoaded
                ? '共 ${selected.messages.length} 条消息'
                : '加载中…',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const Divider(height: 16),
          for (final m in selected.messages)
            AiMessageBubble(
              role: m.role,
              content: m.content,
              imagePng: m.imagePng,
              imagePath: m.imagePath,
              actionType: m.actionType,
              createdAt: m.createdAt,
              maxWidth: 520,
            ),
        ],
      ),
    );
  }

  /// Per-book deletion (6.5.3) -- the only place conversations are removed.
  Future<void> _confirmDelete(AiThreadState window) async {
    final ok = await showConfirmDialog(
      context,
      title: '删除对话',
      content: '确定删除「${window.title}」的对话？\n其中的所有消息将一并删除。',
    );
    if (ok) {
      await ref.read(aiProvider.notifier).deleteWindow(window.id);
    }
  }
}

/// Shown when no book has a conversation yet.
class _EmptyGuide extends StatelessWidget {
  const _EmptyGuide();

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: LucideIcons.messagesSquare,
      title: '暂无 AI 对话',
      message: '在阅读时使用翻译 / 解释 / 搜索 / 识图，\n对话会按书保存在这里',
    );
  }
}

/// Right-pane hint before a book is selected.
class _NoSelection extends StatelessWidget {
  const _NoSelection();

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: LucideIcons.chevronLeft,
      message: '点击左侧书籍查看对话内容',
    );
  }
}
