// presenter-2's own relay (server/relay-server.ts), run unchanged on 127.0.0.1 for Drömmer's protocol check.
import { createRelayServer } from '~/Projekt/presenter-2/server/relay-server.ts';
const [port, secret] = process.argv.slice(2);
createRelayServer(secret).listen(Number(port), '127.0.0.1', () => console.log(`relay on ${port}`));
