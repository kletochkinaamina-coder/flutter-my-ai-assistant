import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/chat_failure.dart';
import '../../data/chat_repository.dart';
import '../../data/models.dart';

/// Состояния экрана чата из задания
enum ChatStatus {
  /// Нет сообщений
  empty,

  /// Ждём ответ AI (или грузим старый диалог)
  loading,

  /// Ответ получен
  success,

  /// Ошибка сервера / AI
  error,

  /// Нет интернета или сервер недоступен
  offline,

  /// Превышено время ожидания
  timeout,
}

class ChatState extends Equatable {
  final String? conversationId;
  final String role;
  final List<ChatMessage> messages;
  final ChatStatus status;
  final String? errorMessage;

  /// Режим AI на сервере: openai / mock / not_configured
  final String? aiMode;

  const ChatState({
    this.conversationId,
    this.role = 'assistant',
    this.messages = const [],
    this.status = ChatStatus.empty,
    this.errorMessage,
    this.aiMode,
  });

  /// Пока ждём ответ — отправлять нельзя
  bool get isBusy => status == ChatStatus.loading;

  ChatState copyWith({
    String? conversationId,
    String? role,
    List<ChatMessage>? messages,
    ChatStatus? status,
    String? Function()? errorMessage,
    String? aiMode,
  }) =>
      ChatState(
        conversationId: conversationId ?? this.conversationId,
        role: role ?? this.role,
        messages: messages ?? this.messages,
        status: status ?? this.status,
        errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
        aiMode: aiMode ?? this.aiMode,
      );

  @override
  List<Object?> get props => [conversationId, role, messages, status, errorMessage, aiMode];
}

class ChatCubit extends Cubit<ChatState> {
  ChatCubit(this._repository, {String role = 'assistant'}) : super(ChatState(role: role));

  final ChatRepository _repository;
  StreamSubscription<ChatStreamEvent>? _subscription;
  int _counter = 0;

  String _nextId() => 'local_${DateTime.now().microsecondsSinceEpoch}_${_counter++}';

  Future<void> checkServer() async {
    try {
      emit(state.copyWith(aiMode: await _repository.getAiMode()));
    } on ChatFailure {
      emit(state.copyWith(aiMode: 'unreachable'));
    }
  }

  /// Открыть старый диалог из истории
  Future<void> openConversation(String id) async {
    emit(state.copyWith(status: ChatStatus.loading, conversationId: id, errorMessage: () => null));
    try {
      final conv = await _repository.getConversation(id);
      emit(state.copyWith(
        role: conv.role,
        messages: conv.messages,
        status: conv.messages.isEmpty ? ChatStatus.empty : ChatStatus.success,
      ));
    } on ChatFailure catch (f) {
      emit(state.copyWith(status: _statusFor(f), errorMessage: () => f.message));
    }
  }

  void setRole(String role) => emit(state.copyWith(role: role));

  /// Новый чат с выбранной ролью
  void newChat() {
    _subscription?.cancel();
    emit(ChatState(role: state.role, aiMode: state.aiMode));
  }

  /// Отправить сообщение. Пока ждём ответ — повторная отправка запрещена.
  Future<void> send(String text) async {
    final message = text.trim();
    if (message.isEmpty || state.isBusy) return;

    final userMsg = ChatMessage(id: _nextId(), fromUser: true, text: message, time: DateTime.now(), status: MessageStatus.sending);
    final aiMsg = ChatMessage(id: _nextId(), fromUser: false, text: '', time: DateTime.now(), status: MessageStatus.streaming);

    emit(state.copyWith(
      // старые неудачные сообщения убираем, чтобы не путаться
      messages: [...state.messages.where((m) => m.status != MessageStatus.failed), userMsg, aiMsg],
      status: ChatStatus.loading,
      errorMessage: () => null,
    ));

    final done = Completer<void>();
    _subscription = _repository
        .sendMessage(message: message, conversationId: state.conversationId, role: state.role)
        .listen(
      (event) {
        switch (event) {
          case StreamStarted(:final conversationId):
            emit(state.copyWith(conversationId: conversationId));
          case StreamDelta(:final text):
            _update(aiMsg.id, (m) => m.copyWith(text: m.text + text)); // ответ появляется постепенно
          case StreamDone(:final reply):
            _update(userMsg.id, (m) => m.copyWith(status: MessageStatus.sent));
            _update(aiMsg.id, (m) => m.copyWith(text: reply, status: MessageStatus.sent));
            emit(state.copyWith(status: ChatStatus.success));
        }
      },
      onError: (Object e) {
        final f = e is ChatFailure ? e : const ChatFailure(FailureKind.unknown, 'Что-то пошло не так.');
        // Ответа нет: убираем пустой пузырь AI, а сообщение пользователя сохраняем
        // с пометкой «не отправлено» — его можно повторить
        emit(state.copyWith(
          messages: [
            for (final m in state.messages)
              if (m.id == userMsg.id) m.copyWith(status: MessageStatus.failed) else if (m.id != aiMsg.id) m,
          ],
          status: _statusFor(f),
          errorMessage: () => f.message,
        ));
        if (!done.isCompleted) done.complete();
      },
      onDone: () {
        if (!done.isCompleted) done.complete();
      },
      cancelOnError: true,
    );
    return done.future;
  }

  /// Повторить неудачное сообщение
  Future<void> retry(String messageId) async {
    final failed = state.messages.where((m) => m.id == messageId && m.status == MessageStatus.failed).firstOrNull;
    if (failed == null || state.isBusy) return;
    emit(state.copyWith(messages: state.messages.where((m) => m.id != messageId).toList()));
    await send(failed.text);
  }

  void _update(String id, ChatMessage Function(ChatMessage) change) {
    emit(state.copyWith(messages: [for (final m in state.messages) m.id == id ? change(m) : m]));
  }

  ChatStatus _statusFor(ChatFailure f) => switch (f.kind) {
        FailureKind.offline => ChatStatus.offline,
        FailureKind.timeout => ChatStatus.timeout,
        _ => ChatStatus.error,
      };

  @override
  Future<void> close() {
    _subscription?.cancel();
    return super.close();
  }
}
