import test from 'node:test';
import assert from 'node:assert/strict';
import { Client } from '@modelcontextprotocol/client';
import { StdioClientTransport } from '@modelcontextprotocol/client/stdio';
import { fileURLToPath } from 'node:url';
import { once } from 'node:events';
import { spawn } from 'node:child_process';
import { InMemoryTransport } from '@modelcontextprotocol/server';
import { buildServer } from './server.mjs';

const script = fileURLToPath(new URL('./server.mjs', import.meta.url));
for (const mode of ['legacy', { pin: '2026-07-28' }]) {
  test(`stdio descubre herramientas y valida entradas: ${JSON.stringify(mode)}`, async () => {
    const transport = new StdioClientTransport({ command: process.execPath, args: [script], env: { OPENPROJECT_URL: 'https://example.org', OPENPROJECT_API_KEY: 'test-secret' }, stderr: 'pipe' });
    const client = new Client({ name: 'test', version: '1' }, { versionNegotiation: { mode } });
    try {
      await client.connect(transport);
      const { tools } = await client.listTools();
      assert.equal(tools.length, 11);
      assert.equal(tools.find(t => t.name === 'openproject_update_work_package').annotations.readOnlyHint, false);
      const result = await client.callTool({ name: 'openproject_api_get', arguments: { path: 'https://evil.org' } });
      assert.equal(result.isError, true);
      assert.match(result.content[0].text, /Ruta inválida/);
      const invalid = await client.callTool({ name: 'openproject_list_projects', arguments: { pageSize: 101 } });
      assert.equal(invalid.isError, true);
    } finally { await client.close(); }
  });
}
test('sale al cerrar stdin sin daemon ni puertos', { timeout: 5000 }, async () => {
  const child = spawn(process.execPath, [script], { env: { ...process.env, OPENPROJECT_URL: 'https://example.org', OPENPROJECT_API_KEY: 'test-secret' }, stdio: ['pipe', 'pipe', 'pipe'] });
  const exit = once(child, 'exit');
  child.stdin.end();
  const [code] = await exit;
  assert.equal(code, 0);
});

test('operaciones mapean rutas, comentarios, formularios y control de concurrencia', async () => {
  const calls = [];
  const server = buildServer(async (path, options) => { calls.push({ path, ...options }); return { id: 7 }; });
  const client = new Client({ name: 'routing-test', version: '1' });
  const [ct, st] = InMemoryTransport.createLinkedPair();
  await server.connect(st);
  await client.connect(ct);
  try {
    for (const [name, args] of [
      ['openproject_me', {}],
      ['openproject_list_projects', {}],
      ['openproject_list_work_packages', { projectId: 3 }],
      ['openproject_get_work_package', { id: 7 }],
      ['openproject_work_package_form', { payload: { subject: 'test' } }],
      ['openproject_work_package_form', { id: 7, payload: {} }],
      ['openproject_create_work_package', { payload: { subject: 'test' } }],
      ['openproject_update_work_package', { id: 7, lockVersion: 8, payload: { lockVersion: 0, subject: 'new' } }],
      ['openproject_add_comment', { id: 7, comment: 'hello' }],
    ]) {
      const result = await client.callTool({ name, arguments: args });
      assert.notEqual(result.isError, true);
    }
    assert.equal(calls[0].path, '/api/v3/users/me');
    assert.deepEqual(calls[1].query, { offset: 1, pageSize: 25 });
    assert.equal(calls[2].path, '/api/v3/projects/3/work_packages');
    assert.equal(calls[4].path, '/api/v3/work_packages/form');
    assert.equal(calls[5].path, '/api/v3/work_packages/7/form');
    assert.equal(calls[6].method, 'POST');
    assert.equal(calls[7].method, 'PATCH');
    assert.equal(calls[7].body.lockVersion, 8);
    assert.deepEqual(calls[8].body, { comment: { raw: 'hello' } });
    const count = calls.length;
    const result = await client.callTool({ name: 'openproject_update_work_package', arguments: { id: 7, payload: {} } });
    assert.equal(result.isError, true);
    assert.equal(calls.length, count);
  } finally { await client.close(); await server.close(); }
});

test('get_attachment devuelve imágenes como contenido de imagen y omite tipos no soportados', async () => {
  const files = {
    1: { fileName: 'shot.png', fileSize: 4, contentType: 'image/png' },
    2: { fileName: 'doc.zip', fileSize: 9, contentType: 'application/zip' },
  };
  const calls = [];
  const server = buildServer(async (path, options) => {
    calls.push({ path, ...options });
    const m = path.match(/attachments\/(\d+)(\/content)?$/);
    return m[2] ? { contentType: 'image/png', data: Buffer.from([1, 2, 3, 4]) } : files[m[1]];
  });
  const client = new Client({ name: 'attachment-test', version: '1' });
  const [ct, st] = InMemoryTransport.createLinkedPair();
  await server.connect(st);
  await client.connect(ct);
  try {
    const image = await client.callTool({ name: 'openproject_get_attachment', arguments: { id: 1 } });
    assert.notEqual(image.isError, true);
    assert.deepEqual(image.content[1], { type: 'image', data: Buffer.from([1, 2, 3, 4]).toString('base64'), mimeType: 'image/png' });
    assert.equal(calls[1].path, '/api/v3/attachments/1/content');
    assert.equal(calls[1].binary, true);
    const zip = await client.callTool({ name: 'openproject_get_attachment', arguments: { id: 2 } });
    assert.equal(zip.content.length, 1);
    assert.match(zip.content[0].text, /no soportado/);
    assert.equal(calls.length, 3);
  } finally { await client.close(); await server.close(); }
});

test('add_attachment sube multipart y rechaza tipos no permitidos', async () => {
  const { mkdtemp, writeFile } = await import('node:fs/promises');
  const { tmpdir } = await import('node:os');
  const { join } = await import('node:path');
  const dir = await mkdtemp(join(tmpdir(), 'op-mcp-'));
  const png = join(dir, 'evidencia.png');
  await writeFile(png, Buffer.from([137, 80, 78, 71]));
  await writeFile(join(dir, 'secreto.env'), 'X=1');
  const calls = [];
  const server = buildServer(async (path, options) => { calls.push({ path, ...options }); return { id: 99, fileName: 'evidencia.png', fileSize: 4, contentType: 'image/png' }; });
  const client = new Client({ name: 'upload-test', version: '1' });
  const [ct, st] = InMemoryTransport.createLinkedPair();
  await server.connect(st);
  await client.connect(ct);
  try {
    const ok = await client.callTool({ name: 'openproject_add_attachment', arguments: { id: 5, filePath: png, description: 'antes' } });
    assert.notEqual(ok.isError, true);
    assert.equal(calls[0].path, '/api/v3/work_packages/5/attachments');
    assert.equal(calls[0].method, 'POST');
    assert.ok(calls[0].body instanceof FormData);
    assert.deepEqual(JSON.parse(calls[0].body.get('metadata')), { fileName: 'evidencia.png', description: { raw: 'antes' } });
    assert.equal(ok.structuredContent.result.content, '/api/v3/attachments/99/content');
    const bad = await client.callTool({ name: 'openproject_add_attachment', arguments: { id: 5, filePath: join(dir, 'secreto.env') } });
    assert.equal(bad.isError, true);
    assert.equal(calls.length, 1);
  } finally { await client.close(); await server.close(); }
});

// Modo HTTP compartido: un proceso, N sesiones.
import { StreamableHTTPClientTransport } from '@modelcontextprotocol/client';
import { serveHttp } from './http.mjs';
const LOCAL = 'x'.repeat(40);
for (const mode of ['legacy', { pin: '2026-07-28' }]) {
  test(`http descubre herramientas con token local: ${JSON.stringify(mode)}`, async () => {
    const handle = await serveHttp(() => buildServer(async () => ({ id: 1 })), { token: LOCAL, port: 0 });
    const url = new URL(`http://127.0.0.1:${handle.port}/mcp`);
    try {
      for (let i = 0; i < 2; i++) { // dos clientes contra el mismo proceso
        const client = new Client({ name: `http-${i}`, version: '1' }, { versionNegotiation: { mode } });
        await client.connect(new StreamableHTTPClientTransport(url, { requestInit: { headers: { Authorization: `Bearer ${LOCAL}` } } }));
        const { tools } = await client.listTools();
        assert.equal(tools.length, 11);
        const me = await client.callTool({ name: 'openproject_me', arguments: {} });
        assert.notEqual(me.isError, true);
        await client.close();
      }
    } finally { await handle.close(); }
  });
}
test('http rechaza sin token, con Host ajeno y fuera de /mcp', async () => {
  const handle = await serveHttp(() => buildServer(async () => ({})), { token: LOCAL, port: 0 });
  const base = `http://127.0.0.1:${handle.port}`;
  const body = JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/list' });
  const headers = { 'content-type': 'application/json', accept: 'application/json, text/event-stream' };
  try {
    assert.equal((await fetch(`${base}/mcp`, { method: 'POST', headers, body })).status, 401);
    assert.equal((await fetch(`${base}/mcp`, { method: 'POST', headers: { ...headers, authorization: 'Bearer nope' }, body })).status, 401);
    assert.equal((await fetch(`${base}/otra`, { headers: { authorization: `Bearer ${LOCAL}` } })).status, 404);
    const { request } = await import('node:http');
    const status = await new Promise((ok, ko) => request(`${base}/mcp`, { method: 'POST', headers: { ...headers, host: 'evil.example', authorization: `Bearer ${LOCAL}` } }, r => { r.resume(); ok(r.statusCode); }).on('error', ko).end(body));
    assert.ok(status >= 400 && status < 500, `Host ajeno debería rechazarse, fue ${status}`);
  } finally { await handle.close(); }
});
test('http exige token local', async () => {
  await assert.rejects(serveHttp(() => buildServer(async () => ({})), { token: 'corto', port: 0 }), /token local/);
});
