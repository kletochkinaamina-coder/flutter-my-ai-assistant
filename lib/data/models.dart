import 'package:equatable/equatable.dart';

/// Состояние отдельного сообщения в чате
enum MessageStatus { sent, sending, streaming, failed }

class ChatMessage extends Equatable {
  final String id;
  final bool fromUser;
  final String text;
  final DateTime time;
  final MessageStatus status;

  const ChatMessage({
    required this.id,
    required this.fromUser,
    required this.text,
    required this.time,
    this.status = MessageStatus.sent,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json, int index) => ChatMessage(
        id: 'srv_$index',
        fromUser: json['role'] == 'user',
        text: json['content'] as String? ?? '',
        time: DateTime.tryParse(json['createdAt'] as String? ?? '')?.toLocal() ?? DateTime.now(),
      );

  ChatMessage copyWith({String? text, MessageStatus? status}) =>
      ChatMessage(id: id, fromUser: fromUser, text: text ?? this.text, time: time, status: status ?? this.status);

  @override
  List<Object?> get props => [id, fromUser, text, time, status];
}

/// Диалог в списке истории
class ConversationSummary extends Equatable {
  final String id;
  final String title;
  final String role;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int messageCount;
  final String lastMessage;

  const ConversationSummary({
    required this.id,
    required this.title,
    required this.role,
    required this.createdAt,
    required this.updatedAt,
    required this.messageCount,
    this.lastMessage = '',
  });

  factory ConversationSummary.fromJson(Map<String, dynamic> json) => ConversationSummary(
        id: json['id'] as String,
        title: json['title'] as String? ?? 'Чат',
        role: json['role'] as String? ?? 'assistant',
        createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
        updatedAt: DateTime.parse(json['updatedAt'] as String).toLocal(),
        messageCount: json['messageCount'] as int? ?? 0,
        lastMessage: json['lastMessage'] as String? ?? '',
      );

  @override
  List<Object?> get props => [id, title, role, createdAt, updatedAt, messageCount, lastMessage];
}

/// Полный диалог (при открытии из истории)
class Conversation {
  final String id;
  final String role;
  final List<ChatMessage> messages;

  const Conversation({required this.id, required this.role, required this.messages});

  factory Conversation.fromJson(Map<String, dynamic> json) => Conversation(
        id: json['id'] as String,
        role: json['role'] as String? ?? 'assistant',
        messages: [
          for (final (i, m) in (json['messages'] as List).indexed) ChatMessage.fromJson(m as Map<String, dynamic>, i),
        ],
      );
}

/// Роль AI-помощника
class AiRole extends Equatable {
  final String id;
  final String title;
  final String description;

  const AiRole(this.id, this.title, this.description);

  factory AiRole.fromJson(Map<String, dynamic> json) =>
      AiRole(json['id'] as String, json['title'] as String, json['description'] as String? ?? '');

  /// Роли по умолчанию — если сервер недоступен, выбор всё равно работает
  static const defaults = [
    AiRole('assistant', 'Универсальный помощник', 'Отвечает на любые вопросы'),
    AiRole('teacher', 'Преподаватель', 'Объясняет простыми словами с примерами'),
    AiRole('programmer', 'Программист', 'Помогает с кодом на Flutter, Dart и не только'),
    AiRole('translator', 'Переводчик', 'Переводит между русским, казахским и английским'),
    AiRole('consultant', 'Консультант', 'Помогает принять решение и составить план'),
  ];

  static String titleOf(String id) =>
      defaults.firstWhere((r) => r.id == id, orElse: () => const AiRole('', 'Помощник', '')).title;

  @override
  List<Object?> get props => [id, title, description];
}

/// Событие потокового ответа
sealed class ChatStreamEvent {
  const ChatStreamEvent();
}

class StreamStarted extends ChatStreamEvent {
  final String conversationId;
  const StreamStarted(this.conversationId);
}

class StreamDelta extends ChatStreamEvent {
  final String text;
  const StreamDelta(this.text);
}

class StreamDone extends ChatStreamEvent {
  final String reply;
  const StreamDone(this.reply);
}
