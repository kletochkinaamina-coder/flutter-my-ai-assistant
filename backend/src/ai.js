import OpenAI from 'openai';

import { ApiError } from './errors.js';

/**
 * Клиент AI. Два варианта с одинаковым интерфейсом:
 *  - OpenAiClient — настоящий OpenAI API;
 *  - MockAiClient — демо без ключа (только если явно включён MOCK_AI=true).
 *
 * stream(messages) — асинхронный генератор кусочков текста.
 * После окончания в this.lastUsage — расход токенов.
 */
/** Адрес Gemini, совместимый с OpenAI API */
export const GEMINI_BASE_URL = 'https://generativelanguage.googleapis.com/v1beta/openai/';

export function createAiClient(config) {
  if (config.aiProvider === 'gemini' && config.geminiApiKey) {
    return new OpenAiClient({
      mode: 'gemini',
      apiKey: config.geminiApiKey,
      model: config.geminiModel,
      baseURL: GEMINI_BASE_URL,
      timeoutMs: config.openaiTimeoutMs,
    });
  }
  if (config.aiProvider === 'openai' && config.openaiApiKey) {
    return new OpenAiClient({
      mode: 'openai',
      apiKey: config.openaiApiKey,
      model: config.openaiModel,
      timeoutMs: config.openaiTimeoutMs,
    });
  }
  if (config.mockAi) return new MockAiClient();
  return new NotConfiguredAiClient(config.aiProvider);
}

/** Клиент в формате OpenAI API: работает и с OpenAI, и с Gemini */
export class OpenAiClient {
  constructor({ mode, apiKey, model, baseURL, timeoutMs }) {
    this.mode = mode;
    this.model = model;
    // Ключ живёт только на сервере (из .env) и никогда не уходит в приложение
    this.client = new OpenAI({ apiKey, baseURL, timeout: timeoutMs, maxRetries: 1 });
  }

  async *stream(messages, { signal } = {}) {
    const response = await this.client.chat.completions.create(
      {
        model: this.model,
        messages,
        stream: true,
        // Параметры, которые понимают оба провайдера
        ...(this.mode === 'openai'
          ? { stream_options: { include_usage: true }, max_completion_tokens: 1000 }
          : { max_tokens: 1000 }),
      },
      { signal },
    );
    for await (const chunk of response) {
      if (chunk.usage) this.lastUsage = chunk.usage;
      const delta = chunk.choices?.[0]?.delta?.content;
      if (delta) yield delta;
    }
  }
}

/** Демо-ответы для проверки интерфейса без ключа OpenAI */
export class MockAiClient {
  constructor({ delayMs = 30 } = {}) {
    this.mode = 'mock';
    this.model = 'mock';
    this.delayMs = delayMs;
  }

  async *stream(messages) {
    const system = messages.find((m) => m.role === 'system')?.content ?? '';
    const question = messages.at(-1)?.content ?? '';
    const history = messages.filter((m) => m.role === 'user').length;
    const reply =
      `[Демо-режим, без AI] Вы спросили: «${question}». ` +
      `Роль: ${system.slice(0, 40)}… Сообщений в контексте диалога: ${history}. ` +
      'Чтобы получать настоящие ответы, добавьте GEMINI_API_KEY в backend/.env.';
    const words = reply.split(' ');
    for (const [i, w] of words.entries()) {
      await new Promise((r) => setTimeout(r, this.delayMs));
      yield (i === 0 ? '' : ' ') + w;
    }
    this.lastUsage = { prompt_tokens: 0, completion_tokens: 0 };
  }
}

class NotConfiguredAiClient {
  constructor(provider) {
    this.mode = 'not_configured';
    this.model = null;
    this.keyName = provider === 'openai' ? 'OPENAI_API_KEY' : 'GEMINI_API_KEY';
  }

  // eslint-disable-next-line require-yield
  async *stream() {
    throw new ApiError(503, 'AI_NOT_CONFIGURED', `AI-сервис не настроен на сервере (нет ${this.keyName}).`);
  }
}
