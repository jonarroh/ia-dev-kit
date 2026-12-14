import { createApi } from './api.mjs';
try {
  const api = createApi({ baseUrl: process.env.OPENPROJECT_URL, token: process.env.OPENPROJECT_API_KEY });
  delete process.env.OPENPROJECT_API_KEY;
  const user = await api('/api/v3/users/me');
  if (!user.id || user.login === 'anonymous') throw new Error('La respuesta no acredita un usuario autenticado.');
  console.log(`Conexión autenticada correcta. Usuario ID: ${user.id}.`);
} catch (error) { console.error(error.message); process.exitCode = 1; }
