import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_ai_assistant/core/chat_failure.dart';
import 'package:my_ai_assistant/data/chat_repository.dart';
import 'package:my_ai_assistant/data/models.dart';

/// Адаптер Dio, который вместо сети отдаёт заранее заготовленный ответ
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.status, this.body, {this.contentType = 'text/event-stream'});

  final int status;
  final String body;
  final String contentType;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    lastRequest = options;
    return ResponseBody.fromString(body, status, headers: {
      Headers.contentTypeHeader: [contentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

ApiChatRepository repoWith(FakeAdapter adapter) =>
    ApiChatRepository(Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = adapter);

void main() {
  test('SSE: события meta/delta/done превращаются в StreamStarted/Delta/Done', () async {
    const sse = 'event: meta\ndata: {"conversationId":"conv_1"}\n\n'
        'event: delta\ndata: {"text":"При"}\n\n'
        'event: delta\ndata: {"text":"вет"}\n\n'
        'event: done\ndata: {"reply":"Привет"}\n\n';
    final adapter = FakeAdapter(200, sse);

    final events = await repoWith(adapter).sendMessage(message: 'hi', role: 'teacher').toList();

    expect(events[0], isA<StreamStarted>());
    expect((events[1] as StreamDelta).text + (events[2] as StreamDelta).text, 'Привет');
    expect((events.last as StreamDone).reply, 'Привет');
    // В запросе нет ключа OpenAI — только сообщение и роль
    expect(adapter.lastRequest!.data, {'message': 'hi', 'role': 'teacher'});
  });

  test('SSE: событие error -> ChatFailure с текстом сервера', () async {
    const sse = 'event: meta\ndata: {"conversationId":"c"}\n\n'
        'event: error\ndata: {"code":"AI_TIMEOUT","message":"AI слишком долго отвечает."}\n\n';

    expect(
      repoWith(FakeAdapter(200, sse)).sendMessage(message: 'hi', role: 'assistant').toList(),
      throwsA(isA<ChatFailure>()
          .having((f) => f.kind, 'kind', FailureKind.timeout)
          .having((f) => f.message, 'message', 'AI слишком долго отвечает.')),
    );
  });

  test('429 от сервера -> rateLimited с понятным текстом', () async {
    final body = jsonEncode({
      'success': false,
      'error': {'code': 'RATE_LIMITED', 'message': 'Слишком много сообщений. Подождите минуту.'},
    });

    expect(
      repoWith(FakeAdapter(429, body, contentType: 'application/json')).sendMessage(message: 'hi', role: 'assistant').toList(),
      throwsA(isA<ChatFailure>().having((f) => f.kind, 'kind', FailureKind.rateLimited)),
    );
  });

  test('История: JSON сервера -> модели', () async {
    final body = jsonEncode({
      'success': true,
      'conversations': [
        {'id': 'conv_1', 'title': 'Про Flutter', 'role': 'teacher', 'createdAt': '2026-11-01T10:00:00Z',
          'updatedAt': '2026-11-01T10:05:00Z', 'messageCount': 4},
      ],
    });
    final list = await repoWith(FakeAdapter(200, body, contentType: 'application/json')).getConversations();
    expect(list.single.title, 'Про Flutter');
    expect(list.single.messageCount, 4);
  });
}
