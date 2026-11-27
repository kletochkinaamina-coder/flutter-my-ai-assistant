import express from 'express';
import cors from 'cors';
import { rateLimit } from 'express-rate-limit';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { ApiError, errorBody, fromOpenAiError, notFound } from './errors.js';
import { requestLogger } from './logger.js';
import { DEFAULT_ROLE, ROLES, rolesList } from './roles.js';
import { validateChatRequest, validateConversationId } from './validation.js';

const publicDir = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'public');

/**
 * Создаёт Express-приложение. ai и store передаются снаружи —
 * так в тестах можно подставить поддельный AI без интернета.
 */
export function createApp({ ai, store, config }) {
  const app = express();
  app.set('trust proxy', false);
  app.use(cors());
  app.use(express.json({ limit: '20kb' }));
  app.use(requestLogger(config.logFile));

  // Ограничение количества запросов к AI с одного IP
  const chatLimiter = rateLimit({
    windowMs: 60_000,
    limit: config.rateLimitPerMinute,
    standardHeaders: 'draft-8',
    legacyHeaders: false,
    handler: (req, res) => {
      res.locals.errorCode = 'RATE_LIMITED';
      res.status(429).json(errorBody(new ApiError(429, 'RATE_LIMITED', 'Слишком много сообщений. Подождите минуту.')));
    },
  });

  // ---------- Служебные ----------

  app.get('/health', (req, res) => {
    res.json({ ok: true, aiMode: ai.mode, model: ai.model });
  });

  app.get('/api/roles', (req, res) => res.json({ success: true, roles: rolesList() }));

  // ---------- Чат ----------

  /** Подготовить запрос к AI: проверка, диалог, контекст */
  function prepare(body) {
    const input = validateChatRequest(body);
    const existing = input.conversationId ? store.get(input.conversationId) : null;
    const role = input.role ?? existing?.role ?? DEFAULT_ROLE;
    const conv = existing ?? store.getOrCreate(input.conversationId, role);

    // Контекст: System Prompt роли + последние N сообщений + новый вопрос
    const history = conv.messages.slice(-config.contextMessages).map(({ role, content }) => ({ role, content }));
    // Роль меняется только у копии диалога; в историю попадёт после успешного ответа
    const target = { ...conv, role };
    const messages = [{ role: 'system', content: ROLES[role].prompt }, ...history, { role: 'user', content: input.message }];
    return { input, conv: target, messages };
  }

  /** Обязательный endpoint: ответ целиком */
  app.post('/api/chat', chatLimiter, async (req, res, next) => {
    try {
      const { input, conv, messages } = prepare(req.body);
      let reply = '';
      try {
        for await (const part of ai.stream(messages)) reply += part;
      } catch (err) {
        throw fromOpenAiError(err);
      }
      if (!reply.trim()) throw new ApiError(502, 'AI_EMPTY', 'AI вернул пустой ответ. Попробуйте ещё раз.');

      store.addExchange(conv, input.message, reply, ai.lastUsage);
      res.json({ success: true, reply, conversationId: conv.id, title: conv.title, role: conv.role });
    } catch (err) {
      next(err);
    }
  });

  /**
   * Доп. функция Streaming Response (Server-Sent Events).
   * События: meta {conversationId} -> delta {text} ... -> done {reply} | error {code, message}
   */
  app.post('/api/chat/stream', chatLimiter, async (req, res, next) => {
    let prepared;
    try {
      prepared = prepare(req.body);
    } catch (err) {
      return next(err); // ошибка проверки — обычный JSON 400
    }
    const { input, conv, messages } = prepared;

    res.writeHead(200, {
      'Content-Type': 'text/event-stream; charset=utf-8',
      'Cache-Control': 'no-cache',
      Connection: 'keep-alive',
    });
    const send = (event, data) => res.write(`event: ${event}\ndata: ${JSON.stringify(data)}\n\n`);

    // Клиент закрыл соединение — прекращаем запрос к AI
    const abort = new AbortController();
    res.on('close', () => abort.abort());

    send('meta', { conversationId: conv.id, role: conv.role });
    let reply = '';
    try {
      for await (const part of ai.stream(messages, { signal: abort.signal })) {
        reply += part;
        send('delta', { text: part });
      }
      if (!reply.trim()) throw new ApiError(502, 'AI_EMPTY', 'AI вернул пустой ответ. Попробуйте ещё раз.');
      store.addExchange(conv, input.message, reply, ai.lastUsage);
      send('done', { reply, conversationId: conv.id, title: conv.title });
    } catch (err) {
      if (abort.signal.aborted) return res.end();
      const apiErr = fromOpenAiError(err);
      logError(apiErr, res);
      store.recordError(apiErr.code);
      send('error', { code: apiErr.code, message: apiErr.message });
    }
    res.end();
  });

  // ---------- История ----------

  app.get('/api/conversations', (req, res) => {
    res.json({ success: true, conversations: store.list() });
  });

  app.get('/api/conversations/:id', (req, res, next) => {
    try {
      const conv = store.get(validateConversationId(req.params.id));
      if (!conv) throw notFound();
      res.json({ success: true, conversation: conv });
    } catch (err) {
      next(err);
    }
  });

  app.delete('/api/conversations/:id', (req, res, next) => {
    try {
      if (!store.delete(validateConversationId(req.params.id))) throw notFound();
      res.json({ success: true });
    } catch (err) {
      next(err);
    }
  });

  // ---------- Панель администратора (доп. функция) ----------

  app.get('/api/admin/stats', (req, res, next) => {
    if (!config.adminToken || req.get('x-admin-token') !== config.adminToken) {
      return next(new ApiError(401, 'UNAUTHORIZED', 'Неверный токен администратора'));
    }
    const s = store.stats();
    const conversations = store.list();
    // Примерная стоимость: цены за 1 млн токенов задаются в .env
    const inPrice = Number(process.env.PRICE_INPUT_PER_1M ?? 0);
    const outPrice = Number(process.env.PRICE_OUTPUT_PER_1M ?? 0);
    res.json({
      success: true,
      aiMode: ai.mode,
      model: ai.model,
      ...s,
      estimatedCostUsd: +((s.promptTokens * inPrice + s.completionTokens * outPrice) / 1e6).toFixed(4),
      conversations: conversations.length,
      messages: conversations.reduce((n, c) => n + c.messageCount, 0),
      latest: conversations.slice(0, 10).map(({ id, title, role, updatedAt, messageCount }) => ({ id, title, role, updatedAt, messageCount })),
    });
  });

  app.get('/admin', (req, res) => res.sendFile(path.join(publicDir, 'admin.html')));

  // ---------- Ошибки ----------

  app.use((req, res, next) => next(new ApiError(404, 'NOT_FOUND', 'Адрес не найден')));

  // Централизованная обработка ошибок: клиент получает понятный текст, детали — в лог
  // eslint-disable-next-line no-unused-vars
  app.use((err, req, res, next) => {
    let apiErr = err;
    if (err?.type === 'entity.parse.failed') apiErr = new ApiError(400, 'VALIDATION_ERROR', 'Некорректный JSON');
    else if (err?.type === 'entity.too.large') apiErr = new ApiError(413, 'TOO_LARGE', 'Слишком большой запрос');
    else if (!(err instanceof ApiError)) apiErr = new ApiError(500, 'INTERNAL', 'Внутренняя ошибка сервера', err);

    logError(apiErr, res);
    if (apiErr.status >= 500 || apiErr.code.startsWith('AI_')) store.recordError(apiErr.code);
    res.status(apiErr.status).json(errorBody(apiErr));
  });

  return app;
}

function logError(apiErr, res) {
  res.locals.errorCode = apiErr.code;
  if (apiErr.cause && process.env.NODE_ENV !== 'test') {
    console.error(`[${apiErr.code}]`, apiErr.cause?.message ?? apiErr.cause);
  }
}
