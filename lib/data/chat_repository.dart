import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../core/chat_failure.dart';
import '../core/config.dart';
import 'models.dart';

/// Всё общение с Backend. Экраны и Cubit знают только этот интерфейс.
abstract interface class ChatRepository {
  /// Режим AI на сервере: openai / mock / not_configured
  Future<String> getAiMode();

  Future<List<AiRole>> getRoles();

  /// Потоковый ответ AI (Server-Sent Events)
  Stream<ChatStreamEvent> sendMessage({required String message, String? conversationId, required String role});

  Future<List<ConversationSummary>> getConversations();

  Future<Conversation> getConversation(String id);

  Future<void> deleteConversation(String id);
}

class ApiChatRepository implements ChatRepository {
  ApiChatRepository([Dio? dio])
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: AppConfig.apiUrl,
              connectTimeout: AppConfig.connectTimeout,
              receiveTimeout: const Duration(seconds: 15),
              contentType: Headers.jsonContentType,
            ));

  final Dio _dio;

  @override
  Future<String> getAiMode() => _guard(() async {
        final res = await _dio.get<Map<String, dynamic>>('/health');
        return res.data!['aiMode'] as String? ?? 'unknown';
      });

  @override
  Future<List<AiRole>> getRoles() => _guard(() async {
        final res = await _dio.get<Map<String, dynamic>>('/api/roles');
        return [for (final r in res.data!['roles'] as List) AiRole.fromJson(r as Map<String, dynamic>)];
      });

  @override
  Stream<ChatStreamEvent> sendMessage({required String message, String? conversationId, required String role}) async* {
    final Response<ResponseBody> res;
    try {
      res = await _dio.post<ResponseBody>(
        '/api/chat/stream',
        data: {'message': message, 'conversationId': ?conversationId, 'role': role},
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: AppConfig.streamIdleTimeout,
          validateStatus: (s) => s != null && s < 600,
        ),
      );
    } catch (e) {
      throw _toFailure(e);
    }

    // Ошибка проверки или лимит — сервер присылает обычный JSON, а не поток
    if (res.statusCode != 200) {
      final body = await utf8.decodeStream(res.data!.stream);
      throw _fromStatus(res.statusCode!, _messageFrom(body));
    }

    // Разбор Server-Sent Events: строки "event: ..." и "data: ..."
    String? event;
    try {
      final lines = res.data!.stream
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(AppConfig.streamIdleTimeout);
      await for (final line in lines) {
        if (line.startsWith('event: ')) {
          event = line.substring(7);
        } else if (line.startsWith('data: ')) {
          final data = jsonDecode(line.substring(6)) as Map<String, dynamic>;
          switch (event) {
            case 'meta':
              yield StreamStarted(data['conversationId'] as String);
            case 'delta':
              yield StreamDelta(data['text'] as String);
            case 'done':
              yield StreamDone(data['reply'] as String);
              return;
            case 'error':
              throw _fromCode(data['code'] as String?, data['message'] as String? ?? 'Ошибка AI');
          }
        }
      }
    } on ChatFailure {
      rethrow;
    } catch (e) {
      throw _toFailure(e);
    }
    throw const ChatFailure(FailureKind.server, 'Соединение прервалось. Попробуйте ещё раз.');
  }

  @override
  Future<List<ConversationSummary>> getConversations() => _guard(() async {
        final res = await _dio.get<Map<String, dynamic>>('/api/conversations');
        return [
          for (final c in res.data!['conversations'] as List) ConversationSummary.fromJson(c as Map<String, dynamic>),
        ];
      });

  @override
  Future<Conversation> getConversation(String id) => _guard(() async {
        final res = await _dio.get<Map<String, dynamic>>('/api/conversations/$id');
        return Conversation.fromJson(res.data!['conversation'] as Map<String, dynamic>);
      });

  @override
  Future<void> deleteConversation(String id) => _guard(() => _dio.delete<void>('/api/conversations/$id'));

  // ---------- Ошибки: всё превращается в ChatFailure с понятным текстом ----------

  Future<T> _guard<T>(Future<T> Function() request) async {
    try {
      return await request();
    } catch (e) {
      throw _toFailure(e);
    }
  }

  ChatFailure _toFailure(Object e) {
    debugPrint('[chat] $e');
    if (e is ChatFailure) return e;
    if (e is TimeoutException) return ChatFailure.timeout;
    if (e is SocketException) return ChatFailure.offline;
    if (e is DioException) {
      switch (e.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return ChatFailure.timeout;
        case DioExceptionType.connectionError:
          return ChatFailure.offline;
        case DioExceptionType.badResponse:
          final data = e.response?.data;
          return _fromStatus(e.response?.statusCode ?? 0, data is Map ? _messageFrom(data) : null);
        default:
          if (e.error is SocketException) return ChatFailure.offline;
      }
    }
    return const ChatFailure(FailureKind.unknown, 'Что-то пошло не так.');
  }

  ChatFailure _fromStatus(int status, String? message) => switch (status) {
        400 || 413 => ChatFailure(FailureKind.validation, message ?? 'Неверный запрос.'),
        404 => ChatFailure(FailureKind.validation, message ?? 'Не найдено.'),
        429 => ChatFailure(FailureKind.rateLimited, message ?? 'Слишком много запросов. Подождите минуту.'),
        504 => ChatFailure(FailureKind.timeout, message ?? ChatFailure.timeout.message),
        _ => ChatFailure(FailureKind.server, message ?? 'Ошибка сервера ($status). Попробуйте позже.'),
      };

  ChatFailure _fromCode(String? code, String message) => switch (code) {
        'AI_TIMEOUT' => ChatFailure(FailureKind.timeout, message),
        'AI_RATE_LIMITED' || 'RATE_LIMITED' => ChatFailure(FailureKind.rateLimited, message),
        _ => ChatFailure(FailureKind.server, message),
      };

  /// Достать error.message из JSON ответа сервера
  String? _messageFrom(Object? body) {
    try {
      final map = body is String ? jsonDecode(body) : body;
      return ((map as Map)['error'] as Map?)?['message'] as String?;
    } catch (_) {
      return null;
    }
  }
}
