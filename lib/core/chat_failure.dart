/// Тип ошибки — от него зависит, что показать пользователю
enum FailureKind {
  /// Нет интернета / сервер недоступен
  offline,

  /// Превышено время ожидания
  timeout,

  /// Слишком много запросов (429)
  rateLimited,

  /// Неверные данные (400)
  validation,

  /// Ошибка сервера или AI (5xx)
  server,

  unknown,
}

/// Ошибка с понятным пользователю текстом
class ChatFailure implements Exception {
  final FailureKind kind;
  final String message;

  const ChatFailure(this.kind, this.message);

  /// Временная ошибка — сообщение имеет смысл отправить повторно
  bool get canRetry => kind != FailureKind.validation;

  static const offline = ChatFailure(FailureKind.offline, 'Нет соединения с сервером. Проверьте интернет.');
  static const timeout = ChatFailure(FailureKind.timeout, 'Сервер слишком долго отвечает. Попробуйте ещё раз.');

  @override
  String toString() => 'ChatFailure($kind, $message)';
}
