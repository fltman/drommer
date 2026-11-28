// presenter-2's own relay (server/relay-server.ts), run unchanged on 127.0.0.1 for Drömmer's protocol check.
// presenter-2's code, read where it lies (never changed): the run's working directory, or PRESENTER2.
const P2 = process.env.PRESENTER2 ?? process.cwd();
const { createRelayServer } = await import(`${P2}/server/relay-server.ts`);
const [port, secret] = process.argv.slice(2);
createRelayServer(secret).listen(Number(port), '127.0.0.1', () => console.log(`relay on ${port}`));
