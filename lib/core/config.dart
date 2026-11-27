/// Адрес Backend-сервера.
/// 10.0.2.2 — это «localhost компьютера» изнутри Android-эмулятора.
/// Для телефона или другого сервера: flutter run --dart-define=API_URL=http://192.168.1.5:3000
///
/// Ключа AI (Gemini/OpenAI) здесь НЕТ и быть не должно — он хранится только на сервере.
class AppConfig {
  AppConfig._();

  static const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'http://10.0.2.2:3000');

  static const connectTimeout = Duration(seconds: 10);

  /// Сколько ждать следующий кусок ответа AI
  static const streamIdleTimeout = Duration(seconds: 40);
}
