import { readFileSync } from 'node:fs';
import { before, after, beforeEach, test } from 'node:test';
import assert from 'node:assert/strict';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, updateDoc, deleteDoc, collection, addDoc } from 'firebase/firestore';

let testEnv;

function authed(uid, claims = {}) {
  return testEnv.authenticatedContext(uid, claims).firestore();
}

function anon() {
  return testEnv.unauthenticatedContext().firestore();
}

async function seed(fn) {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await fn(db);
  });
}

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: 'kaam-efa04-rules-test',
    firestore: {
      rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
  });
});

beforeEach(async () => {
  await testEnv.clearFirestore();
});

after(async () => {
  await testEnv.cleanup();
});

test('client can read own user profile but not another user private profile', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'users/client1'), { name: 'Client 1', role: 'client' });
    await setDoc(doc(db, 'users/client2'), { name: 'Client 2', role: 'client' });
  });
  const db = authed('client1');
  await assertSucceeds(getDoc(doc(db, 'users/client1')));
  await assertFails(getDoc(doc(db, 'users/client2')));
});

test('user cannot self-escalate role/admin or change protected account fields', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'users/client1'), { name: 'Client 1', role: 'client', accountStatus: 'active' });
  });
  const db = authed('client1');
  await assertFails(updateDoc(doc(db, 'users/client1'), { role: 'admin' }));
  await assertFails(updateDoc(doc(db, 'users/client1'), { accountStatus: 'suspended' }));
  await assertFails(updateDoc(doc(db, 'users/client1'), { isAdmin: true }));
  await assertFails(updateDoc(doc(db, 'users/client1'), { verificationStatus: 'verified' }));
  await assertSucceeds(updateDoc(doc(db, 'users/client1'), { name: 'Client One', city: 'Lahore' }));
});

test('admin can read user and moderate protected fields', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'users/client1'), { name: 'Client 1', role: 'client', accountStatus: 'active' });
  });
  const db = authed('admin1', { admin: true });
  await assertSucceeds(getDoc(doc(db, 'users/client1')));
  await assertSucceeds(updateDoc(doc(db, 'users/client1'), { accountStatus: 'suspended', verificationStatus: 'verified' }));
});

test('chat with participants is restricted to participants only', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'chats/chat1'), { participants: ['client1', 'worker1'], updatedAt: 1 });
    await setDoc(doc(db, 'chats/chat1/messages/m1'), { senderId: 'client1', data: { text: 'hi' }, createdAt: 1 });
  });
  const clientDb = authed('client1');
  const otherDb = authed('other1');
  await assertSucceeds(getDoc(doc(clientDb, 'chats/chat1')));
  await assertSucceeds(getDoc(doc(clientDb, 'chats/chat1/messages/m1')));
  await assertFails(getDoc(doc(otherDb, 'chats/chat1')));
  await assertFails(getDoc(doc(otherDb, 'chats/chat1/messages/m1')));
});

test('message create requires senderId == auth.uid and participant membership', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'chats/chat1'), { participants: ['client1', 'worker1'], updatedAt: 1 });
  });
  const clientDb = authed('client1');
  const otherDb = authed('other1');
  await assertSucceeds(addDoc(collection(clientDb, 'chats/chat1/messages'), { senderId: 'client1', data: { text: 'hello' }, createdAt: 2 }));
  await assertFails(addDoc(collection(clientDb, 'chats/chat1/messages'), { senderId: 'worker1', data: { text: 'spoof' }, createdAt: 2 }));
  await assertFails(addDoc(collection(otherDb, 'chats/chat1/messages'), { senderId: 'other1', data: { text: 'intrude' }, createdAt: 2 }));
});

test('notification create allowed only for owner or valid sender to recipient', async () => {
  const senderDb = authed('worker1');
  const recipientDb = authed('client1');
  const otherDb = authed('other1');
  await assertSucceeds(addDoc(collection(senderDb, 'notifications/client1/items'), {
    senderId: 'worker1', recipientId: 'client1', data: { title: 'Offer' }, createdAt: 1
  }));
  await assertFails(addDoc(collection(otherDb, 'notifications/client1/items'), {
    senderId: 'worker1', recipientId: 'client1', data: { title: 'Spoof' }, createdAt: 1
  }));
  await assertFails(getDoc(doc(otherDb, 'notifications/client1')));
  await assertSucceeds(getDoc(doc(recipientDb, 'notifications/client1')));
});

test('review create requires completed job, matching client/worker, and valid rating', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'jobs/job1'), { ownerId: 'client1', clientId: 'client1', workerId: 'worker1', status: 'Completed' });
    await setDoc(doc(db, 'jobs/job2'), { ownerId: 'client1', clientId: 'client1', workerId: 'worker1', status: 'In Progress' });
  });
  const clientDb = authed('client1');
  const otherDb = authed('other1');

  await assertSucceeds(addDoc(collection(clientDb, 'reviews'), {
    authorId: 'client1', reviewerId: 'client1', reviewedUserId: 'worker1', jobId: 'job1', rating: 5, createdAt: 1
  }));
  await assertFails(addDoc(collection(clientDb, 'reviews'), {
    authorId: 'client1', reviewerId: 'client1', reviewedUserId: 'worker1', jobId: 'job2', rating: 5, createdAt: 1
  }));
  await assertFails(addDoc(collection(clientDb, 'reviews'), {
    authorId: 'client1', reviewerId: 'client1', reviewedUserId: 'worker1', jobId: 'job1', rating: 0, createdAt: 1
  }));
  await assertFails(addDoc(collection(otherDb, 'reviews'), {
    authorId: 'other1', reviewerId: 'other1', reviewedUserId: 'worker1', jobId: 'job1', rating: 5, createdAt: 1
  }));
});

test('offers: worker cannot accept own offer; task owner can set accepted status', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'offers/offer1'), {
      taskTitle: 'Fix door', taskOwnerId: 'client1', workerId: 'worker1', status: 'Pending'
    });
  });
  const workerDb = authed('worker1');
  const clientDb = authed('client1');
  await assertFails(updateDoc(doc(workerDb, 'offers/offer1'), { status: 'Accepted' }));
  await assertSucceeds(updateDoc(doc(clientDb, 'offers/offer1'), { status: 'Accepted' }));
});

test('unauthenticated access denied for protected resources', async () => {
  const db = anon();
  await assertFails(getDoc(doc(db, 'users/client1')));
  await assertFails(getDoc(doc(db, 'notifications/client1/items/i1')));
  await assertFails(getDoc(doc(db, 'chats/chat1')));
});
