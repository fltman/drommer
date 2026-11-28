// A phone, with presenter-2's own crypto (shared/relay.ts): reads Drömmer's snapshot, sends Next, expects the ack and
// a new snapshot on step 2. Prints what it saw; exits 0 only if all of it happened.
import { readFileSync } from 'node:fs';
// presenter-2's code, read where it lies (never changed): the run's working directory, or PRESENTER2.
const P2 = process.env.PRESENTER2 ?? process.cwd();
const { WebSocket } = await import(`${P2}/node_modules/ws/wrapper.mjs`);
const { decryptRelay, encryptRelay, relayKey } = await import(`${P2}/shared/relay.ts`);
const [origin, linkFile] = process.argv.slice(2);
const link = readFileSync(linkFile, 'utf8');
const params = new URLSearchParams(link.split('#')[1]);
const room = params.get('room')!, token = params.get('token')!, key = await relayKey(params.get('key')!);
const ws = new WebSocket(origin.replace(/^http/, 'ws') + '/relay/phone');
let sent = false, acked = false, steps: number[] = [];
const done = (ok: boolean, why: string) => { console.log(`${ok ? 'ok' : 'FAIL'}: ${why} (steps seen ${steps.join(',')})`); ws.close(); process.exit(ok ? 0 : 1); };
setTimeout(() => done(false, 'timed out'), 10000);
ws.on('open', () => ws.send(JSON.stringify({ room, token })));
ws.on('message', async raw => {
  const m = JSON.parse(raw.toString());
  if (m.type === 'offline') return;
  const value = await decryptRelay(key, room, 'host', m.packet);
  if (value.type === 'snapshot') {
    steps.push(value.value.step);
    console.log(`snapshot: "${value.value.title}" step ${value.value.step}/${value.value.count}, notes ${JSON.stringify(value.value.current.notes)}, next "${value.value.next}"`);
    if (!sent) {
      sent = true;
      const packet = await encryptRelay(key, room, 'phone', { type: 'command', id: 'phone-check-000001', epoch: value.value.epoch, command: 'next' });
      ws.send(JSON.stringify({ type: 'command', packet }));
    } else if (acked && value.value.step === 1) done(true, 'Next moved the talk and the phone saw it');
  }
  if (value.type === 'ack') { acked = true; console.log(`ack ${value.id}${value.error ? ' error ' + value.error : ''}`); }
});
