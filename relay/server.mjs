// Drömmer's phone relay: the computer and the phones connect out to it; it forwards AES-GCM packets it can't read
// (the key is only on the Mac and in the phone link's fragment). Polls have their own public rooms and carry only the
// question, the answers and the counts. A port of presenter-2's relay-server.ts and audience-relay.ts (same protocol),
// with no dependencies but `ws`. Run it behind HTTPS. Environment: RELAY_SECRET (at least 32 characters, required),
// PORT (default 4320), BIND_HOST (default 127.0.0.1), SMS_KEY (optional, at least 32 characters: turns on the audience
// SMS bridge, below).
//
// The SMS bridge (optional): an SMS provider (for example 46elks) posts each incoming text to /sms/in/<SMS_KEY>, and
// Drömmer fetches one waiting text at a time from /sms/next/<SMS_KEY>, as presenter-2's fetch-messages.php did. Only the
// message text is kept, never the sender's number; in memory only, at most 200, each for an hour.
import { createServer } from 'node:http';
import { randomInt, randomUUID, timingSafeEqual } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { WebSocket, WebSocketServer } from 'ws';

const here = (f) => fileURLToPath(new URL(f, import.meta.url));
const equal = (a, b) => typeof a === 'string' && Buffer.byteLength(a) === Buffer.byteLength(b) && timingSafeEqual(Buffer.from(a), Buffer.from(b));
const token = (v) => typeof v === 'string' && /^[a-f0-9]{64}$/.test(v);
const send = (ws, value, limit = 500000) => { if (ws?.readyState === WebSocket.OPEN && ws.bufferedAmount < limit) ws.send(JSON.stringify(value)); };
const files = {
  '/remote': ['public/remote.html', 'text/html; charset=utf-8'], '/join': ['public/join.html', 'text/html; charset=utf-8'],
  '/app.css': ['public/app.css', 'text/css; charset=utf-8'], '/crypto.js': ['public/crypto.js', 'text/javascript; charset=utf-8'],
  '/remote.js': ['public/remote.js', 'text/javascript; charset=utf-8'], '/join.js': ['public/join.js', 'text/javascript; charset=utf-8'],
};
const pages = Object.fromEntries(Object.entries(files).map(([path, [file, type]]) => [path, { body: readFileSync(here(file)), type }]));
const headers = { 'Referrer-Policy': 'no-referrer', 'X-Content-Type-Options': 'nosniff', 'Cache-Control': 'no-store',
  'Content-Security-Policy': "default-src 'none'; frame-ancestors 'none'" };
// The pages may talk only to this relay: 'self', and its own wss:// (older Safari doesn't count wss as 'self').
const pageCSP = (host) => {
  const own = /^[a-z0-9.-]+(?::\d{1,5})?$/i.test(host || '') ? ` wss://${host}` : '';
  return `default-src 'self'; connect-src 'self'${own}; style-src 'self'; img-src 'self' data:; base-uri 'none'; form-action 'self'; frame-ancestors 'none'`;
};
// Limits per client address (behind Caddy: the address Caddy saw). Generous: a venue's Wi-Fi puts a whole audience
// behind one address.
const LIMITS = { open: 60, pending: 10, joinsPerMinute: 90, failedCodes: 20, failedWindow: 600000, helloMs: 2000 };
const bidi = /[\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]/g;
const sameOrigin = (req) => { if (!req.headers.origin) return true; try { return new URL(req.headers.origin).host === req.headers.host; } catch { return false; } };

/** The client's address: the socket's, or, when the socket comes from a proxy on this machine or a private network
 *  (Caddy in compose), the last address that proxy put in X-Forwarded-For. */
export function clientAddress(req) {
  const socket = String(req.socket?.remoteAddress || '').replace(/^::ffff:/, '');
  const proxied = /^(?:127\.|10\.|192\.168\.|172\.(?:1[6-9]|2\d|3[01])\.|::1$|f[cd])/i.test(socket);
  if (!proxied) return socket;
  const forwarded = String(req.headers['x-forwarded-for'] || '').split(',').map((s) => s.trim()).filter(Boolean);
  return (forwarded.at(-1) || socket).replace(/^::ffff:/, '');
}

export function createRelayServer(secret, smsKey = '') {
  if (!secret || secret.length < 32) throw new Error('Set RELAY_SECRET to at least 32 characters.');
  if (smsKey && smsKey.length < 32) throw new Error('Set SMS_KEY to at least 32 characters, or leave it out.');
  const texts = [];   // { text, at }: the SMS bridge's waiting messages
  const server = createServer((req, res) => {
    const path = (req.url || '/').split('?')[0];
    if (smsKey && path.startsWith('/sms/')) { sms(req, res, path); return; }
    if (req.method !== 'GET') { res.writeHead(405, headers).end(); return; }
    if (path === '/health') { res.writeHead(200, { ...headers, 'Content-Type': 'application/json' }).end('{"ok":true}'); return; }
    if (path === '/') { res.writeHead(302, { ...headers, Location: '/join' }).end(); return; }
    const page = pages[path];
    if (!page) { res.writeHead(404, headers).end(); return; }
    res.writeHead(200, { ...headers, 'Content-Security-Policy': pageCSP(req.headers.host), 'Content-Type': page.type }).end(page.body);
  });
  // The key in the Authorization header (Bearer, or Basic with any user name: https://sms:KEY@host/sms/in) stays out
  // of URLs and so out of every log; the key as the last path segment (/sms/in/KEY) still works.
  function smsKeyOf(req, pathKey) {
    const auth = String(req.headers.authorization || '');
    if (auth.startsWith('Bearer ')) return auth.slice(7);
    if (auth.startsWith('Basic ')) { const d = Buffer.from(auth.slice(6), 'base64').toString('utf8'); return d.slice(d.indexOf(':') + 1); }
    return pathKey;
  }
  function sms(req, res, path) {
    const [, , what, pathKey] = path.split('/');
    if (!equal(smsKeyOf(req, pathKey), smsKey)) { res.writeHead(404, headers).end(); return; }
    const now = Date.now();
    while (texts.length && now - texts[0].at > 3600000) texts.shift();
    if (what === 'next' && req.method === 'GET') {
      const t = texts.shift();
      res.writeHead(200, { ...headers, 'Content-Type': 'text/plain; charset=utf-8' }).end(t ? t.text : '');
      return;
    }
    if (what !== 'in' || req.method !== 'POST') { res.writeHead(405, headers).end(); return; }
    let body = '';
    req.setEncoding('utf8');
    req.on('data', (c) => { if (res.headersSent) return; body += c; if (body.length > 8000) { res.writeHead(413, headers).end(); req.destroy(); } });
    req.on('end', () => {
      if (res.writableEnded) return;
      const form = new URLSearchParams(body);
      let text = form.get('message') ?? '';
      if (!text && (req.headers['content-type'] || '').includes('json')) { try { text = String(JSON.parse(body).message ?? ''); } catch { text = ''; } }
      text = text.replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/g, '').replace(bidi, '').trim().slice(0, 1000);
      if (text) { texts.push({ text, at: Date.now() }); if (texts.length > 200) texts.shift(); }
      res.writeHead(200, { ...headers, 'Content-Type': 'text/plain; charset=utf-8' }).end('');   // empty: no reply SMS
    });
  }

  const alive = new WeakSet();
  // The Mac's connections may carry a snapshot with pictures; a phone's or voter's never needs more than 16 KB.
  const hosts = new WebSocketServer({ noServer: true, maxPayload: 260000 });
  const guests = new WebSocketServer({ noServer: true, maxPayload: 16384 });
  const everyone = () => [...hosts.clients, ...guests.clients];
  const addresses = new Map();   // address → { open, pending, joins: [time], fails: [time] }
  const account = (a) => { let r = addresses.get(a); if (!r) { r = { open: 0, pending: 0, joins: [], fails: [] }; addresses.set(a, r); } return r; };
  const recent = (list, ms) => { const now = Date.now(); while (list.length && now - list[0] > ms) list.shift(); return list.length; };

  // The private phone rooms.
  const rooms = new Map();
  const closeRoom = (id, room) => { rooms.delete(id); room.host?.close(4001); for (const p of room.phones) p.close(4001, 'Scan a new code.'); };
  const presence = (room) => send(room.host, { type: 'peers', count: room.phones.size });

  // The public poll rooms.
  const polls = new Map(), codes = new Map();
  const closePoll = (id, room) => { polls.delete(id); codes.delete(room.code); room.host?.close(4001); for (const { ws } of room.clients.values()) ws.close(4001, 'The audience session has ended.'); };

  server.on('upgrade', (req, socket, head) => {
    const kind = { '/relay/host': 'host', '/relay/phone': 'phone', '/audience/host': 'pollHost', '/audience/join': 'voter' }[req.url];
    if (!kind || !sameOrigin(req)) { socket.destroy(); return; }
    const isHost = kind === 'host' || kind === 'pollHost';
    // The Mac is checked first and never counts against the guests' limits, so a flood can't lock it out.
    if (isHost && !equal(req.headers.authorization, `Bearer ${secret}`)) { socket.destroy(); return; }
    const address = clientAddress(req), a = isHost ? null : account(address);
    if (a && (guests.clients.size >= 5000 || a.open >= LIMITS.open || a.pending >= LIMITS.pending)) { socket.destroy(); return; }
    (isHost ? hosts : guests).handleUpgrade(req, socket, head, (ws) => {
      if (a) { a.open++; a.pending++; }
      let pending = true;
      const settle = () => { if (pending && a) a.pending--; pending = false; };
      alive.add(ws); ws.on('pong', () => alive.add(ws)); ws.on('error', () => ws.terminate());
      const timeout = setTimeout(() => ws.terminate(), LIMITS.helloMs);
      ws.on('close', () => { clearTimeout(timeout); settle(); if (a) a.open--; });
      ws.once('message', (raw) => {
        clearTimeout(timeout); settle();
        let hello; try { hello = JSON.parse(raw.toString()); } catch { ws.terminate(); return; }
        if (!hello || typeof hello !== 'object' || Array.isArray(hello)) { ws.terminate(); return; }
        if (kind === 'host' || kind === 'phone') phoneRoom(ws, kind === 'host', hello); else pollRoom(ws, kind === 'pollHost', hello, a);
      });
    });
  });

  function phoneRoom(ws, host, hello) {
    if (!token(hello.room) || !token(hello.token)) { ws.close(4001); return; }
    const id = hello.room;
    let room = rooms.get(id);
    if (host) {
      if (room && (room.host || !equal(hello.token, room.token))) { ws.close(4001); return; }
      if (!room) {
        if (rooms.size >= 128) { ws.close(4001); return; }
        room = { host: ws, token: hello.token, phones: new Set(), expires: Date.now() + 6 * 3600000, offlineAt: 0 }; rooms.set(id, room);
      }
      room.host = ws; room.offlineAt = 0;
      send(ws, { type: 'ready' }); presence(room);
    } else {
      if (!room || !equal(hello.token, room.token) || room.phones.size >= 4 || room.expires <= Date.now()) { ws.close(4001); return; }
      room.phones.add(ws); presence(room);
      send(ws, room.host && room.snapshot ? { type: 'snapshot', packet: room.snapshot } : { type: 'offline' });
    }
    const current = room;
    let windowAt = Date.now(), messages = 0;
    ws.on('message', (raw) => {
      if (rooms.get(id) !== current) { ws.close(4001); return; }
      if (Date.now() - windowAt > 1000) { windowAt = Date.now(); messages = 0; }
      if (++messages > (host ? 60 : 12)) { ws.close(4008); return; }
      let m; try { m = JSON.parse(raw.toString()); } catch { ws.close(4001); return; }
      if (!m || typeof m !== 'object' || Array.isArray(m)) { ws.close(4001); return; }
      if (host && m.type === 'end') { closeRoom(id, current); return; }
      const p = m.packet;
      if (!p || typeof p.iv !== 'string' || !/^[a-f0-9]{24}$/.test(p.iv) || typeof p.data !== 'string' || p.data.length > (host ? 240000 : 8000) || !/^(?:[a-f0-9]{2})+$/.test(p.data)) { ws.close(4001); return; }
      if (host && (m.type === 'snapshot' || m.type === 'ack')) {
        if (m.type === 'snapshot') current.snapshot = p;
        for (const phone of current.phones) send(phone, { type: m.type, packet: p });
      } else if (!host && m.type === 'command') {
        if (current.host) send(current.host, { type: 'command', packet: p }); else send(ws, { type: 'offline' });
      }
    });
    ws.on('close', () => {
      if (host && current.host === ws) { current.host = null; current.offlineAt = Date.now(); delete current.snapshot; for (const phone of current.phones) send(phone, { type: 'offline' }); }
      else { current.phones.delete(ws); presence(current); }
    });
  }

  // Only this projection of a poll passes: never other host data.
  function publicPoll(p) {
    if (p === null) return null;
    if (!p || typeof p.question !== 'string' || !p.question.trim() || p.question.length > 180 || !Array.isArray(p.options) || p.options.length < 2 || p.options.length > 6
      || p.options.some((o) => typeof o !== 'string' || !o.trim() || o.length > 80) || typeof p.id !== 'string' || !/^[a-zA-Z0-9-]{16,100}$/.test(p.id)
      || typeof p.open !== 'boolean' || typeof p.revealed !== 'boolean' || !Number.isInteger(p.total) || p.total < 0 || p.total > 5000) throw new Error('bad poll');
    if (p.revealed && (!Array.isArray(p.counts) || p.counts.length !== p.options.length || p.counts.some((n) => !Number.isInteger(n) || n < 0) || p.counts.reduce((a, b) => a + b, 0) !== p.total)) throw new Error('bad result');
    return { id: p.id, question: p.question.trim(), options: p.options.map((o) => o.trim()), language: p.language === 'en' ? 'en' : 'sv',
      open: p.open, revealed: p.revealed, total: p.total, counts: p.revealed ? [...p.counts] : null };
  }

  function pollRoom(ws, host, hello, a) {
    let room; const connection = randomUUID();
    if (host) {
      if (!token(hello.room) || !token(hello.token)) { ws.close(4001); return; }
      room = polls.get(hello.room);
      if (room && (room.host || !equal(hello.token, room.token))) { ws.close(4001); return; }
      if (!room) {
        if (polls.size >= 64) { ws.close(4001); return; }
        let code; do { code = String(randomInt(100000, 1000000)); } while (codes.has(code));
        room = { id: hello.room, host: ws, token: hello.token, code, clients: new Map(), poll: null, expires: Date.now() + 6 * 3600000, offlineAt: 0 };
        polls.set(hello.room, room); codes.set(code, room);
      }
      room.host = ws; room.offlineAt = 0;
      send(ws, { type: 'ready', code: room.code });
    } else {
      if (typeof hello.code !== 'string' || !/^\d{6}$/.test(hello.code) || !token(hello.voter)) { ws.terminate(); return; }
      // Guessing codes costs: a few wrong ones per address, then nothing for ten minutes. Joins per minute are capped
      // too (every join may bring a new anonymous voter).
      if (recent(a.fails, LIMITS.failedWindow) >= LIMITS.failedCodes || recent(a.joins, 60000) >= LIMITS.joinsPerMinute) { ws.close(4008, 'Too many tries. Wait a little.'); return; }
      a.joins.push(Date.now());
      room = codes.get(hello.code);
      if (!room || room.expires <= Date.now()) { a.fails.push(Date.now()); ws.close(4001, 'The code isn’t active, or the room is full.'); return; }
      if (room.clients.size >= 500) { ws.close(4001, 'The code isn’t active, or the room is full.'); return; }
      room.clients.set(connection, { ws, voter: hello.voter });
      send(ws, room.host ? { type: 'snapshot', poll: room.poll } : { type: 'offline' }, 100000);
    }
    const current = room;
    let windowAt = Date.now(), messages = 0;
    ws.on('message', (raw) => {
      if (codes.get(current.code) !== current) { ws.close(4001); return; }
      if (Date.now() - windowAt > 1000) { windowAt = Date.now(); messages = 0; }
      if (++messages > (host ? 5000 : 8)) { ws.close(4008); return; }
      let m; try { m = JSON.parse(raw.toString()); } catch { ws.close(4001); return; }
      if (!m || typeof m !== 'object' || Array.isArray(m)) { ws.close(4001); return; }
      if (host) {
        if (m.type === 'end') { closePoll(current.id, current); return; }
        if (m.type === 'snapshot') {
          try { current.poll = publicPoll(m.poll); } catch { ws.close(4001); return; }
          for (const { ws: c } of current.clients.values()) send(c, { type: 'snapshot', poll: current.poll }, 100000);
        } else if (m.type === 'ack' && typeof m.connection === 'string' && typeof m.id === 'string' && m.id.length <= 100) {
          const c = current.clients.get(m.connection);
          if (c) send(c.ws, { type: 'ack', id: m.id, error: typeof m.error === 'string' ? m.error.slice(0, 200) : undefined }, 100000);
        }
      } else if (m.type === 'vote' && typeof m.id === 'string' && /^[a-zA-Z0-9-]{16,100}$/.test(m.id) && typeof m.pollId === 'string' && m.pollId.length <= 100 && Number.isInteger(m.option)) {
        if (!current.host) { send(ws, { type: 'offline' }); return; }
        if (!current.poll?.open || m.pollId !== current.poll.id || m.option < 0 || m.option >= current.poll.options.length) {
          send(ws, { type: 'ack', id: m.id, error: 'closed' }, 100000); return;
        }
        send(current.host, { type: 'vote', connection, voter: hello.voter, id: m.id, pollId: m.pollId, option: m.option });
      } else { ws.close(4001); }
    });
    ws.on('close', () => {
      if (host && current.host === ws) { current.host = null; current.offlineAt = Date.now(); current.poll = null; for (const { ws: c } of current.clients.values()) send(c, { type: 'offline' }); }
      else current.clients.delete(connection);
    });
  }

  const sweep = setInterval(() => {
    for (const ws of everyone()) { if (!alive.has(ws)) ws.terminate(); else if (ws.readyState === WebSocket.OPEN) { alive.delete(ws); ws.ping(); } }
    for (const [address, r] of addresses) if (!r.open && !recent(r.joins, 60000) && !recent(r.fails, LIMITS.failedWindow)) addresses.delete(address);
    for (const [id, r] of rooms) if (r.expires <= Date.now() || (r.offlineAt && Date.now() - r.offlineAt > 60000)) closeRoom(id, r);
    for (const [id, r] of polls) if (r.expires <= Date.now() || (r.offlineAt && Date.now() - r.offlineAt > 60000)) closePoll(id, r);
  }, 15000); sweep.unref();
  server.on('close', () => { clearInterval(sweep); for (const ws of everyone()) ws.terminate(); hosts.close(); guests.close(); });
  return server;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const port = Number(process.env.PORT || 4320), host = process.env.BIND_HOST || '127.0.0.1';
  createRelayServer(process.env.RELAY_SECRET || '', process.env.SMS_KEY || '').listen(port, host, () => console.log(`Drömmer relay listening on ${host}:${port}. Put HTTPS in front of it.`));
}
