const encoder = new TextEncoder();
const decoder = new TextDecoder();

export function b64urlEncodeBytes(bytes) {
  let s = '';
  const arr = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
  for (let i = 0; i < arr.length; i++) s += String.fromCharCode(arr[i]);
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
}

export function b64urlDecodeToBytes(str) {
  const b64 = str.replace(/-/g, '+').replace(/_/g, '/') + '==='.slice((str.length + 3) % 4);
  const bin = atob(b64);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

export function utf8(s) { return encoder.encode(String(s)); }
export function fromUtf8(bytes) { return decoder.decode(bytes); }

export function jsonB64url(obj) {
  return b64urlEncodeBytes(utf8(JSON.stringify(obj)));
}

export function parseJsonB64url(str) {
  return JSON.parse(fromUtf8(b64urlDecodeToBytes(str)));
}

export function randomId(n = 16) {
  const bytes = new Uint8Array(n);
  crypto.getRandomValues(bytes);
  return b64urlEncodeBytes(bytes).replace(/[^a-zA-Z0-9]/g, '').slice(0, n * 2);
}

function pemToDer(pem) {
  const clean = String(pem)
    .replace(/-----BEGIN [^-]+-----/g, '')
    .replace(/-----END [^-]+-----/g, '')
    .replace(/\s+/g, '');
  const bin = atob(clean);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out.buffer;
}

const keyCache = new Map();

export async function importPkcs8PrivateKey(pem) {
  const cacheKey = 'pkcs8:' + pem.slice(-32);
  if (keyCache.has(cacheKey)) return keyCache.get(cacheKey);
  const key = await crypto.subtle.importKey(
    'pkcs8',
    pemToDer(pem),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  keyCache.set(cacheKey, key);
  return key;
}

export async function importRsaPublicKeyJwk(jwk) {
  const cacheKey = 'jwk:' + (jwk.kid || JSON.stringify(jwk).slice(0, 64));
  if (keyCache.has(cacheKey)) return keyCache.get(cacheKey);
  const key = await crypto.subtle.importKey(
    'jwk',
    jwk,
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['verify'],
  );
  keyCache.set(cacheKey, key);
  return key;
}

export async function signRs256(privateKeyPem, payload) {
  const header = { alg: 'RS256', typ: 'JWT' };
  const unsigned = `${jsonB64url(header)}.${jsonB64url(payload)}`;
  const key = await importPkcs8PrivateKey(privateKeyPem);
  const sig = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, utf8(unsigned));
  return `${unsigned}.${b64urlEncodeBytes(new Uint8Array(sig))}`;
}

export async function verifyRs256Jwt(jwt, { jwks, audience, issuer }) {
  const parts = String(jwt || '').split('.');
  if (parts.length !== 3) throw new Error('Malformed JWT');
  const [h64, p64, s64] = parts;
  const header = parseJsonB64url(h64);
  if (header.alg !== 'RS256') throw new Error('Unsupported JWT alg');
  const payload = parseJsonB64url(p64);
  const kid = header.kid;
  const jwk = (jwks.keys || []).find((k) => k.kid === kid && (k.alg === 'RS256' || !k.alg));
  if (!jwk) {
    const err = new Error('JWT key not found');
    err.code = 'KEY_NOT_FOUND';
    throw err;
  }
  const key = await importRsaPublicKeyJwk(jwk);
  const ok = await crypto.subtle.verify(
    'RSASSA-PKCS1-v1_5',
    key,
    b64urlDecodeToBytes(s64),
    utf8(`${h64}.${p64}`),
  );
  if (!ok) throw new Error('Invalid JWT signature');
  const now = Math.floor(Date.now() / 1000);
  if (payload.exp && now >= Number(payload.exp)) throw new Error('JWT expired');
  if (payload.iat && Number(payload.iat) > now + 300) throw new Error('JWT issued in future');
  if (payload.nbf && now < Number(payload.nbf)) throw new Error('JWT not active');
  if (issuer && payload.iss !== issuer) throw new Error('Invalid JWT issuer');
  if (audience) {
    const aud = payload.aud;
    const okAud = Array.isArray(aud) ? aud.includes(audience) : aud === audience;
    if (!okAud) throw new Error('Invalid JWT audience');
  }
  if (!payload.sub || typeof payload.sub !== 'string') throw new Error('JWT subject missing');
  return { header, payload };
}
