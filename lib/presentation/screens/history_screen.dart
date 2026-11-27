import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/chat_repository.dart';
import '../../data/models.dart';
import '../cubits/history_cubit.dart';
import '../widgets/message_bubble.dart';
import 'chat_screen.dart';

String formatDate(DateTime t) =>
    '${t.day.toString().padLeft(2, '0')}.${t.month.toString().padLeft(2, '0')}.${t.year} ${formatTime(t)}';

/// История диалогов: открыть, удалить, создать новый
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => HistoryCubit(context.read<ChatRepository>())..load(),
      child: BlocBuilder<HistoryCubit, HistoryState>(
        builder: (context, state) {
          final cubit = context.read<HistoryCubit>();
          return Scaffold(
            appBar: AppBar(title: const Text('История диалогов')),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: () => _open(context, null),
              icon: const Icon(Icons.add),
              label: const Text('Новый чат'),
            ),
            body: RefreshIndicator(
              onRefresh: cubit.load,
              child: switch (state) {
                HistoryLoading() => const Center(child: CircularProgressIndicator()),
                HistoryEmpty() => _centered(const [
                    Icon(Icons.chat_bubble_outline, size: 56, color: Colors.grey),
                    SizedBox(height: 12),
                    Text('Диалогов пока нет'),
                  ]),
                HistoryError(:final message) => _centered([
                    const Icon(Icons.cloud_off, size: 56, color: Colors.redAccent),
                    const SizedBox(height: 12),
                    Text(message, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton.icon(onPressed: cubit.load, icon: const Icon(Icons.refresh), label: const Text('Повторить')),
                  ]),
                HistoryLoaded(:final conversations) => ListView.separated(
                    padding: const EdgeInsets.only(bottom: 88),
                    itemCount: conversations.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) => _tile(context, conversations[i]),
                  ),
              },
            ),
          );
        },
      ),
    );
  }

  Widget _tile(BuildContext context, ConversationSummary c) {
    return Dismissible(
      key: ValueKey(c.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: Colors.red,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      confirmDismiss: (_) => _confirmDelete(context, c),
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.chat_outlined)),
        title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          '${AiRole.titleOf(c.role)} · ${c.messageCount} сообщ.\nСоздан: ${formatDate(c.createdAt)}',
        ),
        isThreeLine: true,
        trailing: IconButton(
          tooltip: 'Удалить',
          icon: const Icon(Icons.delete_outline),
          onPressed: () => _confirmDelete(context, c),
        ),
        onTap: () => _open(context, c.id),
      ),
    );
  }

  Future<bool> _confirmDelete(BuildContext context, ConversationSummary c) async {
    final cubit = context.read<HistoryCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить диалог?'),
        content: Text('«${c.title}» будет удалён без возможности восстановления.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить')),
        ],
      ),
    );
    if (ok != true) return false;
    final error = await cubit.delete(c.id);
    if (error != null) messenger.showSnackBar(SnackBar(content: Text(error)));
    return error == null;
  }

  Future<void> _open(BuildContext context, String? id) async {
    final cubit = context.read<HistoryCubit>();
    await Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(conversationId: id)));
    cubit.load(); // после возврата список мог измениться
  }

  Widget _centered(List<Widget> children) => ListView(
        children: [
          const SizedBox(height: 120),
          Padding(padding: const EdgeInsets.all(24), child: Column(children: children)),
        ],
      );
}
