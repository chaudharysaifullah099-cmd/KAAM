import { readFileSync } from 'node:fs';
import { before, after, beforeEach, test } from 'node:test';
import assert from 'node:assert/strict';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, getDocs, collection } from 'firebase/firestore';

const PROJECT = 'kaam-efa04-rules-test';
const FS_HOST = '127.0.0.1';
const FS_PORT = 8080;
const STORAGE_HOST = '127.0.0.1';
const STORAGE_PORT = 9199;
const AUTH_HOST = 'http://127.0.0.1:9099';
const FUNC_HOST = 'http://127.0.0.1:5001';
const REGION = 'us-central1';

let testEnv;

async function signup(email, password) {
  const res = await fetch(`${AUTH_HOST}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ email, password, returnSecureToken: true }),
  });
  const data = await res.json();
  if (!res.ok) throw new Error(`signup failed: ${JSON.stringify(data)}`);
  return { uid: data.localId, idToken: data.idToken, email };
}

async function callFn(name, data, idToken) {
  const res = await fetch(`${FUNC_HOST}/${PROJECT}/${REGION}/${name}`, {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      ...(idToken ? { Authorization: `Bearer ${idToken}` } : {}),
    },
    body: JSON.stringify({ data }),
  });
  const body = await res.json().catch(() => null);
  return { status: res.status, body };
}

function fnOk(r) { return r.status === 200 && r.body?.result?.ok === true; }
function fnErr(r) { return !fnOk(r); }
function errStatus(r) { return r.body?.error?.status || r.body?.error?.message || JSON.stringify(r.body); }

async function seed(fn) {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await fn(context.firestore());
  });
}

async function readDoc(path) {
  let value;
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const snap = await getDoc(doc(context.firestore(), path));
    value = snap.exists() ? { id: snap.id, ...snap.data() } : null;
  });
  return value;
}

async function readCollection(path) {
  let items = [];
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const snap = await getDocs(collection(context.firestore(), path));
    items = snap.docs.map((d) => ({ id: d.id, ...d.data() }));
  });
  return items;
}

let client;
let worker;
let other;

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: PROJECT,
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8'), host: FS_HOST, port: FS_PORT },
    storage: { rules: readFileSync(new URL('../storage.rules', import.meta.url), 'utf8'), host: STORAGE_HOST, port: STORAGE_PORT },
  });
  client = await signup('client.fn@test.com', 'password123');
  worker = await signup('worker.fn@test.com', 'password123');
  other = await signup('other.fn@test.com', 'password123');
});

beforeEach(async () => {
  await testEnv.clearFirestore();
});

after(async () => {
  await testEnv.cleanup();
});

test('acceptOffer: unauthenticated is rejected', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'offers/offer1'), { taskId: 'task1', taskTitle: 'Fix sink', taskOwnerId: client.uid, workerId: worker.uid, workerName: 'Worker', price: '500', status: 'Pending' });
    await setDoc(doc(db, 'tasks/task1'), { taskId: 'task1', ownerId: client.uid, kind: 'client', title: 'Fix sink', status: 'Open', data: { status: 'Open' } });
  });
  const r = await callFn('acceptOffer', { offerId: 'offer1' }, null);
  assert.equal(fnErr(r), true);
  assert.match(errStatus(r), /UNAUTHENTICATED|auth/i);
});

test('acceptOffer: wrong owner is rejected', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'offers/offer1'), { taskId: 'task1', taskTitle: 'Fix sink', taskOwnerId: client.uid, workerId: worker.uid, workerName: 'Worker', price: '500', status: 'Pending' });
    await setDoc(doc(db, 'tasks/task1'), { taskId: 'task1', ownerId: client.uid, kind: 'client', title: 'Fix sink', status: 'Open', data: { status: 'Open' } });
  });
  const r = await callFn('acceptOffer', { offerId: 'offer1' }, other.idToken);
  assert.equal(fnErr(r), true);
});

test('acceptOffer: success creates one job, updates task, rejects competitors, creates deterministic notification', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'tasks/task1'), { taskId: 'task1', ownerId: client.uid, kind: 'client', title: 'Fix sink', status: 'Open', data: { status: 'Open' } });
    await setDoc(doc(db, 'tasks/task1_open'), { taskId: 'task1', ownerId: client.uid, kind: 'open', title: 'Fix sink', status: 'Open', data: { status: 'Open' } });
    await setDoc(doc(db, 'offers/offer1'), { taskId: 'task1', taskTitle: 'Fix sink', taskOwnerId: client.uid, workerId: worker.uid, workerName: 'Worker One', price: '500', status: 'Pending' });
    await setDoc(doc(db, 'offers/offer2'), { taskId: 'task1', taskTitle: 'Fix sink', taskOwnerId: client.uid, workerId: other.uid, workerName: 'Other Worker', price: '600', status: 'Pending' });
  });
  const r = await callFn('acceptOffer', { offerId: 'offer1' }, client.idToken);
  assert.equal(fnOk(r), true, errStatus(r));

  const offer1 = await readDoc('offers/offer1');
  const offer2 = await readDoc('offers/offer2');
  const task = await readDoc('tasks/task1');
  const job = await readDoc('jobs/job_task1');
  const notif = await readDoc(`notifications/${worker.uid}/items/offer_accept_offer1_${worker.uid}`);
  const jobs = (await readCollection('jobs')).filter((j) => j.taskId === 'task1');

  assert.equal(offer1.status, 'Accepted');
  assert.equal(offer2.status, 'Rejected');
  assert.equal(task.status, 'In Progress');
  assert.equal(jobs.length, 1);
  assert.equal(job.clientId, client.uid);
  assert.equal(job.workerId, worker.uid);
  assert.equal(job.offerId, 'offer1');
  assert.equal(notif.recipientId, worker.uid);
  assert.equal(notif.eventType, 'offer.accepted');
});

test('acceptOffer: repeated acceptance is rejected (idempotent/safe)', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'tasks/task1'), { taskId: 'task1', ownerId: client.uid, kind: 'client', title: 'Fix sink', status: 'Open', data: { status: 'Open' } });
    await setDoc(doc(db, 'offers/offer1'), { taskId: 'task1', taskTitle: 'Fix sink', taskOwnerId: client.uid, workerId: worker.uid, workerName: 'Worker One', price: '500', status: 'Pending' });
  });
  const first = await callFn('acceptOffer', { offerId: 'offer1' }, client.idToken);
  assert.equal(fnOk(first), true, errStatus(first));
  const second = await callFn('acceptOffer', { offerId: 'offer1' }, client.idToken);
  assert.equal(fnErr(second), true);
});

test('acceptOffer: concurrent acceptance yields one success, one job, one accepted offer', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'tasks/taskR'), { taskId: 'taskR', ownerId: client.uid, kind: 'client', title: 'Race', status: 'Open', data: { status: 'Open' } });
    await setDoc(doc(db, 'offers/offerRa'), { taskId: 'taskR', taskTitle: 'Race', taskOwnerId: client.uid, workerId: worker.uid, workerName: 'Worker One', price: '100', status: 'Pending' });
    await setDoc(doc(db, 'offers/offerRb'), { taskId: 'taskR', taskTitle: 'Race', taskOwnerId: client.uid, workerId: other.uid, workerName: 'Other', price: '200', status: 'Pending' });
  });
  const [ra, rb] = await Promise.all([
    callFn('acceptOffer', { offerId: 'offerRa' }, client.idToken),
    callFn('acceptOffer', { offerId: 'offerRb' }, client.idToken),
  ]);
  const successCount = (fnOk(ra) ? 1 : 0) + (fnOk(rb) ? 1 : 0);
  const oa = await readDoc('offers/offerRa');
  const ob = await readDoc('offers/offerRb');
  const jobs = (await readCollection('jobs')).filter((j) => j.taskId === 'taskR');
  assert.equal(successCount, 1, `ra=${errStatus(ra)} rb=${errStatus(rb)}`);
  assert.equal(jobs.length, 1);
  assert.deepEqual([oa.status, ob.status].sort(), ['Accepted', 'Rejected']);
});

test('submitReview: successful submission creates deterministic review', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'jobs/job_done'), { jobId: 'job_done', ownerId: client.uid, clientId: client.uid, workerId: worker.uid, taskId: 'task1', taskTitle: 'Fix sink', status: 'Completed' });
  });
  const r = await callFn('submitReview', { jobId: 'job_done', rating: 5, text: 'Great work' }, client.idToken);
  assert.equal(fnOk(r), true, errStatus(r));
  const review = await readDoc(`reviews/review_job_done_${client.uid}`);
  assert.equal(review.reviewerId, client.uid);
  assert.equal(review.reviewedUserId, worker.uid);
  assert.equal(review.rating, 5);
});

test('submitReview: invalid rating and self-review rejected', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'jobs/job_done'), { jobId: 'job_done', ownerId: client.uid, clientId: client.uid, workerId: worker.uid, taskId: 'task1', taskTitle: 'Fix sink', status: 'Completed' });
    await setDoc(doc(db, 'jobs/job_self'), { jobId: 'job_self', ownerId: worker.uid, clientId: worker.uid, workerId: worker.uid, taskId: 'taskS', taskTitle: 'Self', status: 'Completed' });
  });
  const badRating = await callFn('submitReview', { jobId: 'job_done', rating: 6, text: 'bad' }, client.idToken);
  const selfReview = await callFn('submitReview', { jobId: 'job_self', rating: 5, text: 'me' }, worker.idToken);
  assert.equal(fnErr(badRating), true);
  assert.equal(fnErr(selfReview), true);
});

test('submitReview: duplicate and concurrent duplicate submissions rejected; only one review exists', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'jobs/job_race'), { jobId: 'job_race', ownerId: client.uid, clientId: client.uid, workerId: worker.uid, taskId: 'taskR2', taskTitle: 'Race', status: 'Completed' });
  });
  const first = await callFn('submitReview', { jobId: 'job_race', rating: 5, text: 'A' }, client.idToken);
  assert.equal(fnOk(first), true, errStatus(first));
  const dup = await callFn('submitReview', { jobId: 'job_race', rating: 4, text: 'B' }, client.idToken);
  assert.equal(fnErr(dup), true);

  await seed(async (db) => {
    await setDoc(doc(db, 'jobs/job_race2'), { jobId: 'job_race2', ownerId: client.uid, clientId: client.uid, workerId: worker.uid, taskId: 'taskR3', taskTitle: 'Race2', status: 'Completed' });
  });
  const [r1, r2] = await Promise.all([
    callFn('submitReview', { jobId: 'job_race2', rating: 5, text: 'A' }, client.idToken),
    callFn('submitReview', { jobId: 'job_race2', rating: 4, text: 'B' }, client.idToken),
  ]);
  const successCount = (fnOk(r1) ? 1 : 0) + (fnOk(r2) ? 1 : 0);
  const reviews = (await readCollection('reviews')).filter((r) => r.jobId === 'job_race2');
  assert.equal(successCount, 1, `r1=${errStatus(r1)} r2=${errStatus(r2)}`);
  assert.equal(reviews.length, 1);
});
