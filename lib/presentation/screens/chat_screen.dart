import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/chat_repository.dart';
import '../../data/models.dart';
import '../cubits/chat_cubit.dart';
import '../widgets/message_bubble.dart';
import 'history_screen.dart';

/// Экран чата. [conversationId] — открыть старый диалог, иначе новый.
class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key, this.role = 'assistant', this.conversationId});

  final String role;
  final String? conversationId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) {
        final cubit = ChatCubit(context.read<ChatRepository>(), role: role)..checkServer();
        if (conversationId != null) cubit.openConversation(conversationId!);
        return cubit;
      },
      child: const _ChatView(),
    );
  }
}

class _ChatView extends StatefulWidget {
  const _ChatView();

  @override
  State<_ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<_ChatView> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send() => context.read<ChatCubit>().send(_input.text);

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<ChatCubit, ChatState>(
      // Поле очищается только после успешного ответа на отправленное сообщение.
      // При ошибке текст остаётся — его не нужно набирать заново.
      listenWhen: (prev, curr) => prev.status == ChatStatus.loading && curr.status == ChatStatus.success,
      listener: (context, state) => _input.clear(),
      child: BlocConsumer<ChatCubit, ChatState>(
      listenWhen: (prev, curr) => prev.messages != curr.messages,
      listener: (context, state) => _scrollToEnd(),
      builder: (context, state) {
        final cubit = context.read<ChatCubit>();
        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Мой AI-помощник'),
                Text(AiRole.titleOf(state.role), style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
            actions: [
              PopupMenuButton<String>(
                tooltip: 'Роль AI',
                icon: const Icon(Icons.theater_comedy_outlined),
                enabled: !state.isBusy,
                onSelected: cubit.setRole,
                itemBuilder: (_) => [
                  for (final r in AiRole.defaults)
                    CheckedPopupMenuItem(value: r.id, checked: r.id == state.role, child: Text(r.title)),
                ],
              ),
              IconButton(
                tooltip: 'История',
                icon: const Icon(Icons.history),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HistoryScreen())),
              ),
              IconButton(
                tooltip: 'Новый чат',
                icon: const Icon(Icons.add_comment_outlined),
                onPressed: state.isBusy ? null : cubit.newChat,
              ),
            ],
          ),
          body: Column(
            children: [
              _ServerBanner(state: state),
              Expanded(child: _messages(state, cubit)),
              _StatusBanner(state: state),
              _inputBar(state),
            ],
          ),
        );
      },
      ),
    );
  }

  Widget _messages(ChatState state, ChatCubit cubit) {
    if (state.messages.isEmpty) {
      if (state.status == ChatStatus.loading) return const Center(child: CircularProgressIndicator());
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.forum_outlined, size: 64, color: Theme.of(context).colorScheme.outline),
              const SizedBox(height: 12),
              const Text('Сообщений пока нет', style: TextStyle(fontSize: 18)),
              const SizedBox(height: 4),
              const Text('Задайте первый вопрос, например: «Что такое Flutter?»',
                  textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
            ],
          ),
        ),
      );
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      itemCount: state.messages.length,
      itemBuilder: (context, i) {
        final m = state.messages[i];
        return MessageBubble(message: m, onRetry: () => cubit.retry(m.id));
      },
    );
  }

  Widget _inputBar(ChatState state) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 5,
                maxLength: 2000,
                textInputAction: TextInputAction.newline,
                decoration: const InputDecoration(
                  hintText: 'Сообщение…',
                  border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(24))),
                  counterText: '',
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filled(
              tooltip: 'Отправить',
              // Пока ждём ответ, кнопка заблокирована — повторная отправка невозможна
              onPressed: state.isBusy ? null : _send,
              icon: state.isBusy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.send),
            ),
          ],
        ),
      ),
    );
  }
}

/// Плашка о режиме сервера
class _ServerBanner extends StatelessWidget {
  const _ServerBanner({required this.state});

  final ChatState state;

  @override
  Widget build(BuildContext context) {
    final (text, color) = switch (state.aiMode) {
      'mock' => ('Демо-режим: на сервере нет ключа AI', Colors.amber.shade100),
      'not_configured' => ('На сервере не указан ключ AI (GEMINI_API_KEY)', Colors.red.shade100),
      _ => (null, null),
    };
    if (text == null) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      color: color,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Text(text, style: const TextStyle(fontSize: 13, color: Colors.black87)),
    );
  }
}

/// Сообщение об ошибке над полем ввода: offline / timeout / error
class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.state});

  final ChatState state;

  @override
  Widget build(BuildContext context) {
    final icon = switch (state.status) {
      ChatStatus.offline => Icons.wifi_off,
      ChatStatus.timeout => Icons.timer_off_outlined,
      ChatStatus.error => Icons.error_outline,
      _ => null,
    };
    if (icon == null || state.errorMessage == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: scheme.errorContainer, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Icon(icon, size: 18, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(child: Text(state.errorMessage!, style: TextStyle(color: scheme.onErrorContainer))),
        ],
      ),
    );
  }
}
