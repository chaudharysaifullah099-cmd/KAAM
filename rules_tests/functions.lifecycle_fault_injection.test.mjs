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
  client = await signup('client.p43fi@test.com', 'password123');
  worker = await signup('worker.p43fi@test.com', 'password123');
});
beforeEach(async () => { await testEnv.clearFirestore(); await Promise.all([client, worker].map(async (u)=>{ await setClaims(u.uid, {}); await refreshIdToken(u); })); });
after(async () => { await testEnv.cleanup(); });

const FAIL_POINT = process.env.KAAM_TEST_FAIL_POINT || '';

test('Phase4.3 lifecycle fault-injection: failure leaves no partial state', async () => {
  if (FAIL_POINT === 'after_start_job_reads_before_writes') {
    await seed(async (db) => {
      await setDoc(doc(db, `users/${client.uid}`), { role: 'client', name: 'Owner' });
      await setDoc(doc(db, `users/${worker.uid}`), { role: 'worker', name: 'Worker' });
      await setDoc(doc(db, 'tasks/p43fi'), { kind: 'client', taskId: 'p43fi', ownerId: client.uid, clientId: client.uid, title: 'FI', status: 'Assigned', workerId: worker.uid, acceptedWorkerId: worker.uid, data: { status: 'Assigned' } });
      await setDoc(doc(db, 'tasks/p43fi_open'), { kind: 'open', taskId: 'p43fi', ownerId: client.uid, title: 'FI', status: 'Assigned', data: { status: 'Assigned' } });
      await setDoc(doc(db, 'jobs/p43fij'), { jobId: 'p43fij', taskId: 'p43fi', ownerId: client.uid, clientId: client.uid, workerId: worker.uid, status: 'Assigned', data: { status: 'Assigned' } });
    });
    const res = await callFn('startJob', { jobId: 'p43fij' }, worker.idToken);
    assert.equal(fnErr(res), true, JSON.stringify(res.body));
    const job = await readDoc('jobs/p43fij');
    const task = await readDoc('tasks/p43fi');
    const mirror = await readDoc('tasks/p43fi_open');
    const audits = (await readCollection('admin_logs')).filter((a) => a.targetId === 'p43fij');
    const notifs = (await readCollection(`notifications/${client.uid}/items`)).filter((n) => n.data?.jobId === 'p43fij');
    assert.equal(job.status, 'Assigned');
    assert.equal(task.status, 'Assigned');
    assert.equal(mirror.status, 'Assigned');
    assert.equal(audits.length, 0);
    assert.equal(notifs.length, 0);
    return;
  }

  if (FAIL_POINT === 'after_request_completion_reads_before_writes') {
    await seed(async (db) => {
      await setDoc(doc(db, `users/${client.uid}`), { role: 'client', name: 'Owner' });
      await setDoc(doc(db, `users/${worker.uid}`), { role: 'worker', name: 'Worker' });
      await setDoc(doc(db, 'tasks/p43fi2'), { kind: 'client', taskId: 'p43fi2', ownerId: client.uid, clientId: client.uid, title: 'FI2', status: 'In Progress', workerId: worker.uid, acceptedWorkerId: worker.uid, data: { status: 'In Progress' } });
      await setDoc(doc(db, 'tasks/p43fi2_open'), { kind: 'open', taskId: 'p43fi2', ownerId: client.uid, title: 'FI2', status: 'In Progress', data: { status: 'In Progress' } });
      await setDoc(doc(db, 'jobs/p43fi2j'), { jobId: 'p43fi2j', taskId: 'p43fi2', ownerId: client.uid, clientId: client.uid, workerId: worker.uid, status: 'In Progress', startedAt: Date.now(), data: { status: 'In Progress' } });
    });
    const res = await callFn('requestJobCompletion', { jobId: 'p43fi2j' }, worker.idToken);
    assert.equal(fnErr(res), true, JSON.stringify(res.body));
    const job = await readDoc('jobs/p43fi2j');
    const task = await readDoc('tasks/p43fi2');
    const mirror = await readDoc('tasks/p43fi2_open');
    const audits = (await readCollection('admin_logs')).filter((a) => a.targetId === 'p43fi2j');
    const notifs = (await readCollection(`notifications/${client.uid}/items`)).filter((n) => n.data?.jobId === 'p43fi2j');
    assert.equal(job.status, 'In Progress');
    assert.equal(task.status, 'In Progress');
    assert.equal(mirror.status, 'In Progress');
    assert.equal(audits.length, 0);
    assert.equal(notifs.length, 0);
    return;
  }

  if (FAIL_POINT === 'after_confirm_completion_reads_before_writes') {
    await seed(async (db) => {
      await setDoc(doc(db, `users/${client.uid}`), { role: 'client', name: 'Owner' });
      await setDoc(doc(db, `users/${worker.uid}`), { role: 'worker', name: 'Worker' });
      await setDoc(doc(db, 'tasks/p43fi3'), { kind: 'client', taskId: 'p43fi3', ownerId: client.uid, clientId: client.uid, title: 'FI3', status: 'CompletionRequested', workerId: worker.uid, acceptedWorkerId: worker.uid, data: { status: 'CompletionRequested' } });
      await setDoc(doc(db, 'tasks/p43fi3_open'), { kind: 'open', taskId: 'p43fi3', ownerId: client.uid, title: 'FI3', status: 'CompletionRequested', data: { status: 'CompletionRequested' } });
      await setDoc(doc(db, 'jobs/p43fi3j'), { jobId: 'p43fi3j', taskId: 'p43fi3', ownerId: client.uid, clientId: client.uid, workerId: worker.uid, status: 'CompletionRequested', completionRequestedAt: Date.now(), data: { status: 'CompletionRequested' } });
    });
    const res = await callFn('confirmJobCompletion', { jobId: 'p43fi3j' }, client.idToken);
    assert.equal(fnErr(res), true, JSON.stringify(res.body));
    const job = await readDoc('jobs/p43fi3j');
    const task = await readDoc('tasks/p43fi3');
    const mirror = await readDoc('tasks/p43fi3_open');
    const audits = (await readCollection('admin_logs')).filter((a) => a.targetId === 'p43fi3j');
    const notifs = (await readCollection(`notifications/${worker.uid}/items`)).filter((n) => n.data?.jobId === 'p43fi3j');
    assert.equal(job.status, 'CompletionRequested');
    assert.equal(task.status, 'CompletionRequested');
    assert.equal(mirror.status, 'CompletionRequested');
    assert.equal(audits.length, 0);
    assert.equal(notifs.length, 0);
    return;
  }

  assert.fail(`Set KAAM_TEST_FAIL_POINT to one of: after_start_job_reads_before_writes, after_request_completion_reads_before_writes, after_confirm_completion_reads_before_writes (got: ${FAIL_POINT})`);
});
