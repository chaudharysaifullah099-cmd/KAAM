import { verifyFirebaseIdToken, requiredEnv } from './firebase_auth.js';
import { errResponse, json, HttpError, handleRequestWorkerVerification, handleSetWorkerApproval, handleReconcileWorkerApproval, handleSubmitOffer } from './handlers.js';

function getAllowedOrigins(env) {
  const raw = String(env.ALLOWED_ORIGINS || '').trim();
  const list = raw ? raw.split(',').map((s) => s.trim()).filter(Boolean) : [];
  // Sensible defaults for local dev; production should set ALLOWED_ORIGINS explicitly.
  const defaults = ['http://localhost:5000', 'http://localhost:3000', 'http://127.0.0.1:5000', 'http://127.0.0.1:3000'];
  return new Set([...defaults, ...list]);
}

function corsHeaders(request, env) {
  const origin = request.headers.get('Origin') || '';
  const allowed = getAllowedOrigins(env);
  const headers = {
    'Access-Control-Allow-Methods': 'GET,POST,OPTIONS',
    'Access-Control-Allow-Headers': 'Authorization,Content-Type',
    'Access-Control-Max-Age': '86400',
    'Vary': 'Origin',
  };
  if (origin && allowed.has(origin)) {
    headers['Access-Control-Allow-Origin'] = origin;
  }
  return { origin, headers, allowed };
}

function withCors(response, cors) {
  const h = new Headers(response.headers);
  for (const [k, v] of Object.entries(cors.headers)) h.set(k, v);
  return new Response(response.body, { status: response.status, headers: h });
}

async function parseJsonBody(request) {
  const ct = (request.headers.get('content-type') || '').toLowerCase();
  if (!ct.includes('application/json')) {
    // allow empty body for endpoints that don't need it
    const text = await request.text();
    if (!text) return {};
    try { return JSON.parse(text); } catch (_) { throw new HttpError(400, 'invalid-argument', 'Request body must be JSON.'); }
  }
  try { return await request.json(); } catch (_) { throw new HttpError(400, 'invalid-argument', 'Invalid JSON body.'); }
}

async function requireFirebaseAuth(request, env) {
  const authz = request.headers.get('Authorization') || '';
  const m = authz.match(/^Bearer\s+(.+)$/i);
  if (!m) throw new HttpError(401, 'unauthenticated', 'Missing Bearer token.');
  try {
    return await verifyFirebaseIdToken(m[1], env);
  } catch (e) {
    const msg = String(e && e.message || e);
    if (msg.includes('expired')) throw new HttpError(401, 'unauthenticated', 'Authentication token expired.');
    throw new HttpError(401, 'unauthenticated', 'Invalid authentication token.');
  }
}

function enforceOriginForBrowser(request, cors) {
  const origin = cors.origin;
  if (!origin) return; // native/mobile or server-to-server
  if (!cors.allowed.has(origin)) {
    throw new HttpError(403, 'cors', 'Origin not allowed.');
  }
}

export default {
  async fetch(request, env) {
    const cors = corsHeaders(request, env);
    if (request.method === 'OPTIONS') {
      // Preflight: only allow known origins; deny others.
      if (cors.origin && !cors.allowed.has(cors.origin)) return new Response('Forbidden', { status: 403 });
      return withCors(new Response(null, { status: 204 }), cors);
    }

    try {
      enforceOriginForBrowser(request, cors);
      const url = new URL(request.url);
      const path = url.pathname.replace(/\/+$/, '') || '/';

      if (request.method === 'GET' && path === '/health') {
        return withCors(json({ ok: true, service: 'kaam-worker-approval', projectId: String(env.FIREBASE_PROJECT_ID || ''), ts: Date.now() }), cors);
      }

      if (request.method !== 'POST') {
        throw new HttpError(405, 'method-not-allowed', 'Method not allowed.');
      }

      const body = await parseJsonBody(request);
      const authPayload = await requireFirebaseAuth(request, env);

      let result;
      switch (path) {
        case '/v1/worker/request-verification':
          result = await handleRequestWorkerVerification(env, authPayload);
          break;
        case '/v1/admin/worker-approval':
          result = await handleSetWorkerApproval(env, authPayload, body);
          break;
        case '/v1/admin/reconcile-worker-approval':
          result = await handleReconcileWorkerApproval(env, authPayload, body);
          break;
        case '/v1/worker/submit-offer':
          result = await handleSubmitOffer(env, authPayload, body);
          break;
        default:
          throw new HttpError(404, 'not-found', 'Not found.');
      }

      return withCors(json(result, 200), cors);
    } catch (e) {
      // Never leak secrets/internal stack traces.
      if (!(e instanceof HttpError)) console.error('Unhandled worker error', String(e && e.message ? e.message : e));
      return withCors(errResponse(e), cors);
    }
  },
};
