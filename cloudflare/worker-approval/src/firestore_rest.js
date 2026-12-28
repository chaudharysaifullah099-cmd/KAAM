import { getGoogleAccessToken, requiredEnv, isEmulatorMode } from './firebase_auth.js';

function fsBase(env) {
  const projectId = requiredEnv(env, 'FIREBASE_PROJECT_ID');
  const host = String(env?.FIRESTORE_EMULATOR_HOST || '').trim();
  if (isEmulatorMode(env) && host) {
    return `http://${host}/v1/projects/${projectId}/databases/(default)/documents`;
  }
  return `https://firestore.googleapis.com/v1/projects/${projectId}/databases/(default)/documents`;
}

function docResourceName(env, path) {
  const projectId = requiredEnv(env, 'FIREBASE_PROJECT_ID');
  return `projects/${projectId}/databases/(default)/documents/${path.replace(/^\/+/, '')}`;
}

function idApiBase(env) {
  const host = String(env?.FIREBASE_AUTH_EMULATOR_HOST || '').trim();
  if (isEmulatorMode(env) && host) {
    return `http://${host}/identitytoolkit.googleapis.com/v1`;
  }
  return 'https://identitytoolkit.googleapis.com/v1';
}

async function authedFetch(env, url, init = {}) {
  const headers = new Headers(init.headers || {});
  if (!headers.has('content-type') && init.body) headers.set('content-type', 'application/json');
  if (isEmulatorMode(env)) {
    // Firebase emulators accept unauthenticated admin requests in local test mode.
    headers.set('Authorization', 'Bearer owner');
    return fetch(url, { ...init, headers });
  }
  const token = await getGoogleAccessToken(env);
  headers.set('Authorization', `Bearer ${token}`);
  return fetch(url, { ...init, headers });
}

export function toFsValue(v) {
  if (v === null || v === undefined) return { nullValue: null };
  if (typeof v === 'string') return { stringValue: v };
  if (typeof v === 'boolean') return { booleanValue: v };
  if (typeof v === 'number') {
    if (Number.isInteger(v)) return { integerValue: String(v) };
    return { doubleValue: v };
  }
  if (Array.isArray(v)) return { arrayValue: { values: v.map(toFsValue) } };
  if (typeof v === 'object') {
    const fields = {};
    for (const [k, val] of Object.entries(v)) {
      if (val === undefined) continue;
      fields[k] = toFsValue(val);
    }
    return { mapValue: { fields } };
  }
  return { stringValue: String(v) };
}

export function fromFsValue(v) {
  if (!v || typeof v !== 'object') return null;
  if ('nullValue' in v) return null;
  if ('stringValue' in v) return v.stringValue;
  if ('booleanValue' in v) return v.booleanValue;
  if ('integerValue' in v) return Number(v.integerValue);
  if ('doubleValue' in v) return Number(v.doubleValue);
  if ('arrayValue' in v) return (v.arrayValue.values || []).map(fromFsValue);
  if ('mapValue' in v) return fromFsFields(v.mapValue.fields || {});
  if ('timestampValue' in v) return v.timestampValue;
  return null;
}

export function fromFsFields(fields) {
  const out = {};
  for (const [k, v] of Object.entries(fields || {})) out[k] = fromFsValue(v);
  return out;
}

export function toFsFields(obj) {
  const fields = {};
  for (const [k, v] of Object.entries(obj || {})) {
    if (v === undefined) continue;
    fields[k] = toFsValue(v);
  }
  return fields;
}

export function docName(env, path) {
  // Resource name (used in commit/write payloads).
  return docResourceName(env, path);
}

function docUrl(env, path) {
  return `${fsBase(env)}/${path.replace(/^\/+/, '')}`;
}

export async function getDocument(env, path, txName = null) {
  // Use batchGet for transactional reads to avoid emulator issues with GET ?transaction=...
  // and to work consistently across emulator/production.
  if (txName) {
    const url = `${fsBase(env)}:batchGet`;
    const body = { documents: [docResourceName(env, path)], transaction: txName };
    const res = await authedFetch(env, url, { method: 'POST', body: JSON.stringify(body) });
    const text = await res.text();
    let items = [];
    try { items = JSON.parse(text); } catch (_) {
      // batchGet may return newline-delimited JSON objects in some environments
      items = text.split(/\n+/).map((l) => l.trim()).filter(Boolean).map((l) => { try { return JSON.parse(l); } catch { return null; } }).filter(Boolean);
    }
    if (!Array.isArray(items)) items = [items];
    // find result for our doc (may include missing)
    const found = items.find((it) => it && (it.found || it.missing));
    if (!found) {
      if (!res.ok) throw fsError('batchGet', path, res.status, { message: text.slice(0, 300) });
      return null;
    }
    if (found.missing) return null;
    if (found.found) {
      const data = found.found;
      return { name: data.name, fields: fromFsFields(data.fields || {}), createTime: data.createTime, updateTime: data.updateTime };
    }
    if (!res.ok) throw fsError('batchGet', path, res.status, { message: text.slice(0, 300) });
    return null;
  }

  const res = await authedFetch(env, docUrl(env, path), { method: 'GET' });
  if (res.status === 404) return null;
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw fsError('getDocument', path, res.status, data);
  return { name: data.name, fields: fromFsFields(data.fields || {}), createTime: data.createTime, updateTime: data.updateTime };
}

export async function beginTransaction(env) {
  const url = `${fsBase(env)}:beginTransaction`;
  const res = await authedFetch(env, url, { method: 'POST', body: JSON.stringify({ options: { readWrite: {} } }) });
  const data = await res.json().catch(() => ({}));
  if (!res.ok || !data.transaction) throw fsError('beginTransaction', '', res.status, data);
  return data.transaction;
}

export async function commitTransaction(env, transaction, writes) {
  const url = `${fsBase(env)}:commit`;
  const res = await authedFetch(env, url, { method: 'POST', body: JSON.stringify({ transaction, writes }) });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw fsError('commit', '', res.status, data);
  return data;
}

export async function rollbackTransaction(env, transaction) {
  const url = `${fsBase(env)}:rollback`;
  try {
    await authedFetch(env, url, { method: 'POST', body: JSON.stringify({ transaction }) });
  } catch (_) { /* best effort */ }
}

function fieldPathToDot(path) {
  // simple top-level/nested dotted paths used in this codebase
  return String(path);
}

export function writePatch(env, path, fieldsObj, { updateMask = null, currentExists = undefined } = {}) {
  const name = docName(env, path);
  const write = { update: { name, fields: toFsFields(fieldsObj) } };
  if (updateMask && updateMask.length) {
    write.updateMask = { fieldPaths: updateMask.map(fieldPathToDot) };
  }
  if (currentExists !== undefined) {
    write.currentDocument = { exists: !!currentExists };
  }
  return write;
}

export function writeSet(env, path, fieldsObj) {
  return { update: { name: docName(env, path), fields: toFsFields(fieldsObj) } };
}

function fsError(op, path, status, data) {
  const msg = data?.error?.message || data?.error?.status || JSON.stringify(data).slice(0, 300);
  const err = new Error(`Firestore ${op} failed (${status}) ${path}: ${msg}`);
  err.status = status;
  err.details = data;
  return err;
}

// Identity Toolkit (Auth Admin REST) helpers
export async function lookupAuthUser(env, uid) {
  const url = `${idApiBase(env)}/accounts:lookup`;
  const res = await authedFetch(env, url, { method: 'POST', body: JSON.stringify({ localId: [uid] }) });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw authError('accounts.lookup', res.status, data);
  const user = (data.users || [])[0] || null;
  if (!user) return null;
  let customClaims = {};
  if (user.customAttributes) {
    try { customClaims = JSON.parse(user.customAttributes); } catch (_) { customClaims = {}; }
  }
  return { ...user, customClaims };
}

export async function setAuthCustomClaims(env, uid, claims) {
  const url = `${idApiBase(env)}/accounts:update`;
  const res = await authedFetch(env, url, {
    method: 'POST',
    body: JSON.stringify({ localId: uid, customAttributes: JSON.stringify(claims || {}) }),
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw authError('accounts.update', res.status, data);
  return data;
}

function authError(op, status, data) {
  const msg = data?.error?.message || JSON.stringify(data).slice(0, 300);
  const err = new Error(`IdentityToolkit ${op} failed (${status}): ${msg}`);
  err.status = status;
  err.details = data;
  err.code = data?.error?.message || '';
  return err;
}
