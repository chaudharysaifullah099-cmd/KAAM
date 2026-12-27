import { readFileSync } from 'node:fs';
import { before, after, beforeEach, test } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, getDocs, collection } from 'firebase/firestore';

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
async function callFn(name, data, idToken) {
  const res = await fetch(`${FUNC_HOST}/${PROJECT}/${REGION}/${name}`, { method:'POST', headers:{'content-type':'application/json', ...(idToken?{Authorization:`Bearer ${idToken}`}:{})}, body: JSON.stringify({data}) });
  const body = await res.json().catch(()=>null); return { status: res.status, body };
}
function fnOk(r){ return r.status===200 && r.body?.result?.ok===true; }
function fnErr(r){ return !fnOk(r); }
async function seed(fn){ await testEnv.withSecurityRulesDisabled(async (context)=>{ await fn(context.firestore()); }); }
async function readDoc(path){ let value; await testEnv.withSecurityRulesDisabled(async (context)=>{ const snap = await getDoc(doc(context.firestore(), path)); value = snap.exists ? {id:snap.id, ...snap.data()} : null; }); return value; }
async function readCollection(path){ let items=[]; await testEnv.withSecurityRulesDisabled(async (context)=>{ const snap = await getDocs(collection(context.firestore(), path)); items = snap.docs.map((d)=>({id:d.id,...d.data()})); }); return items; }

let client; let worker;
before(async () => {
  testEnv = await initializeTestEnvironment({ projectId: PROJECT, firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8'), host: FS_HOST, port: FS_PORT } });
  client = await signup('client.p42fi@test.com', 'password123');
  worker = await signup('worker.p42fi@test.com', 'password123');
});
beforeEach(async () => { await testEnv.clearFirestore(); await Promise.all([client, worker].map(async (u)=>{ await setClaims(u.uid, {}); await refreshIdToken(u); })); });
after(async () => { await testEnv.cleanup(); });

const FAIL_POINT = process.env.KAAM_TEST_FAIL_POINT || '';

test('Phase4.2 acceptOffer fault-injection: transaction failure leaves no partial state (requires KAAM_TEST_FAIL_POINT=after_accept_offer_reads_before_writes)', async () => {
  assert.equal(FAIL_POINT, 'after_accept_offer_reads_before_writes', 'Set KAAM_TEST_FAIL_POINT=after_accept_offer_reads_before_writes');
  await seed(async (db) => {
    await setDoc(doc(db, `users/${worker.uid}`), { role: 'worker', name: 'Worker One', accountStatus: 'active', workerApprovalStatus: 'approved', verificationStatus: 'verified', canAcceptTasks: true, workerApproved: true });
    await setDoc(doc(db, 'tasks/p42fi'), { kind:'client', taskId: 'p42fi', ownerId: client.uid, title: 'Fix sink', status: 'Open', data: { status: 'Open', title: 'Fix sink' }, createdAt: Date.now(), updatedAt: Date.now() });
    await setDoc(doc(db, 'tasks/p42fi_open'), { kind:'open', taskId: 'p42fi', ownerId: client.uid, title: 'Fix sink', status: 'Open', data: { status: 'Open', title: 'Fix sink' }, createdAt: Date.now(), updatedAt: Date.now() });
    await setDoc(doc(db, 'offers/p42fi_offer'), { offerId: 'p42fi_offer', taskId: 'p42fi', taskTitle: 'Fix sink', taskOwnerId: client.uid, workerId: worker.uid, workerName: 'Worker One', price: '500', status: 'Pending', createdAt: Date.now() });
  });
  const res = await callFn('acceptOffer', { offerId: 'p42fi_offer' }, client.idToken);
  assert.equal(fnErr(res), true, JSON.stringify(res.body));
  const offer = await readDoc('offers/p42fi_offer');
  const task = await readDoc('tasks/p42fi');
  const mirror = await readDoc('tasks/p42fi_open');
  const jobs = (await readCollection('jobs')).filter((j) => j.taskId === 'p42fi');
  const notifs = (await readCollection(`notifications/${worker.uid}/items`)).filter((n) => n.eventType === 'offer.accepted');
  assert.equal(offer.status, 'Pending');
  assert.equal(task.status, 'Open');
  assert.equal(mirror.status, 'Open');
  assert.equal(jobs.length, 0);
  assert.equal(notifs.length, 0);
});
