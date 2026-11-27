import 'dotenv/config';

/** Все настройки берутся из .env (файл не попадает в Git) */
export const config = {
  port: Number(process.env.PORT ?? 3000),

  /**
   * Провайдер AI: gemini (бесплатный ключ Google AI Studio) или openai.
   * Gemini поддерживает формат OpenAI, поэтому код один и тот же — меняются адрес, ключ и модель.
   */
  aiProvider: (process.env.AI_PROVIDER ?? 'gemini').toLowerCase(),

  geminiApiKey: process.env.GEMINI_API_KEY ?? '',
  geminiModel: process.env.GEMINI_MODEL ?? 'gemini-flash-lite-latest',

  openaiApiKey: process.env.OPENAI_API_KEY ?? '',
  openaiModel: process.env.OPENAI_MODEL ?? 'gpt-5.4-mini',
  openaiTimeoutMs: Number(process.env.OPENAI_TIMEOUT_MS ?? 30000),

  /**
   * Демо-режим без ключа: ответы генерирует сервер (для проверки интерфейса).
   * Включается ТОЛЬКО явно: MOCK_AI=true. Без ключа и без этого флага сервер
   * честно отвечает «AI не настроен».
   */
  mockAi: process.env.MOCK_AI === 'true',

  /** Сколько последних сообщений диалога отправлять в OpenAI (контекст) */
  contextMessages: Number(process.env.CONTEXT_MESSAGES ?? 20),

  /** Ограничение количества запросов к /api/chat с одного IP */
  rateLimitPerMinute: Number(process.env.RATE_LIMIT_PER_MINUTE ?? 20),

  /** Токен для панели администратора */
  adminToken: process.env.ADMIN_TOKEN ?? '',

  dataFile: process.env.DATA_FILE ?? 'data/conversations.json',
  logFile: process.env.LOG_FILE ?? 'logs/requests.log',
};
