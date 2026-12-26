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

test('admin can read user and moderate allowed fields but cannot directly write trusted approval fields', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'users/client1'), { name: 'Client 1', role: 'client', accountStatus: 'active' });
    await setDoc(doc(db, 'users/worker1'), { name: 'Worker 1', role: 'worker', accountStatus: 'active', workerApprovalStatus: 'pending' });
  });
  const db = authed('admin1', { admin: true });
  await assertSucceeds(getDoc(doc(db, 'users/client1')));
  await assertSucceeds(updateDoc(doc(db, 'users/client1'), { accountStatus: 'suspended' }));
  // F1: admin client cannot bypass trusted callable for approval/verification fields.
  await assertFails(updateDoc(doc(db, 'users/worker1'), { workerApprovalStatus: 'approved', workerApproved: true }));
  await assertFails(updateDoc(doc(db, 'users/worker1'), { workerApprovalStatus: 'rejected' }));
  await assertFails(updateDoc(doc(db, 'users/worker1'), { verificationStatus: 'verified' }));
  await assertFails(updateDoc(doc(db, 'users/worker1'), { workerApprovalReviewedBy: 'admin1' }));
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

test('task owner can edit safe fields but cannot mutate protected workflow fields', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'tasks/task1'), {
      taskId: 'task1', ownerId: 'client1', kind: 'client', title: 'Old', status: 'Open',
      category: 'Cleaning', description: 'd', budget: '100', location: 'Lahore', createdAt: 1, updatedAt: 1,
      data: { status: 'Open' }
    });
  });
  const owner = authed('client1');
  const other = authed('worker1');
  await assertSucceeds(updateDoc(doc(owner, 'tasks/task1'), { title: 'New title', description: 'updated', updatedAt: 2 }));
  await assertFails(updateDoc(doc(owner, 'tasks/task1'), { ownerId: 'worker1' }));
  await assertFails(updateDoc(doc(owner, 'tasks/task1'), { status: 'In Progress' }));
  await assertFails(updateDoc(doc(owner, 'tasks/task1'), { acceptedWorkerId: 'worker1' }));
  await assertFails(updateDoc(doc(owner, 'tasks/task1'), { acceptedOfferId: 'offer1' }));
  await assertFails(updateDoc(doc(other, 'tasks/task1'), { title: 'hijack' }));
});

test('task create rejects non-open or pre-assigned workflow fields', async () => {
  const owner = authed('client1');
  await assertFails(setDoc(doc(owner, 'tasks/bad1'), { ownerId: 'client1', title: 'Bad', status: 'In Progress' }));
  await assertFails(setDoc(doc(owner, 'tasks/bad2'), { ownerId: 'client1', title: 'Bad', acceptedWorkerId: 'worker1' }));
  await assertSucceeds(setDoc(doc(owner, 'tasks/good1'), { ownerId: 'client1', title: 'Good', status: 'Open', kind: 'client' }));
});

test('notification owner cannot change protected identity/event fields', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'notifications/client1/items/n1'), {
      senderId: 'system', recipientId: 'client1', eventType: 'offer.accepted', eventKey: 'k1', data: { title: 'x' }, read: false
    });
  });
  const owner = authed('client1');
  await assertSucceeds(updateDoc(doc(owner, 'notifications/client1/items/n1'), { read: true, readAt: 123 }));
  await assertFails(updateDoc(doc(owner, 'notifications/client1/items/n1'), { eventType: 'payment' }));
  await assertFails(updateDoc(doc(owner, 'notifications/client1/items/n1'), { recipientId: 'worker1' }));
});

test('direct client offer create is blocked (trusted function required)', async () => {
  const workerDb = authed('worker1');
  await assertFails(setDoc(doc(workerDb, 'offers/offer_new'), {
    taskId: 'task1',
    taskTitle: 'Fix door',
    taskOwnerId: 'client1',
    workerId: 'worker1',
    workerName: 'Worker 1',
    price: '500',
    message: 'I can do this',
    status: 'Pending',
    createdAt: 1,
  }));
});

test('worker can edit own pending offer message/price but cannot spoof identity or status', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'offers/offer1'), {
      offerId: 'offer1', taskId: 'task1', taskTitle: 'Fix door', taskOwnerId: 'client1', workerId: 'worker1', workerName: 'Worker 1', price: '500', message: 'old', status: 'Pending', createdAt: 1
    });
    await setDoc(doc(db, 'offers/offer2'), {
      offerId: 'offer2', taskId: 'task1', taskTitle: 'Fix door', taskOwnerId: 'client1', workerId: 'worker1', workerName: 'Worker 1', price: '500', message: 'old', status: 'Accepted', createdAt: 1
    });
  });
  const workerDb = authed('worker1');
  const clientDb = authed('client1');
  await assertSucceeds(updateDoc(doc(workerDb, 'offers/offer1'), { message: 'new message', price: '600', updatedAt: 2 }));
  await assertFails(updateDoc(doc(workerDb, 'offers/offer1'), { workerId: 'worker2' }));
  await assertFails(updateDoc(doc(workerDb, 'offers/offer1'), { taskOwnerId: 'worker1' }));
  await assertFails(updateDoc(doc(workerDb, 'offers/offer1'), { taskId: 'task2' }));
  await assertFails(updateDoc(doc(workerDb, 'offers/offer1'), { status: 'Accepted' }));
  await assertFails(updateDoc(doc(workerDb, 'offers/offer2'), { message: 'edit accepted' })); // not pending
  await assertFails(updateDoc(doc(clientDb, 'offers/offer1'), { message: 'client edit' }));
});

test('task nested data updates allow safe content but block protected/unknown workflow keys and bad types', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'tasks/task1'), {
      taskId: 'task1', ownerId: 'client1', kind: 'client', title: 'Old', status: 'Open',
      category: 'Cleaning', description: 'd', budget: '100', location: 'Lahore', createdAt: 1, updatedAt: 1,
      data: { title: 'Old', category: 'Cleaning', description: 'd', budget: '100', location: 'Lahore', docId: 'task1' }
    });
    await setDoc(doc(db, 'tasks/task2'), {
      taskId: 'task2', ownerId: 'client1', kind: 'open', title: 'Legacy', status: 'In Progress',
      createdAt: 1, updatedAt: 1,
      data: { title: 'Legacy', taskId: 'task2', ownerId: 'client1', status: 'In Progress', workerId: 'worker1', worker: 'Worker 1', acceptedOfferId: 'offer1' }
    });
  });
  const owner = authed('client1');

  // Legitimate content update.
  await assertSucceeds(updateDoc(doc(owner, 'tasks/task1'), {
    title: 'New', description: 'updated', updatedAt: 2,
    data: { title: 'New', category: 'Cleaning', description: 'updated', budget: '100', location: 'Lahore', docId: 'task1' }
  }));

  // Protected nested workflow keys cannot be changed.
  await assertFails(updateDoc(doc(owner, 'tasks/task1'), {
    updatedAt: 3,
    data: { title: 'New', category: 'Cleaning', description: 'updated', budget: '100', location: 'Lahore', docId: 'task1', status: 'In Progress' }
  }));
  await assertFails(updateDoc(doc(owner, 'tasks/task1'), {
    updatedAt: 3,
    data: { title: 'New', category: 'Cleaning', description: 'updated', budget: '100', location: 'Lahore', docId: 'task1', workerId: 'worker1' }
  }));
  await assertFails(updateDoc(doc(owner, 'tasks/task1'), {
    updatedAt: 3,
    data: { title: 'New', category: 'Cleaning', description: 'updated', budget: '100', location: 'Lahore', docId: 'task1', acceptedOfferId: 'offer1' }
  }));

  // Unknown nested workflow field not allowed.
  await assertFails(updateDoc(doc(owner, 'tasks/task1'), {
    updatedAt: 3,
    data: { title: 'New', category: 'Cleaning', description: 'updated', budget: '100', location: 'Lahore', docId: 'task1', hackStatus: 'Accepted' }
  }));

  // Unexpected field types rejected.
  await assertFails(updateDoc(doc(owner, 'tasks/task1'), {
    updatedAt: 3,
    data: { title: 123, category: 'Cleaning', description: 'updated', budget: '100', location: 'Lahore', docId: 'task1' }
  }));

  // Legacy task with existing protected keys can still receive safe content edit (protected keys unchanged).
  await assertSucceeds(updateDoc(doc(owner, 'tasks/task2'), {
    title: 'Legacy updated', updatedAt: 4,
    data: { title: 'Legacy updated', taskId: 'task2', ownerId: 'client1', status: 'In Progress', workerId: 'worker1', worker: 'Worker 1', acceptedOfferId: 'offer1' }
  }));

  // But cannot change protected nested key on legacy task.
  await assertFails(updateDoc(doc(owner, 'tasks/task2'), {
    title: 'Legacy updated', updatedAt: 5,
    data: { title: 'Legacy updated', taskId: 'task2', ownerId: 'client1', status: 'Completed', workerId: 'worker1', worker: 'Worker 1', acceptedOfferId: 'offer1' }
  }));
});

test('task create rejects unknown nested data fields and bad data types', async () => {
  const owner = authed('client1');
  await assertFails(setDoc(doc(owner, 'tasks/bad_nested1'), {
    ownerId: 'client1', title: 'Bad', status: 'Open', kind: 'client',
    data: { title: 'Bad', status: 'Open' }
  }));
  await assertFails(setDoc(doc(owner, 'tasks/bad_nested2'), {
    ownerId: 'client1', title: 'Bad', status: 'Open', kind: 'client',
    data: { title: 123 }
  }));
  await assertFails(setDoc(doc(owner, 'tasks/bad_nested3'), {
    ownerId: 'client1', title: 'Bad', status: 'Open', kind: 'client',
    data: { title: 'Bad', unknownField: 'x' }
  }));
  await assertSucceeds(setDoc(doc(owner, 'tasks/good_nested1'), {
    ownerId: 'client1', title: 'Good', status: 'Open', kind: 'client',
    data: { title: 'Good', category: 'Cleaning', description: 'ok', budget: '100', location: 'Lahore', docId: 'tasks/good_nested1' }
  }));
});
test('user cannot change role after it is set (prevents client->worker escalation by profile edit)', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'users/client1'), { name: 'Client 1', role: 'client', accountStatus: 'active' });
    await setDoc(doc(db, 'users/worker1'), { name: 'Worker 1', role: 'worker', accountStatus: 'active' });
    await setDoc(doc(db, 'users/norole1'), { name: 'No Role', accountStatus: 'active' });
  });
  const clientDb = authed('client1');
  const workerDb = authed('worker1');
  const noRoleDb = authed('norole1');
  const otherDb = authed('other1');
  await assertFails(updateDoc(doc(clientDb, 'users/client1'), { role: 'worker' }));
  await assertFails(updateDoc(doc(workerDb, 'users/worker1'), { role: 'client' }));
  await assertSucceeds(updateDoc(doc(noRoleDb, 'users/norole1'), { role: 'worker' })); // one-time selection allowed
  await assertFails(updateDoc(doc(clientDb, 'users/worker1'), { role: 'client' })); // cannot modify another user
  await assertFails(updateDoc(doc(otherDb, 'users/client1'), { name: 'x' }));
});
test('F1/F5: normal user cannot self-create or self-update trusted worker approval fields', async () => {
  const db = authed('worker1');
  await assertFails(setDoc(doc(db, 'users/worker1'), {
    name: 'W', role: 'worker', verificationStatus: 'verified', updatedAt: 1
  }));
  await assertFails(setDoc(doc(db, 'users/worker1'), {
    name: 'W', role: 'worker', workerApprovalStatus: 'approved', workerApproved: true, updatedAt: 1
  }));
  await assertSucceeds(setDoc(doc(db, 'users/worker1'), {
    name: 'W', role: 'worker', city: 'Lahore', updatedAt: 1
  }));
  await assertFails(updateDoc(doc(db, 'users/worker1'), { workerApprovalStatus: 'approved' }));
  await assertFails(updateDoc(doc(db, 'users/worker1'), { workerApproved: true }));
  await assertFails(updateDoc(doc(db, 'users/worker1'), { verificationStatus: 'verified' }));
});

test('F6: admin client cannot fabricate admin audit logs (server-controlled only)', async () => {
  const adminDb = authed('admin1', { admin: true });
  const userDb = authed('client1');
  await assertFails(addDoc(collection(adminDb, 'admin_logs'), {
    action: 'fake_worker_approved', targetType: 'user', targetId: 'worker1', actorUid: 'admin1', createdAtMs: Date.now()
  }));
  await assertFails(addDoc(collection(userDb, 'admin_logs'), {
    action: 'fake', targetType: 'user', targetId: 'worker1', actorUid: 'client1', createdAtMs: Date.now()
  }));
});

test('Phase3 reports: reporter can read own report; unrelated user denied; admin can read', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'reports/r1'), { reporterId: 'client1', targetType: 'user', targetId: 'worker1', reason: 'spam', status: 'open', createdAt: 1 });
  });
  await assertSucceeds(getDoc(doc(authed('client1'), 'reports/r1')));
  await assertFails(getDoc(doc(authed('other1'), 'reports/r1')));
  await assertSucceeds(getDoc(doc(authed('admin1', { admin: true }), 'reports/r1')));
});

test('Phase3 reports: clients cannot create/update/delete reports directly', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'reports/r2'), { reporterId: 'client1', targetType: 'task', targetId: 'task1', reason: 'bad', status: 'open', createdAt: 1 });
  });
  const clientDb = authed('client1');
  const adminDb = authed('admin1', { admin: true });
  await assertFails(setDoc(doc(clientDb, 'reports/r_client'), { reporterId: 'client1', targetType: 'task', targetId: 'task1', reason: 'x', status: 'open', createdAt: 1 }));
  await assertFails(updateDoc(doc(clientDb, 'reports/r2'), { status: 'closed' }));
  await assertFails(deleteDoc(doc(clientDb, 'reports/r2')));
  await assertFails(setDoc(doc(adminDb, 'reports/r_admin'), { reporterId: 'admin1', targetType: 'task', targetId: 'task1', reason: 'x', status: 'open', createdAt: 1 }));
  await assertFails(updateDoc(doc(adminDb, 'reports/r2'), { status: 'closed' }));
});

test('Phase3 disputes: participant/admin can read; unrelated denied; no client writes', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'disputes/d1'), { reporterId: 'client1', clientId: 'client1', workerId: 'worker1', taskId: 't1', reason: 'issue', status: 'open', createdAt: 1 });
  });
  await assertSucceeds(getDoc(doc(authed('client1'), 'disputes/d1')));
  await assertSucceeds(getDoc(doc(authed('worker1'), 'disputes/d1')));
  await assertFails(getDoc(doc(authed('other1'), 'disputes/d1')));
  await assertSucceeds(getDoc(doc(authed('admin1', { admin: true }), 'disputes/d1')));

  const clientDb = authed('client1');
  const adminDb = authed('admin1', { admin: true });
  await assertFails(setDoc(doc(clientDb, 'disputes/d_client'), { reporterId: 'client1', clientId: 'client1', workerId: 'worker1', taskId: 't1', reason: 'x', status: 'open', createdAt: 1 }));
  await assertFails(updateDoc(doc(clientDb, 'disputes/d1'), { status: 'resolved' }));
  await assertFails(deleteDoc(doc(clientDb, 'disputes/d1')));
  await assertFails(updateDoc(doc(adminDb, 'disputes/d1'), { status: 'resolved' }));
});
