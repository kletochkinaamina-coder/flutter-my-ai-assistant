import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_ai_assistant/core/chat_failure.dart';
import 'package:my_ai_assistant/data/models.dart';
import 'package:my_ai_assistant/main.dart';

import 'fake_repository.dart';

/// Экран как у телефона (по умолчанию в тестах 800x600)
void phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
}

/// Прокрутить экран до элемента и нажать на него
Future<void> scrollAndTap(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(finder); // элемент построен, но может быть за краем экрана
  await tester.pumpAndSettle();
  await tester.tap(finder);
}

void main() {
  testWidgets('Welcome -> выбор роли -> чат -> вопрос и ответ, поле очищено', (tester) async {
    phoneSize(tester);
    final repo = FakeChatRepository();
    await tester.pumpWidget(MyAiAssistantApp(repository: repo));

    expect(find.text('Мой AI-помощник'), findsOneWidget);
    await scrollAndTap(tester, find.text('Переводчик'));
    await tester.pump();
    await scrollAndTap(tester, find.text('Начать общение'));
    await tester.pumpAndSettle();

    expect(find.text('Сообщений пока нет'), findsOneWidget); // Empty
    await tester.enterText(find.byType(TextField), 'Что такое Flutter?');
    await tester.tap(find.byTooltip('Отправить'));
    await tester.pumpAndSettle();

    expect(find.text('Что такое Flutter?'), findsOneWidget);
    expect(find.text('Flutter — это UI-фреймворк.'), findsOneWidget);
    expect(repo.sent, ['translator: Что такое Flutter?']);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
  });

  testWidgets('Ошибка сети: плашка Offline, текст остаётся в поле, «Повторить» отправляет снова', (tester) async {
    phoneSize(tester);
    final repo = FakeChatRepository()..failNext = ChatFailure.offline;
    await tester.pumpWidget(MyAiAssistantApp(repository: repo));
    await scrollAndTap(tester, find.text('Начать общение'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Привет');
    await tester.tap(find.byTooltip('Отправить'));
    await tester.pumpAndSettle();

    expect(find.text(ChatFailure.offline.message), findsOneWidget);
    expect(find.text('Не отправлено'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Привет');

    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();

    expect(find.text('Flutter — это UI-фреймворк.'), findsOneWidget);
    expect(find.text('Не отправлено'), findsNothing);
  });

  testWidgets('История: дата создания, открытие и удаление диалога', (tester) async {
    phoneSize(tester);
    final repo = FakeChatRepository()
      ..conversations.add(ConversationSummary(
        id: 'conv_1',
        title: 'Про Flutter',
        role: 'teacher',
        createdAt: DateTime(2026, 11, 1, 10, 5),
        updatedAt: DateTime(2026, 11, 1, 10, 6),
        messageCount: 2,
      ));
    await tester.pumpWidget(MyAiAssistantApp(repository: repo));
    await scrollAndTap(tester, find.text('История диалогов'));
    await tester.pumpAndSettle();

    expect(find.text('Про Flutter'), findsOneWidget);
    expect(find.textContaining('01.11.2026 10:05'), findsOneWidget);

    // Открыть
    await tester.tap(find.text('Про Flutter'));
    await tester.pumpAndSettle();
    expect(find.text('Старый ответ'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Удалить с подтверждением
    await tester.tap(find.byTooltip('Удалить'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Удалить'));
    await tester.pumpAndSettle();
    expect(find.text('Диалогов пока нет'), findsOneWidget);
  });
}
