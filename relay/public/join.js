// Voting with a six-digit code: one anonymous voter id per phone (random, kept in this browser), one vote per poll,
// a changed mind replaces it. Only the question, the answers and the counts ever come here.
import { randomId, sv } from '/crypto.js';
const t = sv
  ? { code: 'Skriv koden från scenen', go: 'Gå med', votes: (n) => `${n} röster`, thanks: 'Tack! Du kan ändra dig medan röstningen är öppen.', closed: 'Röstningen är stängd.', waiting: 'Väntar på nästa fråga…', offline: 'Presentatören är inte ansluten just nu.', bad: 'Koden gäller inte, eller så är rummet fullt.' }
  : { code: 'Type the code from the stage', go: 'Join', votes: (n) => `${n} votes`, thanks: 'Thanks! You can change your mind while voting is open.', closed: 'Voting is closed.', waiting: 'Waiting for the next question…', offline: 'The presenter isn’t connected right now.', bad: 'The code isn’t active, or the room is full.' };
const $ = (id) => document.getElementById(id);
$('codeLabel').textContent = t.code; $('go').textContent = t.go;
// The voter id belongs to one code (one talk): kept while the code is the same, so a reload still counts as the same
// phone, and new for the next talk, so votes in different talks can't be linked.
function voterFor(code) {
  let kept; try { kept = JSON.parse(localStorage.getItem('voter') || 'null'); } catch {}
  if (kept && kept.code === code && /^[a-f0-9]{64}$/.test(kept.voter || '')) return kept.voter;
  const voter = randomId() + randomId() + randomId().slice(0, 16);
  try { localStorage.setItem('voter', JSON.stringify({ code, voter })); } catch {}
  return voter;
}
let voter;
let ws, poll = null, chosen = null;
function render() {
  $('poll').hidden = !poll; if (!poll) { $('status').textContent = t.waiting; return; }
  $('question').textContent = poll.question;
  $('options').replaceChildren(...poll.options.map((o, i) => {
    const b = Object.assign(document.createElement('button'), { className: 'option' + (chosen?.poll === poll.id && chosen.option === i ? ' chosen' : ''), textContent: o, disabled: !poll.open });
    b.addEventListener('click', () => vote(i));
    const wrap = document.createElement('div'); wrap.append(b);
    if (poll.revealed && poll.counts) { const bar = document.createElement('div'); bar.className = 'bar'; bar.style.width = `${poll.total ? (100 * poll.counts[i]) / poll.total : 0}%`; wrap.append(bar); }
    return wrap;
  }));
  $('total').textContent = t.votes(poll.total);
  $('status').textContent = poll.open ? (chosen?.poll === poll.id ? t.thanks : '') : t.closed;
}
function vote(option) {
  if (!poll?.open) return;
  chosen = { poll: poll.id, option }; render();
  ws.send(JSON.stringify({ type: 'vote', id: 'vote-' + randomId(), pollId: poll.id, option }));
}
function join(code) {
  $('codeForm').hidden = true;
  ws = new WebSocket(location.origin.replace(/^http/, 'ws') + '/audience/join');
  voter = voterFor(code);
  ws.onopen = () => ws.send(JSON.stringify({ code, voter }));
  ws.onmessage = (event) => {
    const m = JSON.parse(event.data);
    if (m.type === 'offline') { poll = null; $('poll').hidden = true; $('status').textContent = t.offline; return; }
    if (m.type === 'snapshot') { poll = m.poll; render(); }
    if (m.type === 'ack' && m.error) $('status').textContent = t.closed;
  };
  ws.onclose = (event) => { if (event.code === 4008) { setTimeout(() => join(code), 30000); return; } if (event.code === 4001) { $('status').textContent = t.bad; $('codeForm').hidden = false; return; } setTimeout(() => join(code), 2000); };
}
const fromLink = new URLSearchParams(location.search).get('code');
if (/^\d{6}$/.test(fromLink || '')) join(fromLink);
else { $('codeForm').hidden = false; $('codeForm').addEventListener('submit', (e) => { e.preventDefault(); const c = $('code').value.trim(); if (/^\d{6}$/.test(c)) join(c); }); }
