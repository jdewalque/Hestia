// Petits outils cryptographiques communs : comparaison de secrets, signature
// HMAC, empreintes et tirages aléatoires.

const encoder = new TextEncoder();

async function sha256(value) {
  return new Uint8Array(await crypto.subtle.digest('SHA-256', encoder.encode(value)));
}

function hex(bytes) {
  return [...bytes].map((b) => b.toString(16).padStart(2, '0')).join('');
}

/** Empreinte SHA-256 en hexadécimal : le serveur ne garde jamais un secret en clair. */
export async function sha256Hex(value) {
  return hex(await sha256(value));
}

/** Compare deux secrets sans révéler, par le temps de réponse, où ils diffèrent. */
export async function sameSecret(a, b) {
  const [x, y] = await Promise.all([sha256(a ?? ''), sha256(b ?? '')]);
  let diff = 0;
  for (let i = 0; i < x.length; i++) diff |= x[i] ^ y[i];
  return diff === 0;
}

export async function hmacHex(secret, body) {
  const key = await crypto.subtle.importKey(
    'raw', encoder.encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign'],
  );
  return hex(new Uint8Array(await crypto.subtle.sign('HMAC', key, encoder.encode(body))));
}

/** Encode en base64 « URL » (sans +, / ni =). */
export function base64url(bytes) {
  const data = typeof bytes === 'string' ? encoder.encode(bytes) : bytes;
  let binary = '';
  for (const b of data) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

/** Identifiant aléatoire de 16 octets (22 caractères). */
export function randomId() {
  return base64url(crypto.getRandomValues(new Uint8Array(16)));
}

// Sans 0, O, 1 ni I : le code se lit et se dicte sans confusion.
const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
export const CODE_LENGTH = 8;

/** Code d'invitation de 8 caractères (40 bits), par exemple « K7MQ-2XPA » sans tiret. */
export function randomCode() {
  // 32 symboles : chaque octet modulo 32 donne un tirage uniforme.
  return [...crypto.getRandomValues(new Uint8Array(CODE_LENGTH))]
    .map((b) => CODE_ALPHABET[b % CODE_ALPHABET.length])
    .join('');
}
