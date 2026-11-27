import 'package:flutter/material.dart';

import '../../data/models.dart';
import 'typing_indicator.dart';

String formatTime(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Пузырь сообщения: справа — пользователь, слева — AI
class MessageBubble extends StatelessWidget {
  const MessageBubble({super.key, required this.message, this.onRetry});

  final ChatMessage message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mine = message.fromUser;
    final failed = message.status == MessageStatus.failed;

    final Widget content = message.status == MessageStatus.streaming && message.text.isEmpty
        ? const TypingIndicator() // индикатор набора ответа
        : SelectableText(
            message.text,
            style: TextStyle(color: mine ? scheme.onPrimary : scheme.onSurface, fontSize: 15),
          );

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
        child: Column(
          crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: failed
                    ? scheme.errorContainer
                    : mine
                        ? scheme.primary
                        : scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(mine ? 18 : 4),
                  bottomRight: Radius.circular(mine ? 4 : 18),
                ),
              ),
              child: failed
                  ? Text(message.text, style: TextStyle(color: scheme.onErrorContainer, fontSize: 15))
                  : content,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              // Wrap: на узком экране кнопка «Повторить» переносится, а не вылезает за край
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    switch (message.status) {
                      MessageStatus.sending => 'Отправка…',
                      MessageStatus.failed => 'Не отправлено',
                      _ => formatTime(message.time),
                    },
                    style: TextStyle(fontSize: 11, color: failed ? scheme.error : Colors.grey),
                  ),
                  if (failed && onRetry != null)
                    TextButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('Повторить'),
                      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
