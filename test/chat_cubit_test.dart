import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_ai_assistant/core/chat_failure.dart';
import 'package:my_ai_assistant/data/models.dart';
import 'package:my_ai_assistant/presentation/cubits/chat_cubit.dart';

import 'fake_repository.dart';

void main() {
  late FakeChatRepository repo;
  late ChatCubit cubit;

  setUp(() {
    repo = FakeChatRepository();
    cubit = ChatCubit(repo, role: 'programmer');
  });

  tearDown(() => cubit.close());

  test('Empty в начале', () => expect(cubit.state.status, ChatStatus.empty));

  test('Success: вопрос и ответ AI, id диалога запомнен, роль передана', () async {
    await cubit.send('  Что такое Flutter?  ');

    expect(cubit.state.status, ChatStatus.success);
    expect(cubit.state.conversationId, 'conv_test');
    expect(cubit.state.messages.map((m) => m.text), ['Что такое Flutter?', 'Flutter — это UI-фреймворк.']);
    expect(cubit.state.messages.every((m) => m.status == MessageStatus.sent), true);
    expect(repo.sent, ['programmer: Что такое Flutter?']);
  });

  test('Loading: пока ждём ответ, повторная отправка игнорируется', () async {
    repo.holdReply = Completer();
    final first = cubit.send('Первый');
    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.status, ChatStatus.loading);
    expect(cubit.state.isBusy, true);
    await cubit.send('Второй'); // должно быть проигнорировано

    repo.holdReply!.complete();
    await first;
    expect(repo.sent, ['programmer: Первый']);
  });

  test('Offline: сообщение сохраняется с пометкой failed, пустой ответ AI убран', () async {
    repo.failNext = ChatFailure.offline;
    await cubit.send('Привет');

    expect(cubit.state.status, ChatStatus.offline);
    expect(cubit.state.errorMessage, ChatFailure.offline.message);
    expect(cubit.state.messages.single.text, 'Привет');
    expect(cubit.state.messages.single.status, MessageStatus.failed);
  });

  test('Timeout -> состояние timeout', () async {
    repo.failNext = ChatFailure.timeout;
    await cubit.send('Привет');
    expect(cubit.state.status, ChatStatus.timeout);
  });

  test('Повтор неудачного сообщения', () async {
    repo.failNext = const ChatFailure(FailureKind.server, 'Ошибка сервера');
    await cubit.send('Привет');
    expect(cubit.state.status, ChatStatus.error);

    await cubit.retry(cubit.state.messages.single.id);

    expect(cubit.state.status, ChatStatus.success);
    expect(cubit.state.messages.length, 2);
    expect(repo.sent, ['programmer: Привет', 'programmer: Привет']);
  });

  test('Пустое сообщение не отправляется', () async {
    await cubit.send('   ');
    expect(repo.sent, isEmpty);
  });

  test('Открытие старого диалога загружает сообщения и роль', () async {
    await cubit.openConversation('conv_old');
    expect(cubit.state.role, 'teacher');
    expect(cubit.state.messages.length, 2);
    expect(cubit.state.status, ChatStatus.success);
  });
}
