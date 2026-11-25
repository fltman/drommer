// The phone remote: reads the room, token and key from the link's fragment (never sent anywhere), shows the Mac's
// encrypted snapshot and sends commands, one at a time, each waiting for its acknowledgement.
import { relayKey, encryptRelay, decryptRelay, randomId, sv } from '/crypto.js';
const t = sv
  ? { now: 'Nu', next: 'Sedan:', prev: 'Bakåt', nextB: 'Nästa', confirm: 'Visa nästa steg', dismiss: 'Inte nu', hold: 'Håll', black: 'Svart', timer: 'Tid', open: 'Öppna röstning', close: 'Stäng', reveal: 'Visa resultat', hide: 'Dölj', offline: 'Datorn är inte ansluten just nu. Kontrollerna är av tills den är tillbaka.', connecting: 'Ansluter…', ended: 'Den här koden gäller inte längre. Skanna en ny.', badLink: 'Länken är ofullständig. Skanna koden igen.', step: (a, b) => `Steg ${a} av ${b}`, the: 'Avslutad' }
  : { now: 'Now', next: 'Next:', prev: 'Back', nextB: 'Next', confirm: 'Show Next Step', dismiss: 'Not Now', hold: 'Hold', black: 'Black', timer: 'Timer', open: 'Open Voting', close: 'Close', reveal: 'Show Result', hide: 'Hide', offline: 'The computer isn’t connected right now. The controls are off until it is back.', connecting: 'Connecting…', ended: 'This code no longer works. Scan a new one.', badLink: 'The link is incomplete. Scan the code again.', step: (a, b) => `Step ${a} of ${b}`, the: 'Ended' };
const $ = (id) => document.getElementById(id);
const label = { prev: t.prev, nextButton: t.nextB, confirm: t.confirm, dismiss: t.dismiss, hold: t.hold, blackout: t.black, timer: t.timer, pollOpen: t.open, pollClose: t.close, pollReveal: t.reveal, pollHide: t.hide };
for (const [id, text] of Object.entries(label)) $(id).textContent = text;
$('nowLabel').textContent = t.now; $('nextLabel').textContent = t.next;
const params = new URLSearchParams(location.hash.slice(1));
const room = params.get('room'), token = params.get('token'), secret = params.get('key');
history.replaceState(null, '', location.pathname);   // the key leaves the address bar and the history
let key, ws, snapshot = null, waiting = null, online = false;
const setStatus = (s) => { $('status').textContent = s; };
const buttons = ['prev', 'nextButton', 'confirm', 'dismiss', 'hold', 'blackout', 'timer', 'pollOpen', 'pollClose', 'pollReveal', 'pollHide', 'glitch'];
const enable = () => { for (const b of buttons) $(b).disabled = !online || !snapshot || waiting !== null; };
function render() {
  const s = snapshot; if (!s) return;
  $('title').textContent = s.title;
  $('where').textContent = t.step(s.step + 1, s.count) + (s.held ? ' · ' + t.hold : '') + (s.blackout ? ' · ' + t.black : '');
  $('current').textContent = [s.current.title, s.current.accent].filter(Boolean).join(' ');
  $('notes').replaceChildren(...(s.current.notes || []).map((n) => Object.assign(document.createElement('li'), { textContent: n })));
  $('next').textContent = s.next || '—';
  const support = [s.coach, s.question, s.answer].filter(Boolean).join(' · ');
  $('support').hidden = !support; $('support').textContent = support;
  $('suggestion').hidden = !s.suggestion; $('reason').textContent = s.suggestion?.reason || '';
}
setInterval(() => {
  if (!snapshot) return;
  const ms = snapshot.elapsed + (snapshot.runningSince ? Date.now() - snapshot.runningSince : 0);
  const sec = Math.floor(ms / 1000); $('clock').textContent = `${Math.floor(sec / 60)}:${String(sec % 60).padStart(2, '0')}`;
}, 500);
// Replay guard: this page's own id and a count that only goes up; the Mac refuses a count it has seen (a relay that
// keeps a packet can't play it again).
const phone = randomId(); let seq = 0;
async function command(name) {
  if (!online || !snapshot || waiting) return;
  const id = 'phone-' + randomId();
  waiting = id; enable();
  ws.send(JSON.stringify({ type: 'command', packet: await encryptRelay(key, room, 'phone', { type: 'command', id, epoch: snapshot.epoch, command: name, phone, seq: ++seq }) }));
  setTimeout(() => { if (waiting === id) { waiting = null; enable(); } }, 6000);
}
const map = { prev: 'prev', nextButton: 'next', confirm: 'confirm', dismiss: 'dismiss', hold: 'hold', blackout: 'blackout', timer: 'timer', pollOpen: 'poll-open', pollClose: 'poll-close', pollReveal: 'poll-reveal', pollHide: 'poll-hide', glitch: 'glitch' };
for (const [id, name] of Object.entries(map)) $(id).addEventListener('click', () => command(name));
function connect() {
  setStatus(t.connecting);
  ws = new WebSocket(location.origin.replace(/^http/, 'ws') + '/relay/phone');
  ws.onopen = () => ws.send(JSON.stringify({ room, token }));
  ws.onmessage = async (event) => {
    const m = JSON.parse(event.data);
    if (m.type === 'offline') { online = false; setStatus(t.offline); enable(); return; }
    if (!m.packet) return;
    let v; try { v = await decryptRelay(key, room, 'host', m.packet); } catch { return; }   // not from the Mac: ignored
    if (v.type === 'snapshot') { snapshot = v.value; online = true; setStatus(''); render(); }
    if (v.type === 'ack' && v.id === waiting) { waiting = null; if (v.error) setStatus(v.error); }
    enable();
  };
  ws.onclose = (event) => { online = false; enable(); if (event.code === 4001) { setStatus(t.ended); return; } setStatus(t.offline); setTimeout(connect, 2000); };
}
if (!/^[a-f0-9]{64}$/.test(room || '') || !/^[a-f0-9]{64}$/.test(token || '') || !/^[a-f0-9]{64}$/.test(secret || '')) setStatus(t.badLink);
else relayKey(secret).then((k) => { key = k; enable(); connect(); });
