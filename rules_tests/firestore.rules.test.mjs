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

test('cross-user notification fabrication is blocked; owner can create/read own notification', async () => {
  const senderDb = authed('worker1');
  const recipientDb = authed('client1');
  const otherDb = authed('other1');
  // Cross-user create denied (business events must come from trusted backend).
  await assertFails(addDoc(collection(senderDb, 'notifications/client1/items'), {
    senderId: 'worker1', recipientId: 'client1', type: 'payment', data: { title: 'Fake payment' }, createdAt: 1
  }));
  // Spoofed sender denied.
  await assertFails(addDoc(collection(otherDb, 'notifications/client1/items'), {
    senderId: 'worker1', recipientId: 'client1', data: { title: 'Spoof' }, createdAt: 1
  }));
  // Owner can create own notification.
  await assertSucceeds(addDoc(collection(recipientDb, 'notifications/client1/items'), {
    senderId: 'client1', recipientId: 'client1', type: 'local', data: { title: 'Local' }, createdAt: 1
  }));
  await assertFails(getDoc(doc(otherDb, 'notifications/client1')));
  await assertSucceeds(getDoc(doc(recipientDb, 'notifications/client1')));
});

test('direct client review creation is blocked (trusted function required)', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'jobs/job1'), { ownerId: 'client1', clientId: 'client1', workerId: 'worker1', status: 'Completed' });
  });
  const clientDb = authed('client1');
  await assertFails(addDoc(collection(clientDb, 'reviews'), {
    authorId: 'client1', reviewerId: 'client1', reviewedUserId: 'worker1', jobId: 'job1', rating: 5, createdAt: 1
  }));
});

test('direct client offer acceptance/rejection is blocked (trusted function required)', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'offers/offer1'), {
      taskTitle: 'Fix door', taskOwnerId: 'client1', workerId: 'worker1', status: 'Pending'
    });
  });
  const workerDb = authed('worker1');
  const clientDb = authed('client1');
  await assertFails(updateDoc(doc(workerDb, 'offers/offer1'), { status: 'Accepted' }));
  await assertFails(updateDoc(doc(clientDb, 'offers/offer1'), { status: 'Accepted' }));
  await assertFails(updateDoc(doc(clientDb, 'offers/offer1'), { status: 'Rejected' }));
});

test('unauthenticated access denied for protected resources', async () => {
  const db = anon();
  await assertFails(getDoc(doc(db, 'users/client1')));
  await assertFails(getDoc(doc(db, 'notifications/client1/items/i1')));
  await assertFails(getDoc(doc(db, 'chats/chat1')));
});

test('chat create rejects missing/invalid participants', async () => {
  const db = authed('client1');
  await assertFails(setDoc(doc(db, 'chats/bad1'), { participants: ['client1'], updatedAt: 1 })); // only 1
  await assertFails(setDoc(doc(db, 'chats/bad2'), { participants: ['client1', 'client1'], updatedAt: 1 })); // duplicate
  await assertFails(setDoc(doc(db, 'chats/bad3'), { participants: ['worker1', 'other1'], updatedAt: 1 })); // missing self
});

test('legacy chat without participants is denied (no insecure fallback)', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'chats/legacy1'), { updatedAt: 1 });
    await setDoc(doc(db, 'chats/legacy1/messages/m1'), { senderId: 'user1', data: { text: 'hi' }, createdAt: 1 });
  });
  const db = authed('user2');
  await assertFails(getDoc(doc(db, 'chats/legacy1')));
  await assertFails(getDoc(doc(db, 'chats/legacy1/messages/m1')));
  await assertFails(addDoc(collection(db, 'chats/legacy1/messages'), { senderId: 'user2', data: { text: 'intrude' }, createdAt: 2 }));
});

test('direct client job creation is blocked (trusted function required)', async () => {
  const db = authed('client1');
  await assertFails(setDoc(doc(db, 'jobs/job_new'), { ownerId: 'client1', clientId: 'client1', workerId: 'worker1', status: 'In Progress' }));
});
