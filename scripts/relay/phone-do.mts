// A phone on presenter-2's own relay with its own crypto: sends the given commands one by one, each after the ack of
// the one before, and prints the step it sees. Exits 0 when every command was acknowledged without an error.
import { readFileSync } from 'node:fs';
// presenter-2's code, read where it lies (never changed): the run's working directory, or PRESENTER2.
const P2 = process.env.PRESENTER2 ?? process.cwd();
const { WebSocket } = await import(`${P2}/node_modules/ws/wrapper.mjs`);
const { decryptRelay, encryptRelay, relayKey } = await import(`${P2}/shared/relay.ts`);
const [linkFile, ...commands] = process.argv.slice(2);
const link = new URL(readFileSync(linkFile, 'utf8').trim());
const params = new URLSearchParams(link.hash.slice(1));
const room = params.get('room')!, token = params.get('token')!, key = await relayKey(params.get('key')!);
const ws = new WebSocket(link.origin.replace(/^http/, 'ws') + '/relay/phone');
// seq rises across runs too (hundredths of a second, under the protocol's 1e12): the host drops a phone's repeated seq
// as a replay, so a second run's seq 1 got no ack.
let epoch = 0, sentAt = -1, n = 0;
const done = (ok: boolean, why: string) => { console.log(`${ok ? 'ok' : 'FAIL'}: ${why}`); ws.close(); process.exit(ok ? 0 : 1); };
setTimeout(() => done(false, 'timed out'), 15000);
const sendNext = async () => {
  if (n >= commands.length) return done(true, `sent ${commands.join(', ')}`);
  const id = `e2e-phone-${Date.now()}-${n}`.padEnd(16, '0');
  sentAt = n;
  ws.send(JSON.stringify({ type: 'command', packet: await encryptRelay(key, room, 'phone', { type: 'command', id, epoch, command: commands[n], phone: '0e2e0000000000000000aaaa', seq: Math.floor(Date.now() / 10) + n }) }));
};
ws.on('open', () => ws.send(JSON.stringify({ room, token })));
ws.on('message', async raw => {
  const m = JSON.parse(raw.toString());
  if (m.type === 'offline') { console.log('relay says the Mac is offline'); return; }
  if (!m.packet) return;
  const v = await decryptRelay(key, room, 'host', m.packet);
  if (v.type === 'snapshot') {
    epoch = v.value.epoch;
    console.log(`snapshot: "${v.value.title}" step ${v.value.step}/${v.value.count} "${v.value.current.title}" notes ${JSON.stringify(v.value.current.notes)}${v.value.glitchStartedAt ? ' (glitch)' : ''}`);
    if (sentAt < 0) await sendNext();
  } else if (v.type === 'ack') {
    if (v.error) return done(false, `${commands[n]}: ${v.error}`);
    console.log(`ack ${commands[n]}`); n++; await sendNext();
  }
});
