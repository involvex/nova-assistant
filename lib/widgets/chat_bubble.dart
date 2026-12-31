import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:nova_assistant/models/chat_bubble_theme.dart';
import 'package:nova_assistant/models/chat_message.dart';

const String kCopyCodeTooltip = 'Copy code';
const String kCodeCopiedMessage = 'Code copied';

class ChatBubble extends StatelessWidget {
  final ChatMessage message;
  final VoidCallback? onRetry;
  final VoidCallback? onScreenshotTap;
  final VoidCallback? onSettingsTap;
  final VoidCallback? onCopy;
  final VoidCallback? onReactionRequest;
  final ValueChanged<String>? onReactionChipTap;
  final VoidCallback? onRegenerate;
  final VoidCallback? onSpeak;
  final VoidCallback? onEdit;
  final VoidCallback? onBranchFromHere;
  final ChatBubbleTheme? theme;

  const ChatBubble({
    super.key,
    required this.message,
    this.onRetry,
    this.onScreenshotTap,
    this.onSettingsTap,
    this.onCopy,
    this.onReactionRequest,
    this.onReactionChipTap,
    this.onRegenerate,
    this.onSpeak,
    this.onEdit,
    this.onBranchFromHere,
    this.theme,
  });

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
        child: Column(
          crossAxisAlignment: isUser
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            // Screenshot preview
            if (message.imageData != null)
              GestureDetector(
                onTap: onScreenshotTap,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  constraints: const BoxConstraints(maxHeight: 200),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(
                      message.imageData!,
                      fit: BoxFit.cover,
                      cacheWidth: 400,
                    ),
                  ),
                ),
              ),

            // Model badge
            if (!isUser && message.modelName != null)
              Padding(
                padding: const EdgeInsets.only(left: 12, bottom: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.auto_awesome,
                      size: 12,
                      color: Color(0xFF6C63FF),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      message.modelName!,
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.grey[500],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),

            // Tool call chips
            if (!isUser && message.toolCalls != null) _buildToolCalls(),

            // Message bubble
            GestureDetector(
              onLongPress: () => onReactionRequest?.call(),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: isUser
                      ? theme?.userBubbleColor ?? const Color(0xFF6C63FF)
                      : theme?.assistantBubbleColor ?? const Color(0xFF1A1A2E),
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(18),
                    topRight: const Radius.circular(18),
                    bottomLeft: Radius.circular(isUser ? 18 : 4),
                    bottomRight: Radius.circular(isUser ? 4 : 18),
                  ),
                  border: isUser
                      ? null
                      : Border.all(color: Colors.white.withValues(alpha: 0.08)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.15),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (message.isStreaming) _buildStreamingIndicator(),
                    // Empty markdown can trip layout asserts ("widget can't be
                    // empty") after a failed/empty model turn.
                    if (message.text.trim().isEmpty && !message.isStreaming)
                      Text(
                        message.isError
                            ? '⚠️ Error'
                            : message.wasCancelled
                            ? '⏹ Stopped'
                            : '…',
                        style: TextStyle(
                          color: isUser
                              ? theme?.userTextColor ?? Colors.white
                              : theme?.assistantTextColor ??
                                    Colors.white.withValues(alpha: 0.5),
                          fontSize: 15,
                        ),
                      )
                    else if (message.text.trim().isNotEmpty)
                      // selectable:true during token streaming causes
                      // RangeError (selection past length) and
                      // `_dependents.isEmpty` InheritedWidget teardown crashes.
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          MarkdownBody(
                            key: ValueKey(
                              message.isStreaming
                                  ? 'md-stream-${message.id}'
                                  : 'md-${message.id}',
                            ),
                            data: message.text,
                            selectable: !message.isStreaming,
                            styleSheet: MarkdownStyleSheet(
                              p: TextStyle(
                                color: isUser
                                    ? theme?.userTextColor ?? Colors.white
                                    : theme?.assistantTextColor ??
                                          Colors.white.withValues(alpha: 0.92),
                                fontSize: 15,
                                height: 1.5,
                              ),
                              code: TextStyle(
                                backgroundColor: Colors.black26,
                                color: Colors.cyan[100],
                                fontFamily: 'monospace',
                                fontSize: 13,
                              ),
                              codeblockDecoration: BoxDecoration(
                                color: Colors.black38,
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            builders: <String, MarkdownElementBuilder>{
                              'pre': _CodeBlockCopyBuilder(),
                            },
                          ),
                          if (message.wasCancelled)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                '⏹ Stopped',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.45),
                                  fontSize: 12,
                                ),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),

            // Error action buttons
            if (!isUser && message.isError)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 12, right: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onRetry != null)
                      _ErrorActionChip(
                        icon: Icons.refresh,
                        label: 'Retry',
                        onTap: onRetry!,
                      ),
                    if (onRetry != null && onSettingsTap != null)
                      const SizedBox(width: 8),
                    if (onSettingsTap != null)
                      _ErrorActionChip(
                        icon: Icons.settings,
                        label: 'Settings',
                        onTap: onSettingsTap!,
                      ),
                  ],
                ),
              ),

            // Regenerate / Speak / Edit / Branch actions
            if (!message.isStreaming && !message.isError)
              Padding(
                padding: const EdgeInsets.only(top: 4, left: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!isUser && onRegenerate != null)
                      _BubbleAction(
                        icon: Icons.refresh,
                        label: 'Regenerate',
                        onTap: onRegenerate!,
                      ),
                    if (!isUser && onSpeak != null) ...[
                      if (onRegenerate != null) const SizedBox(width: 12),
                      _BubbleAction(
                        icon: Icons.volume_up_outlined,
                        label: 'Speak',
                        onTap: onSpeak!,
                      ),
                    ],
                    if (isUser && onEdit != null)
                      _BubbleAction(
                        icon: Icons.edit_outlined,
                        label: 'Edit',
                        onTap: onEdit!,
                      ),
                    if (onBranchFromHere != null) ...[
                      if ((!isUser &&
                              (onRegenerate != null || onSpeak != null)) ||
                          (isUser && onEdit != null))
                        const SizedBox(width: 12),
                      _BubbleAction(
                        icon: Icons.fork_right,
                        label: 'New chat from here',
                        onTap: onBranchFromHere!,
                      ),
                    ],
                  ],
                ),
              ),

            // Reactions
            if (message.reactions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 12, right: 12, top: 4),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  children: message.reactions.entries.map((entry) {
                    return GestureDetector(
                      onTap: () => onReactionChipTap?.call(entry.key),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.1),
                          ),
                        ),
                        child: Text(
                          '${entry.key} ${entry.value}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),

            // Timestamp / inference time
            if (!message.isStreaming)
              Padding(
                padding: const EdgeInsets.only(top: 2, left: 12, right: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (message.isPinned)
                      const Icon(Icons.push_pin, size: 10, color: Colors.amber),
                    if (message.isPinned) const SizedBox(width: 2),
                    Text(
                      _formatTime(message.timestamp),
                      style: TextStyle(fontSize: 10, color: Colors.grey[600]),
                    ),
                    if (!message.isUser && message.inferenceTimeMs != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        _formatInferenceTime(message.inferenceTimeMs!),
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.grey[600],
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildToolCalls() {
    final calls = message.parsedToolCalls;
    if (calls == null || calls.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: calls.map((call) {
          final name = call['name'] as String? ?? 'unknown';
          final status = call['status'] as String? ?? 'done';
          final progress = call['progress'] as String?;
          final progressPercent = (call['progressPercent'] as num?)?.toDouble();
          final isExecuting = status == 'executing';
          final hasProgress = isExecuting && progress != null;

          return Container(
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: isExecuting
                  ? const Color(0xFF6C63FF).withValues(alpha: 0.15)
                  : Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isExecuting
                    ? const Color(0xFF6C63FF).withValues(alpha: 0.3)
                    : Colors.white.withValues(alpha: 0.1),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isExecuting)
                      const SizedBox(
                        width: 10,
                        height: 10,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.5,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Color(0xFF6C63FF),
                          ),
                        ),
                      )
                    else
                      const Icon(
                        Icons.check_circle_outline,
                        size: 12,
                        color: Colors.green,
                      ),
                    const SizedBox(width: 4),
                    Text(
                      _formatToolName(name),
                      style: TextStyle(
                        fontSize: 11,
                        color: isExecuting
                            ? const Color(0xFF6C63FF)
                            : Colors.grey[400],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                if (hasProgress) ...[
                  const SizedBox(height: 4),
                  Text(
                    progress,
                    style: TextStyle(fontSize: 10, color: Colors.grey[500]),
                  ),
                  if (progressPercent != null) ...[
                    const SizedBox(height: 2),
                    LinearProgressIndicator(
                      value: progressPercent,
                      backgroundColor: Colors.grey[800],
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        Color(0xFF6C63FF),
                      ),
                      minHeight: 2,
                    ),
                  ],
                ],
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  String _formatToolName(String name) {
    return name
        .replaceAll('_', ' ')
        .split(' ')
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  Widget _buildStreamingIndicator() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              valueColor: AlwaysStoppedAnimation<Color>(
                message.isUser ? Colors.white70 : const Color(0xFF6C63FF),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            'Nova is typing...',
            style: TextStyle(
              fontSize: 11,
              color: Colors.grey[500],
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }

  String _formatTime(DateTime dt) {
    final now = DateTime.now();
    final isToday =
        now.year == dt.year && now.month == dt.month && now.day == dt.day;
    final timeStr =
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    if (isToday) return timeStr;
    final dateStr = '${dt.month}/${dt.day}/${dt.year.toString().substring(2)}';
    return '$dateStr $timeStr';
  }

  String _formatInferenceTime(int ms) {
    if (ms < 1000) return '${ms}ms';
    final seconds = ms / 1000;
    return '${seconds.toStringAsFixed(1)}s';
  }
}

class _CodeBlockCopyBuilder extends MarkdownElementBuilder {
  @override
  bool isBlockElement() => true;

  // visitText must return a widget: a registered `pre` builder skips the
  // default rich-text path, and a null child would drop the code.
  @override
  Widget? visitText(md.Text text, TextStyle? preferredStyle) =>
      Text(text.text, style: preferredStyle);

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final code = element.textContent.replaceFirst(RegExp(r'\n$'), '');
    final codeStyle =
        preferredStyle ??
        parentStyle ??
        const TextStyle(fontFamily: 'monospace', fontSize: 13);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: IconButton(
            tooltip: kCopyCodeTooltip,
            visualDensity: VisualDensity.compact,
            iconSize: 16,
            color: Colors.white70,
            icon: const Icon(Icons.copy),
            onPressed: () => _copyCodeBlock(context, code),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          child: Text(code, style: codeStyle),
        ),
      ],
    );
  }
}

Future<void> _copyCodeBlock(BuildContext context, String code) async {
  await Clipboard.setData(ClipboardData(text: code));
  if (!context.mounted) {
    return;
  }
  ScaffoldMessenger.maybeOf(context)
      ?.showSnackBar(const SnackBar(content: Text(kCodeCopiedMessage)));
}

class _BubbleAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _BubbleAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.grey[500]),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 11, color: Colors.grey[500])),
        ],
      ),
    );
  }
}

class _ErrorActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ErrorActionChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: const Color(0xFF6C63FF).withValues(alpha: 0.3),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: const Color(0xFF6C63FF)),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                color: Color(0xFF6C63FF),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
