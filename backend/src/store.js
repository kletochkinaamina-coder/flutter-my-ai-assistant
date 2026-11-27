import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';

/**
 * Хранилище истории переписки в JSON-файле.
 * Простой вариант без отдельного сервера БД: для учебного проекта достаточно,
 * а интерфейс (методы) такой, что его легко заменить на PostgreSQL/Firebase.
 */
export class ConversationStore {
  constructor(file) {
    this.file = file;
    this.data = { conversations: {}, stats: emptyStats() };
    if (file && fs.existsSync(file)) {
      try {
        const saved = JSON.parse(fs.readFileSync(file, 'utf8'));
        this.data = { conversations: saved.conversations ?? {}, stats: { ...emptyStats(), ...saved.stats } };
      } catch {
        console.error(`[store] Файл ${file} повреждён — начинаем с пустой истории`);
      }
    }
  }

  static newId() {
    return 'conv_' + crypto.randomBytes(6).toString('hex');
  }

  list() {
    return Object.values(this.data.conversations)
      .sort((a, b) => b.updatedAt.localeCompare(a.updatedAt))
      .map(({ messages, ...c }) => ({ ...c, messageCount: messages.length, lastMessage: messages.at(-1)?.content.slice(0, 80) ?? '' }));
  }

  get(id) {
    return this.data.conversations[id] ?? null;
  }

  /**
   * Найти диалог или подготовить новый.
   * Новый диалог попадает в историю только в addExchange — после успешного ответа AI,
   * чтобы при ошибке в списке не оставались пустые чаты.
   */
  getOrCreate(id, role) {
    const existing = id ? this.get(id) : null;
    if (existing) return existing;
    const now = new Date().toISOString();
    return { id: id ?? ConversationStore.newId(), title: 'Новый чат', role, createdAt: now, updatedAt: now, messages: [] };
  }

  /** Сохранить пару вопрос-ответ. Сохраняем ТОЛЬКО после успешного ответа AI. */
  addExchange(conv, userText, reply, usage) {
    const now = new Date().toISOString();
    if (conv.messages.length === 0) conv.title = userText.slice(0, 40);
    conv.messages.push({ role: 'user', content: userText, createdAt: now });
    conv.messages.push({ role: 'assistant', content: reply, createdAt: new Date().toISOString() });
    conv.updatedAt = now;
    if (!this.data.conversations[conv.id]) this.data.stats.conversationsCreated++;
    this.data.conversations[conv.id] = conv;
    this.recordUsage(usage);
    this.save();
  }

  delete(id) {
    if (!this.data.conversations[id]) return false;
    delete this.data.conversations[id];
    this.save();
    return true;
  }

  recordUsage(usage) {
    const s = this.data.stats;
    s.aiRequests++;
    s.promptTokens += usage?.prompt_tokens ?? 0;
    s.completionTokens += usage?.completion_tokens ?? 0;
  }

  recordError(code) {
    this.data.stats.errors[code] = (this.data.stats.errors[code] ?? 0) + 1;
    this.save();
  }

  stats() {
    return this.data.stats;
  }

  save() {
    if (!this.file) return; // в тестах храним только в памяти
    fs.mkdirSync(path.dirname(this.file), { recursive: true });
    const tmp = this.file + '.tmp';
    fs.writeFileSync(tmp, JSON.stringify(this.data, null, 2));
    fs.renameSync(tmp, this.file); // атомарная замена: файл не испортится при сбое записи
  }
}

function emptyStats() {
  return { aiRequests: 0, promptTokens: 0, completionTokens: 0, conversationsCreated: 0, errors: {} };
}
