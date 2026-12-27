import 'dart:io' show File;
import 'dart:typed_data' show Uint8List;

import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/utils/clipboard.dart';
import 'package:rbwa/features/ai/widgets/latex.dart';
import 'package:rbwa/src/rust/models/ai.dart';

/// One AI conversation message bubble: user turns right-aligned, AI answers
/// as Markdown on the left (shared by the reader side panel, the result card
/// and the 「AI 对话」 page). Vision turns also show the screenshot that was
/// sent (识图); clicking it pops the image up at full size. Right-click /
/// long-press copies that single message.
class AiMessageBubble extends StatelessWidget {
  const AiMessageBubble({
    super.key,
    required this.role,
    required this.content,
    this.imagePng,
    this.imagePath,
    this.streaming = false,
    this.maxWidth = 260,
    this.aiColor,
    this.actionType,
    this.createdAt,
  });

  final AiRole role;
  final String content;

  /// In-memory screenshot of the live vision turn.
  final Uint8List? imagePng;

  /// Persisted screenshot restored from history (absolute file path).
  final String? imagePath;
  final bool streaming;
  final double maxWidth;

  /// Background of AI (assistant) bubbles; defaults to the theme's
  /// `surfaceContainerHigh`. The result card passes its own tone.
  final Color? aiColor;

  /// The action that originated this turn (翻译/解释/搜索/聊天/识图).
  final AiActionType? actionType;

  /// ISO-8601 timestamp from the DB (e.g. "2026-08-09 15:32:01").
  final String? createdAt;

  /// Right-click copies the whole message (desktop; long-press on touch).
  Future<void> _copy(BuildContext context) =>
      copyTextWithSnack(context, content, okLabel: '已复制该消息');

  /// The screenshot widget (live PNG or the persisted file). [cacheWidth]
  /// downsamples the decode for the 220dp thumbnail slot (440 = 2x DPR, M6);
  /// the full-size dialog decodes without it.
  Widget _buildImage({int? cacheWidth}) {
    if (imagePng != null) {
      return Image.memory(imagePng!, fit: BoxFit.contain, cacheWidth: cacheWidth);
    }
    return Image.file(
      File(imagePath!),
      fit: BoxFit.contain,
      cacheWidth: cacheWidth,
      errorBuilder: (_, _, _) =>
          const Icon(LucideIcons.imageOff, color: Colors.black45),
    );
  }

  /// Popup the screenshot at full size (click the bubble image to reopen).
  Future<void> _showImageDialog(BuildContext context) {
    final image = _buildImage();
    return showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(24),
        child: GestureDetector(
          onTap: () => Navigator.of(ctx).pop(),
          child: InteractiveViewer(
            maxScale: 8,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900, maxHeight: 650),
              child: image,
            ),
          ),
        ),
      ),
    );
  }

  /// Chinese label for the action that originated this turn.
  String get _actionLabel =>
      actionType == null ? '' : aiActionLabel(actionType!);

  /// "YYYY年MM月DD日 HH:MM" from the DB's "YYYY-MM-DD HH:MM:SS" string,
  /// or null when the timestamp is missing/empty.
  String? get _formattedTime {
    final raw = createdAt;
    if (raw == null || raw.isEmpty) return null;
    // DB format: "2026-08-09 15:32:01" (SQLite datetime('now')).
    final parts = raw.split(' ');
    if (parts.length < 2) return null;
    final dateParts = parts[0].split('-');
    final timeParts = parts[1].split(':');
    if (dateParts.length < 3 || timeParts.length < 2) return null;
    final y = dateParts[0], mo = dateParts[1], d = dateParts[2];
    final h = timeParts[0], mi = timeParts[1];
    return '$y年$mo月$d日 $h:$mi';
  }

  /// The small annotation row: "指令：翻译  时间：2026年08月09日 15:32".
  /// Shown only when there is an action label or a timestamp to display.
  Widget? _buildAnnotation(ThemeData theme) {
    final label = _actionLabel;
    final time = _formattedTime;
    if (label.isEmpty && time == null) return null;
    final segments = <String>[];
    if (label.isNotEmpty) segments.add('指令：$label');
    if (time != null) segments.add('时间：$time');
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        segments.join('  '),
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spec = theme.extension<SkinSpec>();
    final radius = BorderRadius.circular(spec?.radiusMedium ?? 8);
    final imageRadius = BorderRadius.circular(spec?.radiusSmall ?? 6);
    final isUser = role == AiRole.user;
    final image = imagePng != null || imagePath != null
        ? _buildImage(cacheWidth: 440)
        : null;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onSecondaryTapDown: (_) => _copy(context),
        onLongPress: () => _copy(context),
        child: Container(
          key: const Key('message-bubble'),
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          constraints: BoxConstraints(maxWidth: maxWidth),
          decoration: BoxDecoration(
            color: isUser
                ? theme.colorScheme.primaryContainer
                : (aiColor ?? theme.colorScheme.surfaceContainerHigh),
            borderRadius: radius,
          ),
          child: isUser
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_buildAnnotation(theme) != null)
                      _buildAnnotation(theme)!,
                    if (image != null) ...[
                      GestureDetector(
                        onTap: () => _showImageDialog(context),
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: ClipRRect(
                            borderRadius: imageRadius,
                            child: SizedBox(
                              width: 220,
                              height: 150,
                              child: image,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    Text(content, style: theme.textTheme.bodySmall),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_buildAnnotation(theme) != null)
                      _buildAnnotation(theme)!,
                    // While streaming, render plain text with a cursor (C1):
                    // re-parsing the whole accumulated answer as Markdown +
                    // LaTeX on every 80ms flush is O(n^2) over the turn. The
                    // finished bubble switches to MarkdownBody exactly once.
                    // Text stays selectable inside the panel's SelectionArea.
                    if (streaming)
                      Text('$content▍', style: theme.textTheme.bodySmall)
                    else
                      MarkdownBody(
                        // GFM is the default extension set.
                        data: content,
                        // $...$ / $$...$$ / \(...\) / \[...\] render as real
                        // equations (flutter_math_fork), all three AI surfaces
                        // (side panel / result card / history page) share this
                        // bubble.
                        inlineSyntaxes: latexInlineSyntaxes,
                        builders: latexBuilders,
                        // Never load remote images from model output: a
                        // prompt-injected reply could otherwise be used as a
                        // tracking pixel / limited data-exfiltration channel.
                        sizedImageBuilder: (config) =>
                            _BlockedImage(alt: config.alt),
                        styleSheet:
                            MarkdownStyleSheet.fromTheme(theme).copyWith(
                          p: theme.textTheme.bodySmall,
                          codeblockDecoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Placeholder for images in model output. Remote images are never loaded
/// (a prompt-injected reply must not be able to trigger outbound requests);
/// data URLs are equally blocked to keep rendering deterministic.
class _BlockedImage extends StatelessWidget {
  const _BlockedImage({this.alt});

  final String? alt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(
      theme.extension<SkinSpec>()?.radiusSmall ?? 6,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: radius,
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            LucideIcons.imageOff,
            size: 16,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              (alt == null || alt!.trim().isEmpty)
                  ? '图片已屏蔽'
                  : '图片已屏蔽：${alt!.trim()}',
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

/// Chinese label for the action that originated a turn (annotation rows /
/// copied conversations).
String aiActionLabel(AiActionType action) {
  switch (action) {
    case AiActionType.translate:
      return '翻译';
    case AiActionType.explain:
      return '解释';
    case AiActionType.search:
      return '搜索';
    case AiActionType.chat:
      return '聊天';
    case AiActionType.vision:
      return '识图';
  }
}

/// Icon of the latest action performed in a conversation window (history
/// list / 「AI 对话」 page).
IconData aiActionIcon(AiActionType action) {
  switch (action) {
    case AiActionType.translate:
      return LucideIcons.languages;
    case AiActionType.explain:
      return LucideIcons.lightbulb;
    case AiActionType.search:
      return LucideIcons.search;
    case AiActionType.chat:
      return LucideIcons.messageSquare;
    case AiActionType.vision:
      return LucideIcons.scanText;
  }
}
