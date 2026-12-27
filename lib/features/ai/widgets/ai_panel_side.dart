import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/theme/app_skin.dart';

import 'package:rbwa/core/widgets/empty_state.dart';
import 'package:rbwa/core/widgets/loading_state.dart';
import 'package:rbwa/features/ai/providers/ai_provider.dart';
import 'package:rbwa/features/ai/widgets/ai_composer_field.dart';
import 'package:rbwa/features/ai/widgets/ai_thread_tile.dart';
import 'package:rbwa/features/ai/widgets/message_bubble.dart'
    show AiMessageBubble;
import 'package:rbwa/features/reader/providers/panel_layout.dart';
import 'package:rbwa/src/rust/models/ai.dart';

/// AI side panel (FEATURES 6.5): three-view state machine -- empty guide,
/// thread history list, or the active chat thread with streaming answers.
/// The bottom input bar supports Enter to send / Shift+Enter for a newline
/// (FEATURES 8.9).
///
/// [bookId] / [bookTitle] snapshot the open book for direct questions
/// (null = the no-book window).
class AiPanelSide extends ConsumerStatefulWidget {
  const AiPanelSide({
    super.key,
    this.bookId,
    this.bookTitle,
    this.fullScreen = false,
  });

  final int? bookId;
  final String? bookTitle;

  /// Phone layout: fill the available surface instead of the resizable
  /// desktop column width.
  final bool fullScreen;

  @override
  ConsumerState<AiPanelSide> createState() => _AiPanelSideState();
}

class _AiPanelSideState extends ConsumerState<AiPanelSide> {
  void _send(String text) {
    // Routes to the active thread, or starts a new chat thread (6.5.1).
    ref
        .read(aiProvider.notifier)
        .sendInput(text, bookId: widget.bookId, bookTitle: widget.bookTitle);
  }

  @override
  Widget build(BuildContext context) {
    // Fine-grained watch (C2): view-shape fields only. Streaming ticks
    // rebuild the tail bubble alone -- nothing watched here changes per
    // flush, so the panel chrome and the history bubbles stay put.
    final (threads, active, panelCleared, showingThreadList, streamingId) =
        ref.watch(aiProvider.select((s) => (
              s.threads,
              s.threadOf(s.activeThreadId),
              s.panelCleared,
              s.showingThreadList,
              s.streamingThreadId,
            )));
    final theme = Theme.of(context);
    final glass = theme.extension<SkinSpec>()?.glass;
    // Input is disabled while an answer is streaming (no concurrent sends).
    final inputEnabled = streamingId == null;
    final width = ref.watch(panelLayoutProvider.select((p) => p.aiPanelWidth));

    final panel = Material(
        color: glass != null ? Colors.transparent : theme.colorScheme.surfaceContainerLow,
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 0),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.sparkles,
                    size: 16,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  // Shrinkable title: at narrow panel widths the action
                  // buttons take priority, so the title ellipsizes instead of
                  // overflowing the row (the panel is user-resizable).
                  Flexible(
                    child: Text(
                      'AI 助手',
                      style: theme.textTheme.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Spacer(),
                  // Inside a conversation: back to the window list. Deletion
                  // lives on the 「AI 对话」 page (6.5.3).
                  if (active != null)
                    IconButton(
                      icon: const Icon(LucideIcons.arrowLeft, size: 20),
                      tooltip: '对话列表',
                      visualDensity: VisualDensity.compact,
                      onPressed: () =>
                          ref.read(aiProvider.notifier).showWindowList(),
                    ),
                  // Inside one conversation: drop its messages but keep the
                  // window. The broom next to it drops every window instead.
                  if (active != null)
                    IconButton(
                      icon: const Icon(LucideIcons.eraser, size: 16),
                      tooltip: '清空当前对话（保留窗口）',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => ref
                          .read(aiProvider.notifier)
                          .clearWindowMessages(active.id),
                    ),
                  if (threads.isNotEmpty)
                    TextButton.icon(
                      onPressed: () =>
                          ref.read(aiProvider.notifier).clearThreads(),
                      icon: const Icon(LucideIcons.broom, size: 16),
                      label: const Text('清空'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 20),
                    tooltip: '关闭 AI 面板',
                    visualDensity: VisualDensity.compact,
                    onPressed: () =>
                        ref.read(aiProvider.notifier).togglePanel(),
                  ),
                ],
              ),
            ),
            const Divider(height: 8),
            // Body
            Expanded(
              child: _buildBody(
                threads,
                active,
                panelCleared,
                showingThreadList,
                streamingId,
              ),
            ),
            // Input bar
            Padding(
              padding: const EdgeInsets.all(8),
              child: AiComposerField(
                hint: '向 AI 提问…（Enter 发送）',
                enabled: inputEnabled,
                onSend: _send,
              ),
            ),
          ],
        ),
      );
    if (widget.fullScreen) return panel;
    return SizedBox(width: width, child: panel);
  }

  Widget _buildBody(
    List<AiThreadState> threads,
    AiThreadState? active,
    bool panelCleared,
    bool showingThreadList,
    int? streamingId,
  ) {
    // After 「清空」 the panel stays on the empty guide until the next AI
    // action -- the window list must not reappear (6.5.3 view-only clear).
    if (panelCleared || threads.isEmpty) {
      return const EmptyState(
        icon: LucideIcons.sparkles,
        title: 'AI 助手',
        message: '选择文字翻译 / 解释 / 搜索，\n或直接在下方向 AI 提问',
      );
    }
    if (active == null) {
      // A fresh conversation opens on the empty guide (history is never
      // auto-selected); the window list appears via 查看历史对话 / the back
      // button.
      if (!showingThreadList) {
        return EmptyState(
          icon: LucideIcons.sparkles,
          title: 'AI 助手',
          message: '选择文字翻译 / 解释 / 搜索，\n或直接在下方向 AI 提问',
          action: AiHistoryButton(
            onPressed: () => ref.read(aiProvider.notifier).showWindowList(),
          ),
        );
      }
      return _ThreadList(
        threads: threads,
        streamingThreadId: streamingId,
        onOpen: (id) => ref.read(aiProvider.notifier).openThread(id),
      );
    }
    return _ChatView(thread: active, streaming: streamingId == active.id);
  }
}

class _ThreadList extends StatelessWidget {
  const _ThreadList({
    required this.threads,
    required this.streamingThreadId,
    required this.onOpen,
  });

  final List<AiThreadState> threads;
  final int? streamingThreadId;
  final void Function(int id) onOpen;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 4),
      children: [
        const AiThreadListHeader(),
        for (final t in threads)
          AiThreadTile(
            thread: t,
            trailing: t.id == streamingThreadId
                ? const InlineSpinner(size: 16)
                : null,
            onTap: () => onOpen(t.id),
          ),
      ],
    );
  }
}

/// The active conversation: history bubbles plus the in-flight tail. Watches
/// only the messages reference (C2); the tail text lives in
/// [_PanelStreamingTail], so a streaming flush never rebuilds the history.
class _ChatView extends ConsumerWidget {
  const _ChatView({required this.thread, required this.streaming});

  final AiThreadState thread;
  final bool streaming;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The reference is swapped on real message changes only; streaming
    // ticks reuse it (see [AiThreadState.messages]).
    final messages = ref.watch(
      aiProvider.select((s) => s.threadOf(thread.id)?.messages),
    ) ?? const <AiChatMessage>[];
    // SelectionArea makes every message text selectable with the mouse
    // (drag + Ctrl+C); right-click on a bubble copies that message.
    //
    // LayoutBuilder derives the bubble width from the panel's actual width
    // (minus the list's horizontal padding) so the content reflows when the
    // panel is resized -- a fixed maxWidth would leave the bubbles narrow.
    return SelectionArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final bubbleMax = (constraints.maxWidth - 20).clamp(
            120.0,
            double.infinity,
          );
          // reverse: the newest message sits at the bottom and the list opens
          // there, so a long history does not show its oldest turn first (the
          // result card uses the same idiom). The builder lays out bottom-up
          // and only constructs on-screen bubbles, hence the reversed index.
          return ListView.builder(
            reverse: true,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            itemCount: messages.length + (streaming ? 1 : 0),
            itemBuilder: (context, index) {
              if (streaming && index == 0) {
                return _PanelStreamingTail(maxWidth: bubbleMax);
              }
              final m = messages[
                  messages.length - 1 - (index - (streaming ? 1 : 0))];
              return AiMessageBubble(
                role: m.role,
                content: m.content,
                imagePng: m.imagePng,
                imagePath: m.imagePath,
                actionType: m.actionType,
                createdAt: m.createdAt,
                maxWidth: bubbleMax,
              );
            },
          );
        },
      ),
    );
  }
}

/// The in-flight answer bubble: the only widget watching the streaming text
/// (C2), so an 80ms flush rebuilds this bubble alone.
class _PanelStreamingTail extends ConsumerWidget {
  const _PanelStreamingTail({required this.maxWidth});

  final double maxWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = ref.watch(aiProvider.select((s) => s.streamingText));
    return AiMessageBubble(
      role: AiRole.assistant,
      content: text,
      streaming: true,
      maxWidth: maxWidth,
    );
  }
}
