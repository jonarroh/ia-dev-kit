import test from 'node:test';
import assert from 'node:assert/strict';
import { createApi } from './api.mjs';

test('confina credenciales a HTTPS y API v3, bloquea rutas manipuladas', async () => {
  let calls = 0;
  const api = createApi({ baseUrl: 'https://example.org', token: 'test-secret', fetchImpl: async () => { calls++; return Response.json({ ok: true }); } });
  for (const path of ['https://evil.org/api/v3', '//evil.org/api/v3', '/api/v3/../admin', '/api/v3/%2e%2e/admin', '/api/v3/users?x=1']) await assert.rejects(api(path), /Ruta inválida/);
  assert.equal(calls, 0);
  assert.throws(() => createApi({ baseUrl: 'http://example.org', token: 'x' }), /HTTPS/);
});
test('auth, query, body y redacción', async () => {
  const api = createApi({ baseUrl: 'https://example.org', token: 'test-secret', fetchImpl: async (url, init) => {
    assert.equal(init.headers.Authorization, `Basic ${Buffer.from('apikey:test-secret').toString('base64')}`);
    assert.equal(init.redirect, 'manual');
    assert.equal(url.searchParams.get('pageSize'), '25');
    assert.deepEqual(JSON.parse(init.body), { subject: 'demo', lockVersion: 4 });
    return Response.json({ echo: 'test-secret' });
  } });
  assert.deepEqual(await api('/api/v3/work_packages/1', { method: 'PATCH', query: { pageSize: 25 }, body: { subject: 'demo', lockVersion: 4 } }), { echo: '[REDACTED]' });
});
test('binario: devuelve bytes y sigue una redirección HTTPS sin credenciales', async () => {
  const seen = [];
  const api = createApi({ baseUrl: 'https://example.org', token: 'test-secret', fetchImpl: async (url, init) => {
    seen.push({ url: String(url), auth: init.headers.Authorization });
    if (seen.length === 1) return new Response(null, { status: 302, headers: { location: 'https://bucket.s3.example/obj?sig=1' } });
    return new Response(new Uint8Array([137, 80, 78, 71]), { headers: { 'content-type': 'image/png; charset=binary' } });
  } });
  const { contentType, data } = await api('/api/v3/attachments/5/content', { binary: true });
  assert.equal(contentType, 'image/png');
  assert.deepEqual([...data], [137, 80, 78, 71]);
  assert.equal(seen[0].auth.startsWith('Basic '), true);
  assert.equal(seen[1].url, 'https://bucket.s3.example/obj?sig=1');
  assert.equal(seen[1].auth, undefined);
});
test('binario: rechaza redirecciones no HTTPS y archivos grandes', async () => {
  const insecure = createApi({ baseUrl: 'https://example.org', token: 'test-secret', fetchImpl: async () => new Response(null, { status: 302, headers: { location: 'http://evil.org/x' } }) });
  await assert.rejects(insecure('/api/v3/attachments/5/content', { binary: true }), /redirección no segura/);
  const big = createApi({ baseUrl: 'https://example.org', token: 'test-secret', fetchImpl: async () => new Response(new Uint8Array(10_000_001)) });
  await assert.rejects(big('/api/v3/attachments/5/content', { binary: true }), /demasiado grande/);
});
test('errores y redirecciones no revelan cuerpo ni reintentan escrituras', async () => {
  for (const status of [302, 401, 403, 409, 429, 500]) {
    let calls = 0;
    const api = createApi({ baseUrl: 'https://example.org', token: 'test-secret', fetchImpl: async () => { calls++; return new Response('test-secret', { status }); } });
    await assert.rejects(api('/api/v3/work_packages', { method: 'POST', body: {} }), error => error.message.includes(`HTTP ${status}`) && !error.message.includes('test-secret'));
    assert.equal(calls, 1);
  }
});

test('multipart: envía FormData sin Content-Type JSON', async () => {
  const api = createApi({ baseUrl: 'https://example.org', token: 'test-secret', fetchImpl: async (url, init) => {
    assert.ok(init.body instanceof FormData);
    assert.equal(init.headers['Content-Type'], undefined);
    return Response.json({ id: 1 });
  } });
  const form = new FormData(); form.append('metadata', '{}');
  assert.deepEqual(await api('/api/v3/work_packages/1/attachments', { method: 'POST', body: form }), { id: 1 });
});
