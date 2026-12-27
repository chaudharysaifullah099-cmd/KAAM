import { signRs256, verifyRs256Jwt, parseJsonB64url } from './crypto.js';

const JWKS_URL = 'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com';
const TOKEN_URL = 'https://oauth2.googleapis.com/token';
const SA_SCOPE = [
  'https://www.googleapis.com/auth/identitytoolkit',
  'https://www.googleapis.com/auth/datastore',
  'https://www.googleapis.com/auth/cloud-platform',
].join(' ');

let jwksCache = { keys: null, exp: 0 };
let saTokenCache = { token: null, exp: 0 };

export function isEmulatorMode(env) {
  return String(env?.KAAM_EMULATOR_MODE || '').trim() === 'true';
}

async function getJwks(forceRefresh = false) {
  const now = Date.now();
  if (!forceRefresh && jwksCache.keys && jwksCache.exp > now) return jwksCache;
  const res = await fetch(JWKS_URL, { cf: { cacheTtl: 3600, cacheEverything: true } });
  if (!res.ok) throw new Error(`JWKS fetch failed: ${res.status}`);
  const data = await res.json();
  // Cache-Control max-age is usually present; keep simple TTL.
  const maxAge = Number((res.headers.get('cache-control') || '').match(/max-age=(\d+)/)?.[1] || 3600);
  jwksCache = { keys: data.keys || [], exp: now + Math.max(60, maxAge - 60) * 1000 };
  return jwksCache;
}

function verifyEmulatorIdTokenPayload(idToken, env) {
  // TEST/EMULATOR ONLY. Never enabled in production mode.
  // Emulator tokens are not signed by Google production JWKS. We still validate
  // shape/issuer/audience/expiry/sub so tests exercise real authz logic.
  const parts = String(idToken || '').split('.');
  if (parts.length !== 3) throw new Error('Malformed JWT');
  const payload = parseJsonB64url(parts[1]);
  const projectId = requiredEnv(env, 'FIREBASE_PROJECT_ID');
  const issuer = `https://securetoken.google.com/${projectId}`;
  const now = Math.floor(Date.now() / 1000);
  if (!payload.sub || typeof payload.sub !== 'string') throw new Error('JWT subject missing');
  if (payload.iss !== issuer) throw new Error('Invalid JWT issuer');
  if (payload.aud !== projectId) throw new Error('Invalid JWT audience');
  if (payload.exp && now >= Number(payload.exp)) throw new Error('JWT expired');
  if (payload.iat && Number(payload.iat) > now + 300) throw new Error('JWT issued in future');
  return payload;
}

export async function verifyFirebaseIdToken(idToken, env) {
  const projectId = requiredEnv(env, 'FIREBASE_PROJECT_ID');
  if (isEmulatorMode(env)) {
    if (!String(env?.FIREBASE_AUTH_EMULATOR_HOST || '').trim()) {
      throw new Error('KAAM_EMULATOR_MODE requires FIREBASE_AUTH_EMULATOR_HOST');
    }
    return verifyEmulatorIdTokenPayload(idToken, env);
  }
  const issuer = `https://securetoken.google.com/${projectId}`;
  const audience = projectId;
  let jwks = await getJwks(false);
  try {
    const { payload } = await verifyRs256Jwt(idToken, { jwks, issuer, audience });
    return payload;
  } catch (e) {
    if (String(e && e.code) === 'KEY_NOT_FOUND' || String(e && e.message).includes('key not found')) {
      jwks = await getJwks(true);
      const { payload } = await verifyRs256Jwt(idToken, { jwks, issuer, audience });
      return payload;
    }
    throw e;
  }
}

export function requiredEnv(env, name) {
  const v = env && env[name];
  if (typeof v === 'string' && v.trim()) return v.trim();
  throw new Error(`Missing required env: ${name}`);
}

function getServiceAccount(env) {
  const raw = requiredEnv(env, 'GOOGLE_SERVICE_ACCOUNT_JSON');
  let obj;
  try { obj = JSON.parse(raw); } catch (_) { throw new Error('GOOGLE_SERVICE_ACCOUNT_JSON is not valid JSON'); }
  const clientEmail = String(obj.client_email || '').trim();
  const privateKey = String(obj.private_key || '').replace(/\\n/g, '\n').trim();
  const projectId = String(obj.project_id || '').trim();
  if (!clientEmail || !privateKey) throw new Error('Service account JSON missing client_email/private_key');
  return { clientEmail, privateKey, projectId };
}

export async function getGoogleAccessToken(env) {
  const now = Math.floor(Date.now() / 1000);
  if (saTokenCache.token && saTokenCache.exp > now + 60) return saTokenCache.token;
  const sa = getServiceAccount(env);
  const iat = now;
  const exp = now + 3600;
  const assertion = await signRs256(sa.privateKey, {
    iss: sa.clientEmail,
    sub: sa.clientEmail,
    aud: TOKEN_URL,
    iat,
    exp,
    scope: SA_SCOPE,
  });
  const body = new URLSearchParams({
    grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
    assertion,
  });
  const res = await fetch(TOKEN_URL, {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body,
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok || !data.access_token) {
    const msg = data.error_description || data.error || `status ${res.status}`;
    throw new Error(`Service account token exchange failed: ${msg}`);
  }
  saTokenCache = { token: data.access_token, exp: now + Number(data.expires_in || 3600) };
  return saTokenCache.token;
}
