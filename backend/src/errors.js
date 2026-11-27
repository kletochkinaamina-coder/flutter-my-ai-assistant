/**
 * Ошибка API с HTTP-кодом и понятным пользователю текстом.
 * Технические подробности (cause) пишутся только в лог сервера.
 */
export class ApiError extends Error {
  constructor(status, code, message, cause) {
    super(message);
    this.status = status;
    this.code = code;
    this.cause = cause;
  }
}

export const validationError = (message) => new ApiError(400, 'VALIDATION_ERROR', message);
export const notFound = (message = 'Диалог не найден') => new ApiError(404, 'NOT_FOUND', message);

/** Ошибки OpenAI -> ApiError. Ключ и детали провайдера клиенту не показываем. */
export function fromOpenAiError(err) {
  const name = err?.constructor?.name ?? '';
  if (name === 'APIConnectionTimeoutError' || err?.name === 'AbortError') {
    return new ApiError(504, 'AI_TIMEOUT', 'AI слишком долго отвечает. Попробуйте ещё раз.', err);
  }
  if (name === 'APIConnectionError') {
    return new ApiError(502, 'AI_UNAVAILABLE', 'Сервис AI сейчас недоступен. Попробуйте позже.', err);
  }
  switch (err?.status) {
    case 401:
    case 403:
      return new ApiError(503, 'AI_NOT_CONFIGURED', 'AI-сервис не настроен на сервере.', err);
    case 429:
      return new ApiError(429, 'AI_RATE_LIMITED', 'Слишком много запросов к AI. Подождите минуту.', err);
    case 400:
      return new ApiError(400, 'AI_BAD_REQUEST', 'AI не смог обработать запрос. Попробуйте переформулировать.', err);
    default:
      if (err instanceof ApiError) return err;
      return new ApiError(502, 'AI_ERROR', 'Ошибка AI-сервиса. Попробуйте ещё раз.', err);
  }
}

export function errorBody(err) {
  return { success: false, error: { code: err.code, message: err.message } };
}
