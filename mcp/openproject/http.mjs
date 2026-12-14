import { createServer } from 'node:http';
import { Readable } from 'node:stream';
import { createHash, timingSafeEqual } from 'node:crypto';
import {
  createMcpHandler, hostHeaderValidationResponse, originValidationResponse,
  localhostAllowedHostnames, localhostAllowedOrigins,
} from '@modelcontextprotocol/server';

// Un solo proceso para todas las sesiones de agente: Streamable HTTP en loopback.
// Defensas: solo 127.0.0.1, Host/Origin de localhost (anti DNS rebinding) y bearer local.
export async function serveHttp(factory, { token, port = 7071, host = '127.0.0.1' } = {}) {
  if (!token || token.length < 32) throw new Error('Falta el token local (mínimo 32 caracteres).');
  const digest = value => createHash('sha256').update(String(value ?? '')).digest();
  const expected = digest(`Bearer ${token}`);
  const authorized = header => timingSafeEqual(digest(header), expected);
  const handler = createMcpHandler(factory, { onerror: () => console.error('Error de transporte MCP.') });
  const text = (status, body) => new Response(body, { status, headers: { 'content-type': 'text/plain; charset=utf-8' } });

  const server = createServer(async (req, res) => {
    const abort = new AbortController();
    res.on('close', () => abort.abort());
    try {
      const url = new URL(req.url ?? '/', `http://${host}:${port}`);
      const headers = new Headers();
      for (let i = 0; i < req.rawHeaders.length; i += 2) headers.append(req.rawHeaders[i], req.rawHeaders[i + 1]);
      const hasBody = req.method !== 'GET' && req.method !== 'HEAD';
      const request = new Request(url, {
        method: req.method, headers, signal: abort.signal,
        ...(hasBody ? { body: Readable.toWeb(req), duplex: 'half' } : {}),
      });
      const response =
        hostHeaderValidationResponse(request, localhostAllowedHostnames()) ??
        originValidationResponse(request, localhostAllowedOrigins()) ??
        (url.pathname !== '/mcp' ? text(404, 'No encontrado.')
          : !authorized(req.headers.authorization) ? text(401, 'No autorizado.')
          : await handler.fetch(request));
      res.writeHead(response.status, [...response.headers].flat());
      if (!response.body) return void res.end();
      Readable.fromWeb(response.body).on('error', () => res.destroy()).pipe(res);
    } catch {
      if (!res.headersSent) res.writeHead(500, { 'content-type': 'text/plain; charset=utf-8' });
      res.end('Error interno.');
    }
  });

  return new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(port, host, () => {
      server.off('error', reject);
      resolve({
        port: server.address().port,
        close: async () => { await handler.close(); await new Promise(r => server.close(() => r())); },
      });
    });
  });
}
