import { config } from './config.js';
import { createAiClient } from './ai.js';
import { createApp } from './app.js';
import { ConversationStore } from './store.js';

const ai = createAiClient(config);
const store = new ConversationStore(config.dataFile);
const app = createApp({ ai, store, config });

app.listen(config.port, '0.0.0.0', () => {
  console.log(`Backend «Мой AI-помощник»: http://localhost:${config.port}`);
  console.log(`AI: ${ai.mode}${ai.model ? ` (${ai.model})` : ''}`);
  if (ai.mode === 'not_configured') {
    console.warn('ВНИМАНИЕ: нет OPENAI_API_KEY в .env — чат будет отвечать ошибкой 503.');
  }
  if (ai.mode === 'mock') console.warn('ДЕМО-РЕЖИМ: ответы генерирует сервер, OpenAI не используется.');
  console.log(`Панель администратора: http://localhost:${config.port}/admin`);
});
