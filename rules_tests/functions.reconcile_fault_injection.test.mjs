
import { readFileSync } from 'node:fs';
import { before, after, beforeEach, test } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc } from 'firebase/firestore';

const require = createRequire(import.meta.url);
const admin = require('../functions/node_modules/firebase-admin');

const PROJECT = 'kaam-efa04-rules-test';
const FS_HOST = '127.0.0.1';
const FS_PORT = 8080;
const AUTH_HOST = 'http://127.0.0.1:9099';
const FUNC_HOST = 'http://127.0.0.1:5001';
const REGION = 'us-central1';

process.env.FIREBASE_AUTH_EMULATOR_HOST = process.env.FIREBASE_AUTH_EMULATOR_HOST || '127.0.0.1:9099';
process.env.FIRESTORE_EMULATOR_HOST = process.env.FIRESTORE_EMULATOR_HOST || '127.0.0.1:8080';
process.env.GCLOUD_PROJECT = PROJECT;
if (admin.apps.length === 0) admin.initializeApp({ projectId: PROJECT });

let testEnv;
async function signup(email, password) {
  const res = await fetch(`${AUTH_HOST}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key`, { method:'POST', headers:{'content-type':'application/json'}, body: JSON.stringify({email,password,returnSecureToken:true}) });
  const data = await res.json(); if (!res.ok) throw new Error(JSON.stringify(data));
  return { uid: data.localId, idToken: data.idToken, refreshToken: data.refreshToken, email, password };
}
async function signInWithPassword(email, password) {
  const res = await fetch(`${AUTH_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`, { method:'POST', headers:{'content-type':'application/json'}, body: JSON.stringify({email,password,returnSecureToken:true}) });
  const data = await res.json(); if (!res.ok) throw new Error(JSON.stringify(data));
  return { uid: data.localId, idToken: data.idToken, refreshToken: data.refreshToken, email, password };
}
async function refreshIdToken(user){ const fresh = await signInWithPassword(user.email, user.password); Object.assign(user, fresh); return user; }
async function setClaims(uid, claims){ await admin.auth().setCustomUserClaims(uid, claims); }
async function setClaimsAndRefresh(user, claims){ await setClaims(user.uid, claims); await refreshIdToken(user); return user; }
async function callFn(name, data, idToken) {
  const res = await fetch(`${FUNC_HOST}/${PROJECT}/${REGION}/${name}`, { method:'POST', headers:{'content-type':'application/json', ...(idToken?{Authorization:`Bearer ${idToken}`}:{})}, body: JSON.stringify({data}) });
  const body = await res.json().catch(()=>null); return { status: res.status, body };
}
function fnOk(r){ return r.status===200 && r.body?.result?.ok===true; }
function fnErr(r){ return !fnOk(r); }
async function seed(fn){ await testEnv.withSecurityRulesDisabled(async (context)=>{ await fn(context.firestore()); }); }
async function readDoc(path){ let value; await testEnv.withSecurityRulesDisabled(async (context)=>{ const snap = await getDoc(doc(context.firestore(), path)); value = snap.exists ? {id:snap.id, ...snap.data()} : null; }); return value; }

let client; let worker;
before(async () => {
  testEnv = await initializeTestEnvironment({ projectId: PROJECT, firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8'), host: FS_HOST, port: FS_PORT } });
  client = await signup('client.fi@test.com', 'password123');
  worker = await signup('worker.fi@test.com', 'password123');
});
beforeEach(async () => { await testEnv.clearFirestore(); await Promise.all([client, worker].map(async (u)=>{ await setClaims(u.uid, {}); await refreshIdToken(u); })); });
after(async () => { await testEnv.cleanup(); });

const FAIL_POINT = process.env.KAAM_TEST_FAIL_POINT || '';

test('2.11.2-G/H fault-injection: barrier remains true and worker denied (requires KAAM_TEST_FAIL_POINT)', async () => {
  assert.ok(['before_claim_update','after_claim_before_clear'].includes(FAIL_POINT), 'Set KAAM_TEST_FAIL_POINT=before_claim_update or after_claim_before_clear');
  await seed(async (db) => {
    await setDoc(doc(db, `users/${worker.uid}`), { role: 'worker', name: 'Worker One', workerApprovalStatus: 'pending' });
    await setDoc(doc(db, 'tasks/taskFI'), { taskId: 'taskFI', ownerId: client.uid, kind: 'client', title: 'Fix sink', status: 'Open', data: { status: 'Open', title: 'Fix sink' } });
  });
  await setClaimsAndRefresh(client, { admin: true });
  const res = await callFn('setWorkerApproval', { targetUserId: worker.uid, action: 'approve' }, client.idToken);
  assert.equal(fnErr(res), true);
  const user = await readDoc(`users/${worker.uid}`);
  assert.equal(user.workerApprovalReconcileRequired, true);
  // Even if claim somehow existed, barrier must deny; ensure worker is denied.
  await setClaimsAndRefresh(worker, { workerApproved: true });
  const offer = await callFn('submitOffer', { taskId: 'taskFI', price: '500', message: 'I can fix this quickly' }, worker.idToken);
  assert.equal(fnErr(offer), true);
});
