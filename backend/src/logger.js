import fs from 'node:fs';
import path from 'node:path';

/**
 * Журнал запросов: одна JSON-строка на запрос в logs/requests.log.
 * Текст сообщений пользователя в журнал НЕ пишется — только его длина (приватность).
 */
export function requestLogger(logFile) {
  let stream = null;
  if (logFile) {
    fs.mkdirSync(path.dirname(logFile), { recursive: true });
    stream = fs.createWriteStream(logFile, { flags: 'a' });
  }

  return (req, res, next) => {
    const started = Date.now();
    res.on('finish', () => {
      const entry = {
        time: new Date().toISOString(),
        method: req.method,
        path: req.originalUrl.split('?')[0],
        status: res.statusCode,
        ms: Date.now() - started,
        ip: req.ip,
        messageLength: typeof req.body?.message === 'string' ? req.body.message.length : undefined,
        error: res.locals.errorCode,
      };
      const line = JSON.stringify(entry);
      stream?.write(line + '\n');
      if (process.env.NODE_ENV !== 'test') console.log(line);
    });
    next();
  };
}
