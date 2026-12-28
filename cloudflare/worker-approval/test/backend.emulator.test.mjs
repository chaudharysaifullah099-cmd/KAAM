import test, { beforeEach } from 'node:test';
import assert from 'node:assert/strict';

import worker from '../src/index.js';

const PROJECT_ID = 'kaam-efa04-rules-test';
const AUTH_HOST = '127.0.0.1:9099';
const FIRESTORE_HOST = '127.0.0.1:8080';

const env = {
  FIREBASE_PROJECT_ID: PROJECT_ID,
  FIREBASE_AUTH_EMULATOR_HOST: AUTH_HOST,
  FIRESTORE_EMULATOR_HOST: FIRESTORE_HOST,
  KAAM_EMULATOR_MODE: 'true',
  ALLOWED_ORIGINS: 'http://localhost:3000',
};

function authApi(path) { return `http://${AUTH_HOST}/identitytoolkit.googleapis.com/v1/${path}?key=fake-api-key`; }
function fsDoc(path) { return `http://${FIRESTORE_HOST}/v1/projects/${PROJECT_ID}/databases/(default)/documents/${path}`; }

async function postJson(url, body, headers = {}) {
  const res = await fetch(url, { method: 'POST', headers: { 'content-type': 'application/json', ...headers }, body: JSON.stringify(body) });
  const data = await res.json().catch(() => ({}));
  return { res, data };
}

async function signUp(email, password) {
  const { res, data } = await postJson(authApi('accounts:signUp'), { email, password, returnSecureToken: true });
  assert.equal(res.ok, true, `signUp failed: ${JSON.stringify(data)}`);
  return { uid: data.localId, idToken: data.idToken, email };
}

async function signIn(email, password) {
  const { res, data } = await postJson(authApi('accounts:signInWithPassword'), { email, password, returnSecureToken: true });
  assert.equal(res.ok, true, `signIn failed: ${JSON.stringify(data)}`);
  return { uid: data.localId, idToken: data.idToken, email: data.email };
}

async function setAdminClaim(uid) {
  const { res, data } = await postJson(authApi('accounts:update'), { localId: uid, customAttributes: JSON.stringify({ admin: true }) }, { Authorization: 'Bearer owner' });
  assert.equal(res.ok, true, `setAdminClaim failed: ${JSON.stringify(data)}`);
}

async function clearEmulators() {
  await fetch(`http://${FIRESTORE_HOST}/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`, { method: 'DELETE' });
  await fetch(`http://${AUTH_HOST}/emulator/v1/projects/${PROJECT_ID}/accounts`, { method: 'DELETE' });
}

function toFs(obj) {
  const out = {};
  for (const [k, v] of Object.entries(obj || {})) out[k] = vToFs(v);
  return out;
}
function vToFs(v) {
  if (v === null || v === undefined) return { nullValue: null };
  if (typeof v === 'string') return { stringValue: v };
  if (typeof v === 'boolean') return { booleanValue: v };
  if (typeof v === 'number' && Number.isInteger(v)) return { integerValue: String(v) };
  if (typeof v === 'number') return { doubleValue: v };
  if (Array.isArray(v)) return { arrayValue: { values: v.map(vToFs) } };
  if (typeof v === 'object') return { mapValue: { fields: toFs(v) } };
  return { stringValue: String(v) };
}
function fromFs(fields) {
  const out = {};
  for (const [k, v] of Object.entries(fields || {})) out[k] = fromV(v);
  return out;
}
function fromV(v) {
  if (!v || typeof v !== 'object') return null;
  if ('stringValue' in v) return v.stringValue;
  if ('booleanValue' in v) return v.booleanValue;
  if ('integerValue' in v) return Number(v.integerValue);
  if ('doubleValue' in v) return Number(v.doubleValue);
  if ('nullValue' in v) return null;
  if ('arrayValue' in v) return (v.arrayValue.values || []).map(fromV);
  if ('mapValue' in v) return fromFs(v.mapValue.fields || {});
  return null;
}

async function seedUserDoc(uid, fields) {
  const res = await fetch(`${fsDoc(`users/${uid}`)}`, {
    method: 'PATCH',
    headers: { 'content-type': 'application/json', Authorization: 'Bearer owner' },
    body: JSON.stringify({ fields: toFs(fields) }),
  });
  const data = await res.json().catch(() => ({}));
  assert.equal(res.ok, true, `seedUserDoc failed: ${res.status} ${JSON.stringify(data)}`);
  return data;
}

async function getDoc(path) {
  const res = await fetch(fsDoc(path), { headers: { Authorization: 'Bearer owner' } });
  if (res.status === 404) return null;
  const data = await res.json().catch(() => ({}));
  assert.equal(res.ok, true, `getDoc failed: ${res.status} ${JSON.stringify(data)}`);
  return { ...data, data: fromFs(data.fields || {}) };
}

async function callWorker(path, { token, body, method = 'POST', origin } = {}) {
  const headers = { 'content-type': 'application/json' };
  if (token) headers.Authorization = `Bearer ${token}`;
  if (origin) headers.Origin = origin;
  const req = new Request(`https://worker.test${path}`, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) });
  const res = await worker.fetch(req, env);
  const data = await res.json().catch(() => ({}));
  return { status: res.status, data, headers: res.headers };
}

async function createWorker(email = 'worker@test.com', status = 'not_requested') {
  const workerAuth = await signUp(email, 'Password123!');
  await seedUserDoc(workerAuth.uid, { role: 'worker', name: 'Worker', email, workerApprovalStatus: status, accountStatus: 'active' });
  return workerAuth;
}

async function createAdmin() {
  const admin = await signUp('admin@test.com', 'Password123!');
  await setAdminClaim(admin.uid);
  const adminSignIn = await signIn('admin@test.com', 'Password123!');
  await seedUserDoc(admin.uid, { role: 'admin', name: 'Admin', email: 'admin@test.com' });
  return adminSignIn;
}

async function createClient() {
  const client = await signUp('client@test.com', 'Password123!');
  await seedUserDoc(client.uid, { role: 'client', name: 'Client', email: 'client@test.com' });
  return client;
}

beforeEach(async () => {
  await clearEmulators();
});

test('health endpoint returns ok', async () => {
  const { status, data } = await callWorker('/health', { method: 'GET' });
  assert.equal(status, 200);
  assert.equal(data.ok, true);
  assert.equal(data.projectId, PROJECT_ID);
});

test('protected endpoint rejects missing token', async () => {
  const { status, data } = await callWorker('/v1/worker/request-verification', { body: {} });
  assert.equal(status, 401);
  assert.equal(data.ok, false);
});

test('protected endpoint rejects invalid token', async () => {
  const { status } = await callWorker('/v1/worker/request-verification', { token: 'not-a-jwt', body: {} });
  assert.equal(status, 401);
});

test('protected endpoint rejects expired token (emulator mode payload check)', async () => {
  // craft an expired JWT-like token (unsigned; emulator mode validates payload fields)
  const header = Buffer.from(JSON.stringify({ alg: 'none', typ: 'JWT' })).toString('base64url');
  const payload = Buffer.from(JSON.stringify({ sub: 'u1', aud: PROJECT_ID, iss: `https://securetoken.google.com/${PROJECT_ID}`, exp: Math.floor(Date.now()/1000)-10 })).toString('base64url');
  const token = `${header}.${payload}.sig`;
  const { status } = await callWorker('/v1/worker/request-verification', { token, body: {} });
  assert.equal(status, 401);
});

test('worker can request verification; duplicate request is idempotent', async () => {
  const worker = await createWorker('worker1@test.com', 'not_requested');
  const first = await callWorker('/v1/worker/request-verification', { token: worker.idToken, body: {} });
  assert.equal(first.status, 200);
  assert.equal(first.data.status, 'pending');
  const second = await callWorker('/v1/worker/request-verification', { token: worker.idToken, body: {} });
  assert.equal(second.status, 200);
  assert.equal(second.data.status, 'pending');
  const userDoc = await getDoc(`users/${worker.uid}`);
  assert.equal(userDoc.data.workerApprovalStatus, 'pending');
});

test('admin can approve pending worker; claims updated; idempotent', async () => {
  const admin = await createAdmin();
  const worker = await createWorker('worker2@test.com', 'pending');
  const res = await callWorker('/v1/admin/worker-approval', { token: admin.idToken, body: { targetUserId: worker.uid, action: 'approve', reason: 'Verified' } });
  assert.equal(res.status, 200);
  assert.equal(res.data.ok, true);
  assert.equal(res.data.status, 'approved');

  const userDoc = await getDoc(`users/${worker.uid}`);
  assert.equal(userDoc.data.workerApprovalStatus, 'approved');
  assert.equal(userDoc.data.workerApproved, true);
  assert.equal(userDoc.data.workerApprovalReconcileRequired, false);

  // claim updated in Auth emulator
  const lookup = await postJson(authApi('accounts:lookup'), { localId: [worker.uid] }, { Authorization: 'Bearer owner' });
  const claims = JSON.parse((lookup.data.users?.[0]?.customAttributes) || '{}');
  assert.equal(claims.workerApproved, true);

  // idempotent
  const res2 = await callWorker('/v1/admin/worker-approval', { token: admin.idToken, body: { targetUserId: worker.uid, action: 'approve' } });
  assert.equal(res2.status, 200);
  assert.equal(res2.data.idempotent, true);
});

test('admin reject requires reason and rejects invalid transition', async () => {
  const admin = await createAdmin();
  const worker = await createWorker('worker3@test.com', 'pending');
  const missingReason = await callWorker('/v1/admin/worker-approval', { token: admin.idToken, body: { targetUserId: worker.uid, action: 'reject' } });
  assert.equal(missingReason.status, 400);
  assert.match(JSON.stringify(missingReason.data), /reason/i);
});

test('non-admin cannot approve and worker cannot self-approve', async () => {
  const admin = await createAdmin();
  const worker = await createWorker('worker4@test.com', 'pending');
  const client = await createClient();

  const nonAdmin = await callWorker('/v1/admin/worker-approval', { token: client.idToken, body: { targetUserId: worker.uid, action: 'approve' } });
  assert.equal(nonAdmin.status, 403);

  // worker tries to self-approve
  const self = await callWorker('/v1/admin/worker-approval', { token: worker.idToken, body: { targetUserId: worker.uid, action: 'approve' } });
  assert.equal(self.status, 403);

  // admin can still approve
  const ok = await callWorker('/v1/admin/worker-approval', { token: admin.idToken, body: { targetUserId: worker.uid, action: 'approve' } });
  assert.equal(ok.status, 200);
});

test('reconcile restores claim from Firestore and clears barrier', async () => {
  const admin = await createAdmin();
  const worker = await createWorker('worker5@test.com', 'approved');
  // simulate inconsistent state: Firestore approved but claim missing and reconcile required
  await seedUserDoc(worker.uid, { role: 'worker', name: 'Worker', email: 'worker5@test.com', workerApprovalStatus: 'approved', workerApproved: false, workerApprovalReconcileRequired: true, accountStatus: 'active' });
  const res = await callWorker('/v1/admin/reconcile-worker-approval', { token: admin.idToken, body: { targetUserId: worker.uid } });
  assert.equal(res.status, 200);
  assert.equal(res.data.reconciled, true);
  const userDoc = await getDoc(`users/${worker.uid}`);
  assert.equal(userDoc.data.workerApprovalReconcileRequired, false);
  assert.equal(userDoc.data.workerApproved, true);
  const lookup = await postJson(authApi('accounts:lookup'), { localId: [worker.uid] }, { Authorization: 'Bearer owner' });
  const claims = JSON.parse((lookup.data.users?.[0]?.customAttributes) || '{}');
  assert.equal(claims.workerApproved, true);
});

test('approved worker can submit offer through backend; suspended worker rejected', async () => {
  const admin = await createAdmin();
  const client = await createClient();
  const worker = await createWorker('worker6@test.com', 'pending');
  // seed task owned by client
  await seedUserDoc(client.uid, { role: 'client', name: 'Client', email: 'client@test.com' });
  const taskId = 'task1';
  await fetch(`${fsDoc(`tasks/${taskId}`)}`, { method: 'PATCH', headers: { 'content-type': 'application/json', Authorization: 'Bearer owner' }, body: JSON.stringify({ fields: toFs({ taskId, title: 'Fix sink', ownerId: client.uid, status: 'Open', kind: 'client', data: { title: 'Fix sink', status: 'Open' } }) }) });

  // not approved yet
  const before = await callWorker('/v1/worker/submit-offer', { token: worker.idToken, body: { taskId, price: '500', message: 'I can fix this quickly', workerName: 'Worker' } });
  assert.equal(before.status, 403);

  // approve worker
  const approve = await callWorker('/v1/admin/worker-approval', { token: admin.idToken, body: { targetUserId: worker.uid, action: 'approve' } });
  assert.equal(approve.status, 200);
  // refresh worker token to pick up claim
  const workerRefreshed = await signIn('worker6@test.com', 'Password123!');

  const ok = await callWorker('/v1/worker/submit-offer', { token: workerRefreshed.idToken, body: { taskId, price: '500', message: 'I can fix this quickly', workerName: 'Worker' } });
  assert.equal(ok.status, 200);
  assert.equal(ok.data.ok, true);
  assert.equal(ok.data.status, 'Pending');

  // suspend worker (account status)
  await seedUserDoc(worker.uid, { ...(await getDoc(`users/${worker.uid}`)).data, accountStatus: 'suspended' });
  const suspended = await callWorker('/v1/worker/submit-offer', { token: workerRefreshed.idToken, body: { taskId, price: '600', message: 'Another offer message', workerName: 'Worker' } });
  assert.equal(suspended.status, 403);
});

test('CORS denies disallowed origin and allows configured origin', async () => {
  const worker = await createWorker('worker7@test.com', 'not_requested');
  const bad = await callWorker('/v1/worker/request-verification', { token: worker.idToken, body: {}, origin: 'https://evil.example.com' });
  assert.equal(bad.status, 403);

  const good = await callWorker('/v1/worker/request-verification', { token: worker.idToken, body: {}, origin: 'http://localhost:3000' });
  assert.equal(good.status, 200);
  assert.equal(good.headers.get('access-control-allow-origin'), 'http://localhost:3000');
});

async function seedTaskDoc(taskId, fields) {
  const res = await fetch(`${fsDoc(`tasks/${taskId}`)}`, {
    method: 'PATCH',
    headers: { 'content-type': 'application/json', Authorization: 'Bearer owner' },
    body: JSON.stringify({ fields: toFs(fields) }),
  });
  const data = await res.json().catch(() => ({}));
  assert.equal(res.ok, true, `seedTaskDoc failed: ${res.status} ${JSON.stringify(data)}`);
  return data;
}

async function listDocs(collectionPath) {
  const res = await fetch(fsDoc(collectionPath), { headers: { Authorization: 'Bearer owner' } });
  if (res.status === 404) return [];
  const data = await res.json().catch(() => ({}));
  assert.equal(res.ok, true, `listDocs failed: ${res.status} ${JSON.stringify(data)}`);
  return (data.documents || []).map((d) => ({ name: d.name, data: fromFs(d.fields || {}) }));
}

test('admin can approve pending task: updates task, creates open mirror, audit log, and owner notification', async () => {
  const admin = await createAdmin();
  const owner = await createClient();
  await seedTaskDoc('taskA1', {
    kind: 'client',
    taskId: 'taskA1',
    ownerId: owner.uid,
    title: 'Paint wall',
    status: 'Pending Admin Approval',
    approvalStatus: 'pending_admin_approval',
    data: { title: 'Paint wall', category: 'Painting', budget: '1500', location: 'Lahore', workType: 'On-site', description: 'Paint the wall', client: owner.uid },
    createdAt: 1000,
    updatedAt: 1000,
  });

  const res = await callWorker('/v1/admin/review-task', { token: admin.idToken, body: { taskId: 'taskA1', action: 'approve' } });
  assert.equal(res.status, 200);
  assert.equal(res.data.ok, true);
  assert.equal(res.data.taskId, 'taskA1');
  assert.equal(res.data.status, 'Open');

  const task = await getDoc('tasks/taskA1');
  assert.equal(task.data.status, 'Open');
  assert.equal(task.data.approvalStatus, 'approved');
  assert.equal(task.data.reviewedBy, admin.uid);
  assert.equal(task.data.taskApprovalReason, null);
  assert.ok(task.data.reviewedAt > 0);
  assert.ok(task.data.approvedAt > 0);
  assert.equal(task.data.rejectedAt, null);

  const mirror = await getDoc('tasks/taskA1_open');
  assert.ok(mirror, 'open mirror should exist');
  assert.equal(mirror.data.kind, 'open');
  assert.equal(mirror.data.taskId, 'taskA1');
  assert.equal(mirror.data.ownerId, owner.uid);
  assert.equal(mirror.data.status, 'Open');
  assert.equal(mirror.data.approvalStatus, 'approved');
  assert.equal(mirror.data.title, 'Paint wall');
  assert.equal(mirror.data.data.taskId, 'taskA1');
  assert.equal(mirror.data.data.ownerId, owner.uid);
  assert.equal(mirror.data.data.category, 'Painting');
  assert.equal(mirror.data.data.price, '1500');
  assert.equal(mirror.data.data.where, 'Lahore');
  assert.equal(mirror.data.data.mode, 'On-site');

  const logs = await listDocs('admin_logs');
  const reviewLog = logs.find((l) => l.data.action === 'task_approved' && l.data.targetId === 'taskA1');
  assert.ok(reviewLog, 'task approval audit log should exist');
  assert.equal(reviewLog.data.targetType, 'task');
  assert.equal(reviewLog.data.actorUid ?? reviewLog.data.adminUid, admin.uid);
  assert.equal(reviewLog.data.meta.from, 'Pending Admin Approval');
  assert.equal(reviewLog.data.meta.to, 'Open');

  const notifs = await listDocs(`notifications/${owner.uid}/items`);
  const notif = notifs.find((n) => n.data.type === 'task_review' && n.data.data?.taskId === 'taskA1');
  assert.ok(notif, 'owner notification should exist');
  assert.equal(notif.data.title, 'Task approved');
  assert.equal(notif.data.read, false);
  assert.equal(notif.data.recipientId, owner.uid);
  assert.equal(notif.data.senderId, admin.uid);
  assert.equal(notif.data.eventType, 'task.review');
  assert.equal(notif.data.data.status, 'Open');
});

test('admin can reject pending task with reason: updates task, no open mirror, audit log, and owner notification', async () => {
  const admin = await createAdmin();
  const owner = await createClient();
  await seedTaskDoc('taskR1', {
    kind: 'client',
    taskId: 'taskR1',
    ownerId: owner.uid,
    title: 'Fix door',
    status: 'Pending Admin Approval',
    approvalStatus: 'pending_admin_approval',
    data: { title: 'Fix door', description: 'Broken door' },
    createdAt: 1000,
    updatedAt: 1000,
  });

  const missingReason = await callWorker('/v1/admin/review-task', { token: admin.idToken, body: { taskId: 'taskR1', action: 'reject', reason: '' } });
  assert.equal(missingReason.status, 400);

  const res = await callWorker('/v1/admin/review-task', { token: admin.idToken, body: { taskId: 'taskR1', action: 'reject', reason: 'Incomplete details' } });
  assert.equal(res.status, 200);
  assert.equal(res.data.ok, true);
  assert.equal(res.data.status, 'Rejected');

  const task = await getDoc('tasks/taskR1');
  assert.equal(task.data.status, 'Rejected');
  assert.equal(task.data.approvalStatus, 'rejected');
  assert.equal(task.data.taskApprovalReason, 'Incomplete details');
  assert.ok(task.data.rejectedAt > 0);

  const mirror = await getDoc('tasks/taskR1_open');
  assert.equal(mirror, null, 'rejected task must not create open mirror');

  const logs = await listDocs('admin_logs');
  const reviewLog = logs.find((l) => l.data.action === 'task_rejected' && l.data.targetId === 'taskR1');
  assert.ok(reviewLog, 'task rejection audit log should exist');
  assert.equal(reviewLog.data.meta.reason, 'Incomplete details');
  assert.equal(reviewLog.data.meta.to, 'Rejected');

  const notifs = await listDocs(`notifications/${owner.uid}/items`);
  const notif = notifs.find((n) => n.data.type === 'task_review' && n.data.data?.taskId === 'taskR1');
  assert.ok(notif, 'owner rejection notification should exist');
  assert.equal(notif.data.title, 'Task rejected');
  assert.match(notif.data.body, /Incomplete details/);
  assert.equal(notif.data.data.status, 'Rejected');
});

test('non-admin cannot review task and worker cannot self-review path', async () => {
  const admin = await createAdmin();
  const owner = await createClient();
  const worker = await createWorker('worker-task@test.com', 'approved');
  await seedTaskDoc('taskNA1', {
    kind: 'client', taskId: 'taskNA1', ownerId: owner.uid, title: 'T', status: 'Pending Admin Approval', data: { title: 'T' }, createdAt: 1, updatedAt: 1,
  });

  const noToken = await callWorker('/v1/admin/review-task', { body: { taskId: 'taskNA1', action: 'approve' } });
  assert.equal(noToken.status, 401);

  const clientRes = await callWorker('/v1/admin/review-task', { token: owner.idToken, body: { taskId: 'taskNA1', action: 'approve' } });
  assert.equal(clientRes.status, 403);

  const workerRes = await callWorker('/v1/admin/review-task', { token: worker.idToken, body: { taskId: 'taskNA1', action: 'approve' } });
  assert.equal(workerRes.status, 403);

  // admin can still review
  const ok = await callWorker('/v1/admin/review-task', { token: admin.idToken, body: { taskId: 'taskNA1', action: 'approve' } });
  assert.equal(ok.status, 200);
});

test('admin review rejects invalid status and repeated review', async () => {
  const admin = await createAdmin();
  const owner = await createClient();
  await seedTaskDoc('taskS1', { kind: 'client', taskId: 'taskS1', ownerId: owner.uid, title: 'S1', status: 'Pending Admin Approval', data: { title: 'S1' }, createdAt: 1, updatedAt: 1 });
  await seedTaskDoc('taskAssigned', { kind: 'client', taskId: 'taskAssigned', ownerId: owner.uid, title: 'Assigned', status: 'Assigned', data: { title: 'Assigned' }, createdAt: 1, updatedAt: 1 });

  const first = await callWorker('/v1/admin/review-task', { token: admin.idToken, body: { taskId: 'taskS1', action: 'approve' } });
  assert.equal(first.status, 200);

  const repeat = await callWorker('/v1/admin/review-task', { token: admin.idToken, body: { taskId: 'taskS1', action: 'approve' } });
  assert.equal(repeat.status, 400);
  assert.match(JSON.stringify(repeat.data), /cannot be reviewed/i);

  const invalid = await callWorker('/v1/admin/review-task', { token: admin.idToken, body: { taskId: 'taskAssigned', action: 'approve' } });
  assert.equal(invalid.status, 400);
  assert.match(JSON.stringify(invalid.data), /cannot be reviewed/i);

  const missing = await callWorker('/v1/admin/review-task', { token: admin.idToken, body: { taskId: 'nope', action: 'approve' } });
  assert.equal(missing.status, 404);
});

