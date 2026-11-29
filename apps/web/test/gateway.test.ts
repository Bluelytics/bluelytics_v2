import { describe, expect, it } from 'vitest';
import { cacheableRequest, finalizeResponse, isMcpRequest, legacyResponse } from '../src/lib/gateway.ts';

describe('gateway', () => {
  it('moves the retired evolution pages to the history hub with a 301', () => {
    for (const [from, to] of [['/evolucion', '/historico'], ['/en/evolution', '/en/history'], ['/evolucion/', '/historico']]) {
      const response = legacyResponse(new Request(`https://bluelytics.com.ar${from}`));
      expect(response?.status).toBe(301);
      expect(response?.headers.get('Location')).toBe(to);
    }
    expect(legacyResponse(new Request('https://bluelytics.com.ar/historico'))).toBeNull();
  });

  it('marks every non-production host noindex', () => {
    const page = () => new Response('ok', { headers: { 'Content-Type': 'text/html' } });
    const shadow = finalizeResponse(new Request('https://v2.bluelytics.com.ar/'), page(), 'bluelytics.com.ar');
    const production = finalizeResponse(new Request('https://bluelytics.com.ar/'), page(), 'bluelytics.com.ar');
    expect(shadow.headers.get('X-Robots-Tag')).toBe('noindex');
    expect(production.headers.get('X-Robots-Tag')).toBeNull();
    expect(production.headers.get('X-Content-Type-Options')).toBe('nosniff');
  });

  it('drops tracking parameters before the cached entrypoint', () => {
    expect(cacheableRequest(new Request('https://bluelytics.com.ar/?utm_source=x&fbclid=1')).url).toBe('https://bluelytics.com.ar/');
    expect(cacheableRequest(new Request('https://bluelytics.com.ar/widget?lang=en&gclid=2')).url).toBe('https://bluelytics.com.ar/widget?lang=en');
    const post = new Request('https://bluelytics.com.ar/?utm_source=x', { method: 'POST' });
    expect(cacheableRequest(post)).toBe(post);
  });

  it('serves the app privacy policy at /privacy.html, the URL registered with the stores', async () => {
    const response = legacyResponse(new Request('https://bluelytics.com.ar/privacy.html'));
    expect(response?.status).toBe(200);
    expect(response?.headers.get('Content-Type')).toBe('text/html; charset=utf-8');
    const body = await (response as Response).text();
    expect(body).toContain('Política de privacidad');
    expect(body).toContain('Privacy Policy');
    expect(body).not.toContain('Google Play Services');
  });

  it('redirects /index.html home and leaves other paths to Astro', () => {
    const response = legacyResponse(new Request('https://bluelytics.com.ar/index.html'));
    expect(response?.status).toBe(301);
    expect(response?.headers.get('Location')).toBe('/');
    expect(legacyResponse(new Request('https://bluelytics.com.ar/'))).toBeNull();
  });
});

describe('MCP on /mcp', () => {
  const req = (method: string, path = '/mcp', headers: Record<string, string> = {}) => new Request(`https://bluelytics.com.ar${path}`, { method, headers });

  it('sends client traffic to the MCP server', () => {
    expect(isMcpRequest(req('POST'))).toBe(true);
    expect(isMcpRequest(req('OPTIONS'))).toBe(true);
    expect(isMcpRequest(req('DELETE'))).toBe(true);
    expect(isMcpRequest(req('GET', '/mcp', { Accept: 'text/event-stream' }))).toBe(true);
  });

  it('leaves the documentation page and every other path to the site', () => {
    expect(isMcpRequest(req('GET', '/mcp', { Accept: 'text/html,application/xhtml+xml' }))).toBe(false);
    expect(isMcpRequest(req('HEAD'))).toBe(false);
    expect(isMcpRequest(req('POST', '/en/mcp'))).toBe(false);
    expect(isMcpRequest(req('POST', '/mcp/'))).toBe(false);
    expect(isMcpRequest(req('POST', '/api'))).toBe(false);
  });
});
