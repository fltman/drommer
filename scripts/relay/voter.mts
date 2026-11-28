// One invented audience member on presenter-2's own relay: joins by code with a fresh voter id, votes for the given
// option (0-based), and leaves once the vote is acknowledged. Used to fill a room with invented votes (the series
// film: a result that looks like a real room, not one vote at 100 %).
import { readFileSync } from 'node:fs';
import { randomBytes } from 'node:crypto';
// presenter-2's code, read where it lies (never changed): the run's working directory, or PRESENTER2.
const P2 = process.env.PRESENTER2 ?? process.cwd();
const { WebSocket } = await import(`${P2}/node_modules/ws/wrapper.mjs`);
const [origin, linkFile, optionArg] = process.argv.slice(2);
const option = Number(optionArg);
const code = new URL(readFileSync(linkFile, 'utf8')).searchParams.get('code')!;
const ws = new WebSocket(origin.replace(/^http/, 'ws') + '/audience/join');
let voted = false;
const done = (ok: boolean, why: string) => { console.log(`${ok ? 'ok' : 'FAIL'}: ${why}`); ws.close(); process.exit(ok ? 0 : 1); };
setTimeout(() => done(false, 'timed out'), 10000);
ws.on('open', () => ws.send(JSON.stringify({ code, voter: randomBytes(32).toString('hex') })));
ws.on('message', raw => {
  const m = JSON.parse(raw.toString());
  if (m.type === 'snapshot' && m.poll && m.poll.open && !voted) {
    voted = true;
    ws.send(JSON.stringify({ type: 'vote', id: `voter-${randomBytes(6).toString('hex')}`, pollId: m.poll.id, option }));
  }
  if (m.type === 'ack') done(!m.error, m.error ? `vote refused: ${m.error}` : `voted ${option}`);
});
