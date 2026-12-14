export function createApi({ baseUrl, token, fetchImpl = fetch, allowHttp = false }) {
  const base = new URL(baseUrl);
  if ((!allowHttp && base.protocol !== 'https:') || base.username || base.password || base.search || base.hash || base.pathname !== '/') {
    throw new Error('OPENPROJECT_URL debe ser el origen HTTPS, sin ruta ni credenciales.');
  }
  if (!token) throw new Error('Falta credencial. Ejecuta setup.ps1 en una consola local.');
  const auth = `Basic ${Buffer.from(`apikey:${token}`).toString('base64')}`;
  const redact = value => JSON.parse(JSON.stringify(value).replaceAll(token, '[REDACTED]').replaceAll(auth, '[REDACTED]'));
  return async function request(path, { method = 'GET', query = {}, body, signal, binary = false } = {}) {
    // Only relative API paths: never follow arbitrary HAL links with credentials.
    if (!/^\/api\/v3(?:\/[A-Za-z0-9_-]+)*$/.test(path)) throw new Error('Ruta inválida: usa /api/v3/... sin query ni URL absoluta.');
    const url = new URL(path, base);
    for (const [key, value] of Object.entries(query)) url.searchParams.set(key, String(value));
    const timeout = AbortSignal.timeout(30000);
    const combined = signal ? AbortSignal.any([signal, timeout]) : timeout;
    // FormData (multipart, p. ej. adjuntos): fetch pone el Content-Type con su boundary.
    const isForm = body instanceof FormData;
    let response;
    try {
      response = await fetchImpl(url, {
        method, redirect: 'manual', signal: combined,
        headers: { Authorization: auth, Accept: binary ? '*/*' : 'application/hal+json', ...(body === undefined || isForm ? {} : { 'Content-Type': 'application/json' }) },
        ...(body === undefined ? {} : { body: isForm ? body : JSON.stringify(body) }),
      });
      // Attachments on external storage redirect to a pre-signed URL: follow it once,
      // HTTPS only and WITHOUT credentials.
      const location = binary && method === 'GET' && response.status >= 300 && response.status < 400 && response.headers.get('location');
      if (location) {
        const target = new URL(location, base);
        if (target.protocol !== 'https:' && !(allowHttp && target.origin === base.origin)) throw new Error('redirect');
        await response.body?.cancel();
        response = await fetchImpl(target, { method: 'GET', redirect: 'manual', signal: combined, headers: { Accept: '*/*' } });
      }
    } catch { throw new Error('No se pudo conectar a OpenProject (red, TLS, cancelación, timeout o redirección no segura).'); }
    if (!response.ok) {
      await response.body?.cancel();
      throw new Error(`OpenProject HTTP ${response.status}. ${response.status === 401 ? 'Revisa o renueva el token local.' : response.status === 403 ? 'Tu usuario no tiene permisos para esta operación.' : response.status === 409 ? 'Vuelve a leer el work package y usa su lockVersion actual.' : 'Revisa parámetros, disponibilidad y URL; no se siguen redirecciones.'}`);
    }
    if (response.status === 204) return { ok: true };
    if (binary) {
      const chunks = [];
      let size = 0;
      for await (const chunk of response.body) {
        size += chunk.byteLength;
        if (size > 10_000_000) throw new Error('Archivo demasiado grande (máx. 10 MB).');
        chunks.push(chunk);
      }
      return { contentType: (response.headers.get('content-type') ?? 'application/octet-stream').split(';')[0].trim(), data: Buffer.concat(chunks) };
    }
    // Bound memory/output without returning truncated, invalid JSON.
    let text = '';
    let bytes = 0;
    const decoder = new TextDecoder();
    for await (const chunk of response.body) {
      bytes += chunk.byteLength;
      if (bytes > 2_000_000) throw new Error('Respuesta demasiado grande. Reduce pageSize o usa filtros.');
      text += decoder.decode(chunk, { stream: true });
    }
    text += decoder.decode();
    try { return redact(JSON.parse(text)); }
    catch { throw new Error('OpenProject devolvió una respuesta JSON inválida.'); }
  };
}
