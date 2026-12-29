'use strict';
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const PORT = Number(process.env.PORT || 10000);
const ADMIN_USERNAME = process.env.ADMIN_USERNAME || '';
const ADMIN_PASSWORD = process.env.ADMIN_PASSWORD || '';
const FIVEM_API_URL = (process.env.FIVEM_API_URL || '').replace(/\/$/, '');
const FIVEM_API_TOKEN = process.env.FIVEM_API_TOKEN || '';
const PUBLIC_DIR = path.join(__dirname, 'public');
const sessions = new Map();
const attempts = new Map();
const SESSION_MS = 8 * 60 * 60 * 1000;

function hash(v) { return crypto.createHash('sha256').update(String(v)).digest(); }
function equal(a, b) { const x = hash(a), y = hash(b); return crypto.timingSafeEqual(x, y); }
function send(res, status, data, headers = {}) {
  const body = (typeof data === 'string' || Buffer.isBuffer(data)) ? data : JSON.stringify(data);
  res.writeHead(status, { 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff', 'Referrer-Policy': 'no-referrer', ...headers });
  res.end(body);
}
function cookie(req, name) {
  const raw = req.headers.cookie || '';
  const found = raw.split(';').map(x => x.trim()).find(x => x.startsWith(name + '='));
  return found ? decodeURIComponent(found.slice(name.length + 1)) : '';
}
function sessionFor(req) {
  const id = cookie(req, 'glrp_session');
  const s = sessions.get(id);
  if (!s || s.expires < Date.now()) { if (id) sessions.delete(id); return null; }
  s.expires = Date.now() + SESSION_MS;
  return s;
}
function jsonBody(req, max = 8192) {
  return new Promise((resolve, reject) => {
    let raw = '';
    req.on('data', chunk => { raw += chunk; if (raw.length > max) { reject(new Error('Aanvraag te groot')); req.destroy(); } });
    req.on('end', () => { try { resolve(raw ? JSON.parse(raw) : {}); } catch { reject(new Error('Ongeldige JSON')); } });
    req.on('error', reject);
  });
}
function sameOrigin(req) {
  const origin = req.headers.origin;
  if (!origin) return true;
  try { return new URL(origin).host === req.headers.host; } catch { return false; }
}
function configError() {
  if (!ADMIN_USERNAME || !ADMIN_PASSWORD || ADMIN_PASSWORD.length < 16) return 'Stel ADMIN_USERNAME en een ADMIN_PASSWORD van minimaal 16 tekens in bij Render.';
  if (!FIVEM_API_URL || !FIVEM_API_TOKEN || FIVEM_API_TOKEN.length < 32) return 'Stel FIVEM_API_URL en FIVEM_API_TOKEN in bij Render.';
  let u; try { u = new URL(FIVEM_API_URL); } catch { return 'FIVEM_API_URL is geen geldige URL.'; }
  if (u.protocol !== 'https:' && !['localhost', '127.0.0.1'].includes(u.hostname)) return 'FIVEM_API_URL moet HTTPS gebruiken. Gebruik voor HTTP een beveiligde HTTPS-tunnel/reverse proxy.';
  return '';
}
async function proxyFiveM(route, method, body) {
  const url = FIVEM_API_URL + route;
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 12000);
  try {
    const response = await fetch(url, {
      method,
      headers: { 'Authorization': `Bearer ${FIVEM_API_TOKEN}`, ...(body ? { 'Content-Type': 'application/json' } : {}) },
      body: body ? JSON.stringify(body) : undefined,
      signal: controller.signal,
    });
    const text = await response.text();
    let data; try { data = JSON.parse(text); } catch { data = { ok: false, error: 'FiveM gaf geen geldige JSON terug.' }; }
    if (!response.ok) throw new Error(data.error || `FiveM API antwoordde met HTTP ${response.status}`);
    return data;
  } finally { clearTimeout(timeout); }
}
const server = http.createServer(async (req, res) => {
  const pathname = new URL(req.url, `http://${req.headers.host || 'localhost'}`).pathname;
  try {
    if (req.method === 'GET' && pathname === '/health') return send(res, 200, { ok: true, service: 'GLRP Shield' });
    if (req.method === 'POST' && pathname === '/api/login') {
      if (!sameOrigin(req)) return send(res, 403, { ok: false, error: 'Ongeldige herkomst.' });
      const ip = req.headers['x-forwarded-for']?.split(',')[0]?.trim() || req.socket.remoteAddress || 'unknown';
      const a = attempts.get(ip) || { count: 0, until: 0 };
      if (a.until > Date.now() && a.count >= 8) return send(res, 429, { ok: false, error: 'Te veel inlogpogingen. Probeer later opnieuw.' });
      const input = await jsonBody(req, 2048);
      if (!ADMIN_USERNAME || !ADMIN_PASSWORD) return send(res, 503, { ok: false, error: 'Adminlogin is nog niet ingesteld in Render.' });
      if (typeof input.username !== 'string' || typeof input.password !== 'string' || !equal(input.username, ADMIN_USERNAME) || !equal(input.password, ADMIN_PASSWORD)) {
        a.count += 1; a.until = Date.now() + 10 * 60 * 1000; attempts.set(ip, a);
        return send(res, 401, { ok: false, error: 'Gebruikersnaam of wachtwoord is onjuist.' });
      }
      attempts.delete(ip);
      const id = crypto.randomBytes(32).toString('hex');
      sessions.set(id, { expires: Date.now() + SESSION_MS });
      return send(res, 200, { ok: true }, { 'Set-Cookie': `glrp_session=${id}; HttpOnly; Secure; SameSite=Strict; Path=/; Max-Age=${SESSION_MS / 1000}` });
    }
    if (req.method === 'POST' && pathname === '/api/logout') {
      if (!sameOrigin(req)) return send(res, 403, { ok: false, error: 'Ongeldige herkomst.' });
      const id = cookie(req, 'glrp_session'); sessions.delete(id);
      return send(res, 200, { ok: true }, { 'Set-Cookie': 'glrp_session=; HttpOnly; Secure; SameSite=Strict; Path=/; Max-Age=0' });
    }
    if (pathname.startsWith('/api/')) {
      if (!sessionFor(req)) return send(res, 401, { ok: false, error: 'Je sessie is verlopen. Log opnieuw in.' });
      if (!sameOrigin(req)) return send(res, 403, { ok: false, error: 'Ongeldige herkomst.' });
      const cfg = configError(); if (cfg) return send(res, 503, { ok: false, error: cfg });
      if (req.method === 'GET' && pathname === '/api/data') {
        const result = await proxyFiveM('/api/data', 'GET');
        return send(res, 200, result);
      }
      if (req.method === 'POST' && pathname === '/api/action') {
        const body = await jsonBody(req);
        const allowed = ['kick', 'ban', 'unban', 'setDetection'];
        if (!allowed.includes(body.action)) return send(res, 400, { ok: false, error: 'Deze actie is niet toegestaan.' });
        const result = await proxyFiveM('/api/action', 'POST', body);
        return send(res, 200, result);
      }
      return send(res, 404, { ok: false, error: 'API-route niet gevonden.' });
    }
    if (req.method !== 'GET' && req.method !== 'HEAD') return send(res, 405, 'Methode niet toegestaan');
    const file = pathname === '/' ? 'index.html' : pathname.slice(1);
    if (!['index.html', 'app.js', 'style.css'].includes(file)) return send(res, 404, 'Niet gevonden');
    const full = path.join(PUBLIC_DIR, file);
    const content = fs.readFileSync(full);
    const type = file.endsWith('.html') ? 'text/html; charset=utf-8' : file.endsWith('.css') ? 'text/css; charset=utf-8' : 'application/javascript; charset=utf-8';
    return send(res, 200, req.method === 'HEAD' ? '' : content, { 'Content-Type': type, 'Content-Security-Policy': "default-src 'self'; connect-src 'self'; style-src 'self' 'unsafe-inline'; script-src 'self'; img-src 'self' data:; base-uri 'none'; frame-ancestors 'none'" });
  } catch (err) {
    const msg = err.name === 'AbortError' ? 'Verbinding met FiveM duurde te lang.' : (err.message || 'Interne fout.');
    return send(res, 502, { ok: false, error: msg });
  }
});
server.listen(PORT, '0.0.0.0', () => console.log(`GLRP Shield webpanel luistert op ${PORT}`));
