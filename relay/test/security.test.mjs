// The relay's limits, on 127.0.0.1 with a fresh port (scripts/relay-security.sh). X-Forwarded-For stands in for
// different client addresses: a socket from this machine counts as Caddy, so the relay believes it.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { WebSocket } from 'ws';
import { clientAddress, createRelayServer } from '../server.mjs';

const secret = 'a'.repeat(40), smsKey = 'k'.repeat(40);
const start = () => new Promise((resolve) => { const s = createRelayServer(secret, smsKey); s.listen(0, '127.0.0.1', () => resolve(s)); });
const url = (s, path) => `ws://127.0.0.1:${s.address().port}${path}`;
const http = (s, path, init) => fetch(`http://127.0.0.1:${s.address().port}${path}`, init);
const open = (s, path, headers = {}) => new Promise((resolve) => {
  const ws = new WebSocket(url(s, path), { headers });
  ws.on('open', () => resolve(ws)); ws.on('error', () => resolve(null)); ws.on('unexpected-response', () => resolve(null));
});
const closed = (ws) => new Promise((resolve) => { if (ws.readyState === WebSocket.CLOSED) resolve(-1); else ws.on('close', (code) => resolve(code)); });
const hex = (n) => [...crypto.getRandomValues(new Uint8Array(n))].map((b) => b.toString(16).padStart(2, '0')).join('');
const pollHost = async (s) => {
  const ws = await open(s, '/audience/host', { authorization: `Bearer ${secret}` });
  const ready = new Promise((resolve) => ws.on('message', (raw) => { const m = JSON.parse(raw); if (m.type === 'ready') resolve(m.code); }));
  ws.send(JSON.stringify({ room: hex(32), token: hex(32) }));
  return { ws, code: await ready };
};

test('a socket that never says hello is cut after two seconds, without waiting for a close frame', async () => {
  const s = await start();
  const ws = await open(s, '/relay/phone', { 'x-forwarded-for': '203.0.113.1' });
  const t = Date.now(); const code = await closed(ws);
  assert.ok(Date.now() - t < 3000, `took ${Date.now() - t} ms`); assert.equal(code, 1006);
  s.close();
});

test('one address can hold only a few pending sockets, and the Mac still gets in', async () => {
  const s = await start();
  const a = await Promise.all(Array.from({ length: 10 }, () => open(s, '/audience/join', { 'x-forwarded-for': '203.0.113.2' })));
  assert.ok(a.every(Boolean));
  assert.equal(await open(s, '/audience/join', { 'x-forwarded-for': '203.0.113.2' }), null, 'the eleventh pending socket');
  assert.ok(await open(s, '/audience/join', { 'x-forwarded-for': '203.0.113.3' }), 'another address');
  const host = await pollHost(s); assert.match(host.code, /^\d{6}$/, 'the Mac is never counted with the guests');
  a.forEach((w) => w.terminate()); host.ws.close(); s.close();
});

test('guessing codes stops after twenty wrong ones', async () => {
  const s = await start();
  const { ws: host, code } = await pollHost(s);
  const wrong = String((Number(code) + 1) % 900000 + 100000);
  for (let i = 0; i < 20; i++) {
    const ws = await open(s, '/audience/join', { 'x-forwarded-for': '203.0.113.4' });
    ws.send(JSON.stringify({ code: wrong, voter: hex(32) })); assert.equal(await closed(ws), 4001);
  }
  const right = await open(s, '/audience/join', { 'x-forwarded-for': '203.0.113.4' });
  right.send(JSON.stringify({ code, voter: hex(32) }));
  assert.equal(await closed(right), 4008, 'even the right code, for ten minutes');
  const other = await open(s, '/audience/join', { 'x-forwarded-for': '203.0.113.5' });
  other.send(JSON.stringify({ code, voter: hex(32) }));
  const first = await new Promise((resolve) => other.once('message', (raw) => resolve(JSON.parse(raw))));
  assert.equal(first.type, 'snapshot', 'another address joins');
  other.close(); host.close(); s.close();
});

test('a voter can send at most 16 KB, and a vote id must be a string', async () => {
  const s = await start();
  const { ws: host, code } = await pollHost(s);
  const big = await open(s, '/audience/join', { 'x-forwarded-for': '203.0.113.6' });
  big.send(JSON.stringify({ code, voter: hex(32) }));
  await new Promise((resolve) => big.once('message', resolve));
  big.send('x'.repeat(20000)); assert.equal(await closed(big), 1009);
  const arr = await open(s, '/audience/join', { 'x-forwarded-for': '203.0.113.6' });
  arr.send(JSON.stringify({ code, voter: hex(32) }));
  await new Promise((resolve) => arr.once('message', resolve));
  arr.send(JSON.stringify({ type: 'vote', id: ['aaaaaaaaaaaaaaaaaaaa'], pollId: 'p', option: 0 }));
  assert.equal(await closed(arr), 4001);
  host.close(); s.close();
});

test('the SMS key works in the Authorization header, and bidi marks are stripped', async () => {
  const s = await start();
  const form = { method: 'POST', headers: { 'content-type': 'application/x-www-form-urlencoded' } };
  assert.equal((await http(s, '/sms/in', { ...form, body: 'message=x' })).status, 404, 'no key');
  assert.equal((await http(s, '/sms/in', { ...form, headers: { ...form.headers, authorization: 'Bearer nope' }, body: 'message=x' })).status, 404);
  assert.equal((await http(s, '/sms/in', { ...form, headers: { ...form.headers, authorization: `Bearer ${smsKey}` }, body: 'message=Hej%E2%80%AEdlr%C3%B6v' })).status, 200);
  const basic = 'Basic ' + Buffer.from(`sms:${smsKey}`).toString('base64');
  assert.equal(await (await http(s, '/sms/next', { headers: { authorization: basic } })).text(), 'Hejdlröv');
  assert.equal((await http(s, `/sms/in/${smsKey}`, { ...form, body: 'message=path' })).status, 200, 'the key in the path still works');
  s.close();
});

test('pages may connect only to their own relay', async () => {
  const s = await start();
  const csp = (await http(s, '/remote')).headers.get('content-security-policy');
  assert.match(csp, /connect-src 'self' wss:\/\/127\.0\.0\.1:\d+;/); assert.match(csp, /base-uri 'none'/); assert.doesNotMatch(csp, /wss: |ws: /);
  s.close();
});

test('X-Forwarded-For counts only from a proxy on this machine or a private network', () => {
  const req = (remoteAddress, xff) => ({ socket: { remoteAddress }, headers: xff ? { 'x-forwarded-for': xff } : {} });
  assert.equal(clientAddress(req('198.51.100.7', '1.2.3.4')), '198.51.100.7');
  assert.equal(clientAddress(req('::ffff:172.18.0.3', '9.9.9.9, 1.2.3.4')), '1.2.3.4');
  assert.equal(clientAddress(req('127.0.0.1')), '127.0.0.1');
});
