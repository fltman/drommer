// presenter-2's relay crypto (shared/relay.ts), for the phone page: AES-GCM with the room and the direction as
// additional data. The key comes from the link's fragment and never reaches the relay.
const bytes = (hex) => Uint8Array.from(hex.match(/../g) || [], (v) => parseInt(v, 16));
const hex = (v) => [...v].map((b) => b.toString(16).padStart(2, '0')).join('');
const aad = (room, direction) => new TextEncoder().encode(`presenter2:${room}:${direction}`);
export function relayKey(secret) {
  if (!/^[a-f0-9]{64}$/.test(secret)) throw new Error('bad key');
  return crypto.subtle.importKey('raw', bytes(secret), 'AES-GCM', false, ['encrypt', 'decrypt']);
}
export async function encryptRelay(key, room, direction, message) {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const data = await crypto.subtle.encrypt({ name: 'AES-GCM', iv, additionalData: aad(room, direction) }, key, new TextEncoder().encode(JSON.stringify(message)));
  return { iv: hex(iv), data: hex(new Uint8Array(data)) };
}
export async function decryptRelay(key, room, direction, packet) {
  if (!packet || !/^[a-f0-9]{24}$/.test(packet.iv) || typeof packet.data !== 'string' || packet.data.length > 240000 || !/^(?:[a-f0-9]{2})+$/.test(packet.data)) throw new Error('bad packet');
  const data = await crypto.subtle.decrypt({ name: 'AES-GCM', iv: bytes(packet.iv), additionalData: aad(room, direction) }, key, bytes(packet.data));
  return JSON.parse(new TextDecoder().decode(data));
}
export const randomId = () => hex(crypto.getRandomValues(new Uint8Array(12)));
export const sv = (navigator.language || '').toLowerCase().startsWith('sv');
