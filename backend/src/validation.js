import { validationError } from './errors.js';
import { ROLES } from './roles.js';

export const MAX_MESSAGE_LENGTH = 2000;
const CONVERSATION_ID = /^[A-Za-z0-9_-]{1,64}$/;

/**
 * Проверка тела POST /api/chat.
 * Возвращает очищенные данные или бросает ApiError 400.
 */
export function validateChatRequest(body) {
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    throw validationError('Тело запроса должно быть JSON-объектом');
  }
  const { message, conversationId, role } = body;

  if (typeof message !== 'string') throw validationError('Поле message обязательно и должно быть строкой');
  const text = message.trim();
  if (!text) throw validationError('Сообщение не может быть пустым');
  if (text.length > MAX_MESSAGE_LENGTH) {
    throw validationError(`Сообщение длиннее ${MAX_MESSAGE_LENGTH} символов`);
  }

  if (conversationId !== undefined && conversationId !== null) {
    if (typeof conversationId !== 'string' || !CONVERSATION_ID.test(conversationId)) {
      throw validationError('Неверный conversationId');
    }
  }

  if (role !== undefined && role !== null && !(role in ROLES)) {
    throw validationError(`Неизвестная роль. Доступны: ${Object.keys(ROLES).join(', ')}`);
  }

  return { message: text, conversationId: conversationId ?? null, role: role ?? null };
}

export function validateConversationId(id) {
  if (!CONVERSATION_ID.test(id ?? '')) throw validationError('Неверный conversationId');
  return id;
}
