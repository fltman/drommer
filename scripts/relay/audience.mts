// An audience member's phone on presenter-2's own relay: joins by code, votes Tea, waits to see the revealed result.
import { readFileSync } from 'node:fs';
import { randomBytes } from 'node:crypto';
// presenter-2's code, read where it lies (never changed): the run's working directory, or PRESENTER2.
const P2 = process.env.PRESENTER2 ?? process.cwd();
const { WebSocket } = await import(`${P2}/node_modules/ws/wrapper.mjs`);
const [origin, linkFile] = process.argv.slice(2);
const code = new URL(readFileSync(linkFile, 'utf8')).searchParams.get('code')!;
const ws = new WebSocket(origin.replace(/^http/, 'ws') + '/audience/join');
let voted = false, acked = false;
const done = (ok: boolean, why: string) => { console.log(`${ok ? 'ok' : 'FAIL'}: ${why}`); ws.close(); process.exit(ok ? 0 : 1); };
setTimeout(() => done(false, 'timed out'), 15000);
ws.on('open', () => ws.send(JSON.stringify({ code, voter: randomBytes(32).toString('hex') })));
ws.on('message', raw => {
  const m = JSON.parse(raw.toString());
  if (m.type === 'snapshot' && m.poll) {
    console.log(`poll: "${m.poll.question}" open ${m.poll.open} revealed ${m.poll.revealed} total ${m.poll.total} counts ${JSON.stringify(m.poll.counts)}`);
    if (m.poll.open && !voted) { voted = true; ws.send(JSON.stringify({ type: 'vote', id: 'audience-vote-000001', pollId: m.poll.id, option: 1 })); }
    // This vote counted on the second option and the result shown, however many options and other voters the poll
    // has ([0,1] alone; [5,4,2,1] in a room of invented votes): every vote is in the counts, and the second has ours.
    const counts: number[] = Array.isArray(m.poll.counts) ? m.poll.counts : [];
    if (acked && m.poll.revealed && counts[1] >= 1 && counts.reduce((a, b) => a + b, 0) === m.poll.total) done(true, 'the vote was counted and the result shown');
  }
  if (m.type === 'ack') { acked = !m.error; console.log(`ack${m.error ? ' error ' + m.error : ''}`); }
});
