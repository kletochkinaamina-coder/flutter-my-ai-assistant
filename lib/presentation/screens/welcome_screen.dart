import 'package:flutter/material.dart';

import '../../data/models.dart';
import 'chat_screen.dart';
import 'history_screen.dart';

/// Экран приветствия: логотип, возможности, выбор роли, «Начать общение»
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  String _role = 'assistant';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          children: [
            Center(
              child: Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(28)),
                child: Icon(Icons.auto_awesome, size: 52, color: scheme.onPrimaryContainer),
              ),
            ),
            const SizedBox(height: 20),
            Text('Мой AI-помощник',
                textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text(
              'Задавайте вопросы искусственному интеллекту и получайте ответы в реальном времени',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            for (final (icon, text) in [
              (Icons.bolt, 'Ответ появляется постепенно, по мере генерации'),
              (Icons.history, 'История диалогов сохраняется на сервере'),
              (Icons.theater_comedy_outlined, 'Пять ролей: от преподавателя до переводчика'),
              (Icons.lock_outline, 'Ключ AI (Gemini) хранится только на сервере'),
            ])
              ListTile(dense: true, leading: Icon(icon, color: scheme.primary), title: Text(text)),
            const SizedBox(height: 16),
            Text('Роль помощника', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in AiRole.defaults)
                  ChoiceChip(
                    label: Text(r.title),
                    selected: _role == r.id,
                    onSelected: (_) => setState(() => _role = r.id),
                  ),
              ],
            ),
            const SizedBox(height: 28),
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ChatScreen(role: _role)),
                ),
                icon: const Icon(Icons.chat_bubble_outline),
                label: const Text('Начать общение', style: TextStyle(fontSize: 16)),
              ),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HistoryScreen())),
              icon: const Icon(Icons.history),
              label: const Text('История диалогов'),
            ),
          ],
        ),
      ),
    );
  }
}
