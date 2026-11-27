import { test, describe, before, after } from 'node:test';
import assert from 'node:assert/strict';

process.env.NODE_ENV = 'test';
const { createApp } = await import('../src/app.js');
const { ConversationStore } = await import('../src/store.js');
const { MockAiClient } = await import('../src/ai.js');

/** Поддельный AI: запоминает, что ему отправили, и умеет «падать» */
class FakeAi {
  mode = 'fake';
  model = 'fake';
  failWith = null;
  received = [];
  async *stream(messages) {
    this.received.push(messages);
    if (this.failWith) throw this.failWith;
    yield 'Привет';
    yield ', мир!';
    this.lastUsage = { prompt_tokens: 10, completion_tokens: 5 };
  }
}

const config = { rateLimitPerMinute: 1000, contextMessages: 4, adminToken: 'secret', logFile: null };

function startServer(ai, overrides = {}) {
  const store = new ConversationStore(null); // только в памяти
  const app = createApp({ ai, store, config: { ...config, ...overrides } });
  return new Promise((resolve) => {
    const server = app.listen(0, () => resolve({ server, store, url: `http://127.0.0.1:${server.address().port}` }));
  });
}

const post = (url, body) =>
  fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });

describe('POST /api/chat', () => {
  let ctx;
  const ai = new FakeAi();
  before(async () => (ctx = await startServer(ai)));
  after(() => ctx.server.close());

  test('возвращает ответ AI и создаёт диалог', async () => {
    const res = await post(`${ctx.url}/api/chat`, { message: 'Что такое Flutter?' });
    const body = await res.json();

    assert.equal(res.status, 200);
    assert.equal(body.success, true);
    assert.equal(body.reply, 'Привет, мир!');
    assert.match(body.conversationId, /^conv_/);
  });

  test('System Prompt роли и история диалога передаются в AI (контекст)', async () => {
    const first = await (await post(`${ctx.url}/api/chat`, { message: 'Вопрос 1', role: 'teacher' })).json();
    await post(`${ctx.url}/api/chat`, { message: 'Вопрос 2', conversationId: first.conversationId });

    const sent = ai.received.at(-1);
    assert.equal(sent[0].role, 'system');
    assert.match(sent[0].content, /преподаватель/);
    assert.deepEqual(sent.slice(1).map((m) => m.content), ['Вопрос 1', 'Привет, мир!', 'Вопрос 2']);
  });

  test('проверка входных данных: 400 с понятным текстом', async () => {
    for (const [body, text] of [
      [{}, /message/],
      [{ message: '   ' }, /пустым/],
      [{ message: 'a'.repeat(2001) }, /длиннее/],
      [{ message: 'hi', role: 'hacker' }, /Неизвестная роль/],
      [{ message: 'hi', conversationId: '../etc' }, /conversationId/],
    ]) {
      const res = await post(`${ctx.url}/api/chat`, body);
      const json = await res.json();
      assert.equal(res.status, 400);
      assert.equal(json.error.code, 'VALIDATION_ERROR');
      assert.match(json.error.message, text);
    }
  });

  test('ошибка OpenAI 429 -> 429, сообщение не сохраняется в историю', async () => {
    ai.failWith = Object.assign(new Error('Rate limit reached for org-XYZ'), { status: 429 });
    const before = ctx.store.list().length;
    const res = await post(`${ctx.url}/api/chat`, { message: 'Сохранится?' });
    const json = await res.json();
    ai.failWith = null;

    assert.equal(res.status, 429);
    assert.equal(json.error.code, 'AI_RATE_LIMITED');
    assert.doesNotMatch(json.error.message, /org-XYZ/); // технические детали не уходят клиенту
    assert.equal(ctx.store.list().length, before);
  });

  test('неверный ключ OpenAI (401) -> 503 AI_NOT_CONFIGURED', async () => {
    ai.failWith = Object.assign(new Error('Incorrect API key provided: sk-...'), { status: 401 });
    const res = await post(`${ctx.url}/api/chat`, { message: 'hi' });
    ai.failWith = null;
    const json = await res.json();
    assert.equal(res.status, 503);
    assert.doesNotMatch(JSON.stringify(json), /sk-/);
  });
});

describe('Streaming /api/chat/stream (SSE)', () => {
  test('приходят события meta -> delta -> done', async () => {
    const ctx = await startServer(new FakeAi());
    const res = await post(`${ctx.url}/api/chat/stream`, { message: 'Привет' });
    const text = await res.text();
    ctx.server.close();

    assert.match(res.headers.get('content-type'), /text\/event-stream/);
    const events = [...text.matchAll(/event: (\w+)\ndata: (.*)\n/g)].map((m) => [m[1], JSON.parse(m[2])]);
    assert.deepEqual(events.map((e) => e[0]), ['meta', 'delta', 'delta', 'done']);
    assert.equal(events.at(-1)[1].reply, 'Привет, мир!');
  });

  test('ошибка AI приходит событием error', async () => {
    const ai = new FakeAi();
    ai.failWith = Object.assign(new Error('timeout'), { name: 'AbortError' });
    const ctx = await startServer(ai);
    const text = await (await post(`${ctx.url}/api/chat/stream`, { message: 'Привет' })).text();
    ctx.server.close();
    assert.match(text, /event: error\ndata: .*AI_TIMEOUT/);
  });
});

describe('История диалогов', () => {
  test('список, открытие и удаление диалога', async () => {
    const ctx = await startServer(new FakeAi());
    const { conversationId } = await (await post(`${ctx.url}/api/chat`, { message: 'Сохрани меня' })).json();

    const list = await (await fetch(`${ctx.url}/api/conversations`)).json();
    assert.equal(list.conversations[0].id, conversationId);
    assert.equal(list.conversations[0].title, 'Сохрани меня');

    const conv = await (await fetch(`${ctx.url}/api/conversations/${conversationId}`)).json();
    assert.equal(conv.conversation.messages.length, 2);

    const del = await fetch(`${ctx.url}/api/conversations/${conversationId}`, { method: 'DELETE' });
    assert.equal(del.status, 200);
    const missing = await fetch(`${ctx.url}/api/conversations/${conversationId}`);
    assert.equal(missing.status, 404);
    ctx.server.close();
  });
});

describe('Безопасность и ограничения', () => {
  test('rate limit: после лимита — 429', async () => {
    const ctx = await startServer(new FakeAi(), { rateLimitPerMinute: 2 });
    const codes = [];
    for (let i = 0; i < 3; i++) codes.push((await post(`${ctx.url}/api/chat`, { message: 'hi' })).status);
    ctx.server.close();
    assert.deepEqual(codes, [200, 200, 429]);
  });

  test('панель администратора без токена — 401, с токеном — статистика', async () => {
    const ctx = await startServer(new FakeAi());
    await post(`${ctx.url}/api/chat`, { message: 'hi' });
    assert.equal((await fetch(`${ctx.url}/api/admin/stats`)).status, 401);

    const stats = await (await fetch(`${ctx.url}/api/admin/stats`, { headers: { 'x-admin-token': 'secret' } })).json();
    ctx.server.close();
    assert.equal(stats.aiRequests, 1);
    assert.equal(stats.promptTokens, 10);
  });

  test('демо-режим помечает ответ как демо', async () => {
    const parts = [];
    for await (const p of new MockAiClient({ delayMs: 0 }).stream([{ role: 'user', content: 'hi' }])) parts.push(p);
    assert.match(parts.join(''), /Демо-режим/);
  });
});

describe('Выбор провайдера AI', () => {
  test('Gemini: ключ из .env, адрес Google, модель Gemini', async () => {
    const { createAiClient, GEMINI_BASE_URL } = await import('../src/ai.js');
    const ai = createAiClient({ aiProvider: 'gemini', geminiApiKey: 'test-key', geminiModel: 'gemini-2.5-flash', openaiTimeoutMs: 1000 });
    assert.equal(ai.mode, 'gemini');
    assert.equal(ai.model, 'gemini-2.5-flash');
    assert.equal(ai.client.baseURL, GEMINI_BASE_URL);
  });

  test('без ключа и без демо-режима — честная ошибка 503', async () => {
    const { createAiClient } = await import('../src/ai.js');
    const ai = createAiClient({ aiProvider: 'gemini', geminiApiKey: '', mockAi: false });
    await assert.rejects(ai.stream([]).next(), { status: 503, code: 'AI_NOT_CONFIGURED' });
  });
});
