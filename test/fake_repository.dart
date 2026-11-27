import 'dart:async';

import 'package:my_ai_assistant/core/chat_failure.dart';
import 'package:my_ai_assistant/data/chat_repository.dart';
import 'package:my_ai_assistant/data/models.dart';

/// Поддельный репозиторий: отвечает без сервера, умеет имитировать ошибки
class FakeChatRepository implements ChatRepository {
  ChatFailure? failNext; // следующая отправка упадёт с этой ошибкой
  Completer<void>? holdReply; // если задан — ответ ждёт, пока его не завершат
  final sent = <String>[];
  final List<ConversationSummary> conversations = [];

  @override
  Future<String> getAiMode() async => 'openai';

  @override
  Future<List<AiRole>> getRoles() async => AiRole.defaults;

  @override
  Stream<ChatStreamEvent> sendMessage({required String message, String? conversationId, required String role}) async* {
    sent.add('$role: $message');
    if (holdReply != null) await holdReply!.future;
    final failure = failNext;
    if (failure != null) {
      failNext = null;
      throw failure;
    }
    yield StreamStarted(conversationId ?? 'conv_test');
    yield const StreamDelta('Flutter — это ');
    yield const StreamDelta('UI-фреймворк.');
    yield const StreamDone('Flutter — это UI-фреймворк.');
  }

  @override
  Future<List<ConversationSummary>> getConversations() async => List.of(conversations);

  @override
  Future<Conversation> getConversation(String id) async => Conversation(
        id: id,
        role: 'teacher',
        messages: [
          ChatMessage(id: '1', fromUser: true, text: 'Старый вопрос', time: DateTime(2026, 11, 1, 10, 5)),
          ChatMessage(id: '2', fromUser: false, text: 'Старый ответ', time: DateTime(2026, 11, 1, 10, 6)),
        ],
      );

  @override
  Future<void> deleteConversation(String id) async => conversations.removeWhere((c) => c.id == id);
}
