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

test('admin can read user but cannot directly write trusted approval/suspension fields (callable-only)', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'users/client1'), { name: 'Client 1', role: 'client', accountStatus: 'active' });
    await setDoc(doc(db, 'users/worker1'), { name: 'Worker 1', role: 'worker', accountStatus: 'active', workerApprovalStatus: 'pending' });
  });
  const db = authed('admin1', { admin: true });
  await assertSucceeds(getDoc(doc(db, 'users/client1')));
  // Admin client cannot bypass trusted callable for account suspension/status fields.
  await assertFails(updateDoc(doc(db, 'users/client1'), { accountStatus: 'suspended' }));
  await assertFails(updateDoc(doc(db, 'users/client1'), { accountStatus: 'active', accountStatusReason: 'x' }));
  await assertFails(updateDoc(doc(db, 'users/worker1'), { suspendedBy: 'admin1', suspendedAt: 1 }));
  // Admin client cannot bypass trusted callable for approval/verification fields.
  await assertFails(updateDoc(doc(db, 'users/worker1'), { workerApprovalStatus: 'approved', workerApproved: true }));
  await assertFails(updateDoc(doc(db, 'users/worker1'), { workerApprovalStatus: 'rejected' }));
  await assertFails(updateDoc(doc(db, 'users/worker1'), { verificationStatus: 'verified' }));
  await assertFails(updateDoc(doc(db, 'users/worker1'), { workerApprovalReviewedBy: 'admin1' }));
  await assertFails(updateDoc(doc(db, 'users/worker1'), { workerApprovalReconcileRequired: false }));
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

test('notifications: client cannot forge/create notifications; only backend creates; owner/admin reads enforced', async () => {
  const senderDb = authed('worker1');
  const recipientDb = authed('client1');
  const otherDb = authed('other1');
  // Cross-user create denied.
  await assertFails(addDoc(collection(senderDb, 'notifications/client1/items'), {
    senderId: 'worker1', recipientId: 'client1', type: 'payment', data: { title: 'Fake payment' }, createdAt: 1
  }));
  // Spoofed sender denied.
  await assertFails(addDoc(collection(otherDb, 'notifications/client1/items'), {
    senderId: 'worker1', recipientId: 'client1', data: { title: 'Spoof' }, createdAt: 1
  }));
  // Owner cannot self-create/forge own "system" notification (backend-only creation).
  await assertFails(addDoc(collection(recipientDb, 'notifications/client1/items'), {
    senderId: 'client1', recipientId: 'client1', type: 'local', data: { title: 'Local' }, createdAt: 1
  }));
  // Backend-created notification is readable by owner but not by other user.
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'notifications/client1/items/n_backend'), {
      senderId: 'system', recipientId: 'client1', type: 'task_review', title: 'Task approved', body: 'ok',
      data: { taskId: 't1' }, read: false, eventType: 'task.review', eventKey: 'task_review_t1', createdAt: 1
    });
  });
  await assertFails(getDoc(doc(otherDb, 'notifications/client1/items/n_backend')));
  await assertSucceeds(getDoc(doc(recipientDb, 'notifications/client1/items/n_backend')));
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

test('task owner can edit safe fields only in pre-assignment states; cannot mutate protected workflow fields; cannot edit assigned tasks directly', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'tasks/task_pending'), {
      taskId: 'task_pending', ownerId: 'client1', kind: 'client', title: 'Old', status: 'Pending Admin Approval',
      category: 'Cleaning', description: 'd', budget: '100', location: 'Lahore', createdAt: 1, updatedAt: 1,
      data: { title: 'Old', category: 'Cleaning', description: 'd', budget: '100', location: 'Lahore' }
    });
    await setDoc(doc(db, 'tasks/task_open'), {
      taskId: 'task_open', ownerId: 'client1', kind: 'client', title: 'Open', status: 'Open',
      category: 'Cleaning', description: 'd', budget: '100', location: 'Lahore', createdAt: 1, updatedAt: 1,
      data: { title: 'Open', category: 'Cleaning', description: 'd', budget: '100', location: 'Lahore' }
    });
    await setDoc(doc(db, 'tasks/task_assigned'), {
      taskId: 'task_assigned', ownerId: 'client1', kind: 'client', title: 'Assigned', status: 'Assigned',
      category: 'Cleaning', description: 'd', budget: '100', location: 'Lahore', createdAt: 1, updatedAt: 1,
      data: { title: 'Assigned' }
    });
  });
  const owner = authed('client1');
  const other = authed('worker1');
  await assertSucceeds(updateDoc(doc(owner, 'tasks/task_pending'), { title: 'New title', description: 'updated', updatedAt: 2, data: { title: 'New title', category: 'Cleaning', description: 'updated', budget: '100', location: 'Lahore' } }));
  await assertFails(updateDoc(doc(owner, 'tasks/task_pending'), { ownerId: 'worker1' }));
  await assertFails(updateDoc(doc(owner, 'tasks/task_pending'), { status: 'In Progress' }));
  await assertFails(updateDoc(doc(owner, 'tasks/task_pending'), { acceptedWorkerId: 'worker1' }));
  await assertFails(updateDoc(doc(owner, 'tasks/task_pending'), { acceptedOfferId: 'offer1' }));
  await assertFails(updateDoc(doc(owner, 'tasks/task_pending'), { approvalStatus: 'approved' }));
  await assertFails(updateDoc(doc(owner, 'tasks/task_pending'), { reviewedBy: 'admin1' }));
  await assertFails(updateDoc(doc(owner, 'tasks/task_pending'), { taskApprovalReason: 'nope' }));
  await assertFails(updateDoc(doc(other, 'tasks/task_pending'), { title: 'hijack' }));
  // Open unassigned tasks can be edited directly by owner (safe fields only); assigned cannot.
  await assertSucceeds(updateDoc(doc(owner, 'tasks/task_open'), { title: 'Updated open', updatedAt: 2, data: { title: 'Updated open', category: 'Cleaning', description: 'd', budget: '100', location: 'Lahore' } }));
  await assertFails(updateDoc(doc(owner, 'tasks/task_open'), { status: 'Assigned', updatedAt: 2 }));
  await assertFails(updateDoc(doc(owner, 'tasks/task_open'), { acceptedWorkerId: 'worker1', updatedAt: 2 }));
  await assertFails(updateDoc(doc(owner, 'tasks/task_assigned'), { title: 'bypass', updatedAt: 2 }));
});

test('task create allows Open client task + open mirror; rejects assignment/workflow tampering', async () => {
  const owner = authed('client1');
  await assertFails(setDoc(doc(owner, 'tasks/bad1'), { ownerId: 'client1', title: 'Bad', status: 'In Progress', kind: 'client' }));
  await assertFails(setDoc(doc(owner, 'tasks/bad2'), { ownerId: 'client1', title: 'Bad', status: 'Open', kind: 'client', acceptedWorkerId: 'worker1' }));
  await assertFails(setDoc(doc(owner, 'tasks/bad3'), { ownerId: 'client1', title: 'Bad', status: 'Open', kind: 'client', reviewedBy: 'admin1' }));
  // New workflow: client posts task directly as Open (no admin approval).
  await assertSucceeds(setDoc(doc(owner, 'tasks/good1'), { ownerId: 'client1', taskId: 'good1', title: 'Good', status: 'Open', kind: 'client', createdAt: 1, updatedAt: 1, data: { title: 'Good', ownerId: 'client1', taskId: 'good1' } }));
  // Client may create matching open mirror for own task.
  await assertSucceeds(setDoc(doc(owner, 'tasks/good1_open'), { ownerId: 'client1', taskId: 'good1', title: 'Good', status: 'Open', kind: 'open', createdAt: 1, updatedAt: 1, data: { taskId: 'good1', ownerId: 'client1', title: 'Good', category: 'Other', due: 'Due soon', price: '100', where: 'Remote', mode: 'Remote', km: '', client: 'C', posted: 'Just now', description: 'd' } }));
  // Cannot create mirror with mismatched id/owner or assignment fields.
  await assertFails(setDoc(doc(owner, 'tasks/good1_open_bad'), { ownerId: 'client1', taskId: 'good1', title: 'Good', status: 'Open', kind: 'open', data: { taskId: 'good1', ownerId: 'client1' } }));
  await assertFails(setDoc(doc(owner, 'tasks/good2_open'), { ownerId: 'client2', taskId: 'good2', title: 'Bad', status: 'Open', kind: 'open', data: { taskId: 'good2', ownerId: 'client2' } }));
});

test('notification owner cannot change protected identity/event fields', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'notifications/client1/items/n1'), {
      senderId: 'system', recipientId: 'client1', eventType: 'offer.accepted', eventKey: 'k1',
      type: 'accepted', title: 'Offer accepted', body: 'ok', data: { title: 'x' }, read: false
    });
  });
  const owner = authed('client1');
  const other = authed('worker1');
  await assertSucceeds(updateDoc(doc(owner, 'notifications/client1/items/n1'), { read: true, readAt: 123, updatedAt: 124 }));
  await assertFails(updateDoc(doc(owner, 'notifications/client1/items/n1'), { eventType: 'payment' }));
  await assertFails(updateDoc(doc(owner, 'notifications/client1/items/n1'), { recipientId: 'worker1' }));
  await assertFails(updateDoc(doc(owner, 'notifications/client1/items/n1'), { senderId: 'worker1' }));
  await assertFails(updateDoc(doc(owner, 'notifications/client1/items/n1'), { type: 'payment' }));
  await assertFails(updateDoc(doc(owner, 'notifications/client1/items/n1'), { title: 'Forged' }));
  await assertFails(updateDoc(doc(owner, 'notifications/client1/items/n1'), { body: 'Forged' }));
  await assertFails(updateDoc(doc(owner, 'notifications/client1/items/n1'), { data: { title: 'forged' } }));
  await assertFails(updateDoc(doc(other, 'notifications/client1/items/n1'), { read: true, readAt: 123, updatedAt: 124 }));
  await assertFails(deleteDoc(doc(owner, 'notifications/client1/items/n1')));
  await assertFails(deleteDoc(doc(other, 'notifications/client1/items/n1')));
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
      taskId: 'task1', ownerId: 'client1', kind: 'client', title: 'Old', status: 'Pending Admin Approval',
      category: 'Cleaning', description: 'd', budget: '100', location: 'Lahore', createdAt: 1, updatedAt: 1,
      data: { title: 'Old', category: 'Cleaning', description: 'd', budget: '100', location: 'Lahore', docId: 'task1' }
    });
    await setDoc(doc(db, 'tasks/task2'), {
      taskId: 'task2', ownerId: 'client1', kind: 'client', title: 'Legacy open', status: 'Open',
      createdAt: 1, updatedAt: 1,
      data: { title: 'Legacy open', taskId: 'task2', ownerId: 'client1', status: 'Open' }
    });
  });
  const owner = authed('client1');

  // Legitimate content update allowed in Pending Admin Approval.
  await assertSucceeds(updateDoc(doc(owner, 'tasks/task1'), {
    title: 'New', description: 'updated', updatedAt: 2,
    data: { title: 'New', category: 'Cleaning', description: 'updated', budget: '100', location: 'Lahore', docId: 'task1' }
  }));

  // Protected nested workflow keys cannot be changed.
  await assertFails(updateDoc(doc(owner, 'tasks/task1'), {
    updatedAt: 3,
    data: { title: 'New', category: 'Cleaning', description: 'updated', budget: '100', location: 'Lahore', docId: 'task1', status: 'Open' }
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

  // Open task can be edited directly by owner in the no-admin-approval workflow; status must remain Open.
  await assertSucceeds(updateDoc(doc(owner, 'tasks/task2'), {
    title: 'Legacy updated', updatedAt: 4,
    data: { title: 'Legacy updated', taskId: 'task2', ownerId: 'client1', status: 'Open' }
  }));
  // Owner still cannot change status/assignment while editing an Open task.
  await assertFails(updateDoc(doc(owner, 'tasks/task2'), {
    status: 'Assigned', updatedAt: 5,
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
    ownerId: 'client1', taskId: 'good_nested1', title: 'Good', status: 'Open', kind: 'client', approvalStatus: 'not_required',
    data: { title: 'Good', category: 'Cleaning', description: 'ok', budget: '100', location: 'Lahore', docId: 'good_nested1', taskId: 'good_nested1', ownerId: 'client1' }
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

test('Phase4.1: client cannot create task with approval metadata or non-client kind', async () => {
  const owner = authed('client1');
  await assertFails(setDoc(doc(owner, 'tasks/meta1'), { ownerId: 'client1', title: 'x', status: 'Open', kind: 'client', approvalStatus: 'approved' }));
  await assertFails(setDoc(doc(owner, 'tasks/meta2'), { ownerId: 'client1', title: 'x', status: 'Open', kind: 'client', reviewedBy: 'admin1' }));
  await assertFails(setDoc(doc(owner, 'tasks/meta3'), { ownerId: 'client1', title: 'x', status: 'Open', kind: 'client', taskApprovalReason: 'ok' }));
  await assertFails(setDoc(doc(owner, 'tasks/meta4'), { ownerId: 'client1', title: 'x', status: 'Open', kind: 'client', approvedAt: 1 }));
  await assertFails(setDoc(doc(owner, 'tasks/meta5'), { ownerId: 'client1', title: 'x', status: 'Open', kind: 'client', rejectedAt: 1 }));
  await assertFails(setDoc(doc(owner, 'tasks/meta6'), { ownerId: 'client1', title: 'x', status: 'Open', kind: 'open' }));
  await assertSucceeds(setDoc(doc(owner, 'tasks/meta_ok'), { ownerId: 'client1', taskId: 'meta_ok', title: 'x', status: 'Open', kind: 'client' }));
});

test('Phase4.1: owner cannot modify approvalStatus/reviewedBy/timestamps/rejection reason on existing task', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'tasks/pending1'), { taskId: 'pending1', ownerId: 'client1', kind: 'client', title: 'P', status: 'Pending Admin Approval', createdAt: 1, updatedAt: 1, data: { title: 'P' } });
    await setDoc(doc(db, 'tasks/rejected1'), { taskId: 'rejected1', ownerId: 'client1', kind: 'client', title: 'R', status: 'Rejected', approvalStatus: 'rejected', taskApprovalReason: 'bad', reviewedBy: 'admin1', reviewedAt: 1, createdAt: 1, updatedAt: 1, data: { title: 'R' } });
  });
  const owner = authed('client1');
  await assertFails(updateDoc(doc(owner, 'tasks/pending1'), { approvalStatus: 'approved', updatedAt: 2 }));
  await assertFails(updateDoc(doc(owner, 'tasks/pending1'), { reviewedBy: 'admin1', updatedAt: 2 }));
  await assertFails(updateDoc(doc(owner, 'tasks/pending1'), { reviewedAt: 2, updatedAt: 2 }));
  await assertFails(updateDoc(doc(owner, 'tasks/pending1'), { approvedAt: 2, updatedAt: 2 }));
  await assertFails(updateDoc(doc(owner, 'tasks/pending1'), { taskApprovalReason: 'self', updatedAt: 2 }));
  await assertFails(updateDoc(doc(owner, 'tasks/rejected1'), { taskApprovalReason: 'changed', updatedAt: 2 }));
  await assertFails(updateDoc(doc(owner, 'tasks/rejected1'), { reviewedBy: 'me', updatedAt: 2 }));
});

test('Phase4.1: worker/other client cannot approve task or create arbitrary open mirror; owner cannot delete task directly', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'tasks/taskA'), { taskId: 'taskA', ownerId: 'client1', kind: 'client', title: 'A', status: 'Pending Admin Approval', createdAt: 1, updatedAt: 1, data: { title: 'A' } });
    await setDoc(doc(db, 'tasks/taskA_open'), { taskId: 'taskA', ownerId: 'client1', kind: 'open', title: 'A', status: 'Open', createdAt: 1, updatedAt: 1, data: { title: 'A', status: 'Open' } });
  });
  const worker = authed('worker1');
  const otherClient = authed('client2');
  const owner = authed('client1');
  // Worker cannot approve/update task status.
  await assertFails(updateDoc(doc(worker, 'tasks/taskA'), { status: 'Open', approvalStatus: 'approved', updatedAt: 2 }));
  // Worker cannot create an open mirror for someone else's task (arbitrary/mismatched owner).
  await assertFails(setDoc(doc(worker, 'tasks/taskA_open2'), { taskId: 'taskA', ownerId: 'client1', kind: 'open', title: 'A', status: 'Open', data: { title: 'A', taskId: 'taskA', ownerId: 'client1' } }));
  // Other client cannot create open mirror for someone else.
  await assertFails(setDoc(doc(otherClient, 'tasks/taskA_open2'), { taskId: 'taskA', ownerId: 'client1', kind: 'open', title: 'A', status: 'Open', data: { title: 'A' } }));
  // Owner cannot directly delete task/mirror (must use trusted cancel flow / admin).
  await assertFails(deleteDoc(doc(owner, 'tasks/taskA')));
  await assertFails(deleteDoc(doc(owner, 'tasks/taskA_open')));
  // Worker cannot delete mirror.
  await assertFails(deleteDoc(doc(worker, 'tasks/taskA_open')));
  // Admin can delete.
  const admin = authed('admin1', { admin: true });
  await assertSucceeds(deleteDoc(doc(admin, 'tasks/taskA_open')));
});

test('Phase4.1: task read visibility - owner sees own pending/rejected, approved worker sees only public open mirror, other client cannot read private task', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'tasks/pendingPriv'), { taskId: 'pendingPriv', ownerId: 'client1', kind: 'client', title: 'P', status: 'Pending Admin Approval', taskApprovalReason: null, createdAt: 1, updatedAt: 1, data: { title: 'P' } });
    await setDoc(doc(db, 'tasks/rejectedPriv'), { taskId: 'rejectedPriv', ownerId: 'client1', kind: 'client', title: 'R', status: 'Rejected', taskApprovalReason: 'Missing details', createdAt: 1, updatedAt: 1, data: { title: 'R' } });
    await setDoc(doc(db, 'tasks/openOrig'), { taskId: 'openOrig', ownerId: 'client1', kind: 'client', title: 'O', status: 'Open', createdAt: 1, updatedAt: 1, data: { title: 'O' } });
    await setDoc(doc(db, 'tasks/openOrig_open'), { taskId: 'openOrig', ownerId: 'client1', kind: 'open', title: 'O', status: 'Open', createdAt: 1, updatedAt: 1, data: { title: 'O', status: 'Open' } });
  });
  const owner = authed('client1');
  const otherClient = authed('client2');
  const approvedWorker = authed('worker1', { workerApproved: true });
  const unapprovedWorker = authed('worker2');
  // Owner can read own pending/rejected (and sees rejection reason).
  await assertSucceeds(getDoc(doc(owner, 'tasks/pendingPriv')));
  await assertSucceeds(getDoc(doc(owner, 'tasks/rejectedPriv')));
  await assertSucceeds(getDoc(doc(owner, 'tasks/openOrig')));
  // Other client cannot read private owner tasks.
  await assertFails(getDoc(doc(otherClient, 'tasks/pendingPriv')));
  await assertFails(getDoc(doc(otherClient, 'tasks/rejectedPriv')));
  await assertFails(getDoc(doc(otherClient, 'tasks/openOrig')));
  // Approved worker can read only public open mirror, not pending/rejected/private original.
  await assertSucceeds(getDoc(doc(approvedWorker, 'tasks/openOrig_open')));
  await assertFails(getDoc(doc(approvedWorker, 'tasks/pendingPriv')));
  await assertFails(getDoc(doc(approvedWorker, 'tasks/rejectedPriv')));
  await assertFails(getDoc(doc(approvedWorker, 'tasks/openOrig')));
  // Unapproved worker cannot read open mirror (must be admin-approved worker).
  await assertFails(getDoc(doc(unapprovedWorker, 'tasks/openOrig_open')));
});

test('Phase4.1: unauthorized mirror modifications are rejected', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'tasks/m1_open'), { taskId: 'm1', ownerId: 'client1', kind: 'open', title: 'Mirror', status: 'Open', createdAt: 1, updatedAt: 1, data: { title: 'Mirror', status: 'Open' } });
  });
  const owner = authed('client1');
  const worker = authed('worker1');
  const other = authed('client2');
  await assertFails(updateDoc(doc(owner, 'tasks/m1_open'), { status: 'Cancelled', updatedAt: 2 }));
  await assertFails(updateDoc(doc(worker, 'tasks/m1_open'), { title: 'hijack', updatedAt: 2 }));
  await assertFails(updateDoc(doc(other, 'tasks/m1_open'), { status: 'Open', updatedAt: 2 }));
  await assertFails(setDoc(doc(worker, 'tasks/m2_open'), { taskId: 'm2', ownerId: 'client1', kind: 'open', title: 'x', status: 'Open' }));
});


test('Phase4.4: valid participant can create direct chat and read own conversation', async () => {
  const db = authed('client1');
  await assertSucceeds(setDoc(doc(db, 'chats/chat_cw_1'), {
    participants: ['client1', 'worker1'],
    participantIds: ['client1', 'worker1'],
    chatType: 'direct',
    lastMessage: 'Hello',
    lastSenderId: 'client1',
    lastMessageAt: 1000,
    updatedAt: 1000,
    unreadBy: { client1: 0, worker1: 1 },
    createdAt: 1000,
  }));
  await assertSucceeds(getDoc(doc(db, 'chats/chat_cw_1')));
  await assertFails(getDoc(doc(authed('other1'), 'chats/chat_cw_1')));
});

test('Phase4.4: chat create rejects spoofed sender/invalid metadata', async () => {
  const db = authed('client1');
  await assertFails(setDoc(doc(db, 'chats/badmeta1'), {
    participants: ['client1', 'worker1'], participantIds: ['client1', 'worker1'], chatType: 'direct',
    lastMessage: 'Hi', lastSenderId: 'worker1', lastMessageAt: 1, updatedAt: 1, unreadBy: { client1: 0, worker1: 1 }
  }));
  await assertFails(setDoc(doc(db, 'chats/badmeta2'), {
    participants: ['client1', 'worker1'], participantIds: ['client1', 'worker1'], chatType: 'direct',
    lastMessage: '', lastSenderId: 'client1', lastMessageAt: 1, updatedAt: 1, unreadBy: { client1: 0, worker1: 1 }
  }));
  await assertFails(setDoc(doc(db, 'chats/badmeta3'), {
    participants: ['client1', 'worker1'], participantIds: ['client1', 'worker1'], chatType: 'direct',
    lastMessage: 'Hi', lastSenderId: 'client1', lastMessageAt: 1, updatedAt: 1, unreadBy: { client1: 1, worker1: 1 }
  }));
});

test('Phase4.4: participant can send valid message; empty/whitespace and invalid shape rejected', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'chats/chat_msg_1'), {
      participants: ['client1', 'worker1'], participantIds: ['client1', 'worker1'], chatType: 'direct',
      lastMessage: 'Hello', lastSenderId: 'client1', lastMessageAt: 1, updatedAt: 1, unreadBy: { client1: 0, worker1: 1 }
    });
  });
  const clientDb = authed('client1');
  await assertSucceeds(setDoc(doc(clientDb, 'chats/chat_msg_1/messages/m_ok'), { senderId: 'client1', text: 'Hello', data: { text: 'Hello' }, createdAt: 2, type: 'text' }));
  await assertFails(setDoc(doc(clientDb, 'chats/chat_msg_1/messages/m_empty'), { senderId: 'client1', text: '', createdAt: 2, type: 'text' }));
  await assertFails(setDoc(doc(clientDb, 'chats/chat_msg_1/messages/m_ws'), { senderId: 'client1', text: '   ', createdAt: 2, type: 'text' }));
  await assertFails(setDoc(doc(clientDb, 'chats/chat_msg_1/messages/m_bad'), { senderId: 'client1', text: 'x', createdAt: 2, type: 'text', extra: true }));
  await assertFails(setDoc(doc(clientDb, 'chats/chat_msg_1/messages/m_spoof'), { senderId: 'worker1', text: 'spoof', createdAt: 2, type: 'text' }));
});

test('Phase4.4: unrelated and unassigned users cannot read messages', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'chats/chat_priv_1'), {
      participants: ['client1', 'worker1'], participantIds: ['client1', 'worker1'], chatType: 'direct',
      lastMessage: 'Hello', lastSenderId: 'client1', lastMessageAt: 1, updatedAt: 1, unreadBy: { client1: 0, worker1: 1 }
    });
    await setDoc(doc(db, 'chats/chat_priv_1/messages/m1'), { senderId: 'client1', text: 'secret', data: { text: 'secret' }, createdAt: 1, type: 'text' });
  });
  await assertFails(getDoc(doc(authed('worker2'), 'chats/chat_priv_1')));
  await assertFails(getDoc(doc(authed('worker2'), 'chats/chat_priv_1/messages/m1')));
  await assertFails(getDoc(doc(authed('other1'), 'chats/chat_priv_1')));
  await assertFails(getDoc(doc(authed('other1'), 'chats/chat_priv_1/messages/m1')));
});

test('Phase4.4: mark-read update allowed only for own unread key; cannot alter other participant read state', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'chats/chat_read_1'), {
      participants: ['client1', 'worker1'], participantIds: ['client1', 'worker1'], chatType: 'direct',
      lastMessage: 'Hello', lastSenderId: 'client1', lastMessageAt: 1, updatedAt: 1, unreadBy: { client1: 0, worker1: 3 }
    });
  });
  const workerDb = authed('worker1');
  const clientDb = authed('client1');
  await assertSucceeds(updateDoc(doc(workerDb, 'chats/chat_read_1'), { 'unreadBy.worker1': 0 }));
  await assertFails(updateDoc(doc(workerDb, 'chats/chat_read_1'), { 'unreadBy.client1': 5 }));
  await assertFails(updateDoc(doc(clientDb, 'chats/chat_read_1'), { unreadBy: { client1: 0, worker1: 0 } }));
});

test('Phase4.4: message send chat update requires sender identity and preserves self unread zero', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'chats/chat_upd_1'), {
      participants: ['client1', 'worker1'], participantIds: ['client1', 'worker1'], chatType: 'direct',
      lastMessage: 'Hello', lastSenderId: 'client1', lastMessageAt: 1, updatedAt: 1, unreadBy: { client1: 0, worker1: 1 }
    });
  });
  const workerDb = authed('worker1');
  await assertSucceeds(updateDoc(doc(workerDb, 'chats/chat_upd_1'), {
    lastMessage: 'Reply', lastSenderId: 'worker1', lastMessageAt: 2, updatedAt: 2,
    unreadBy: { client1: 2, worker1: 0 }, participants: ['client1', 'worker1'], participantIds: ['client1', 'worker1'], chatType: 'direct',
  }));
  await assertFails(updateDoc(doc(workerDb, 'chats/chat_upd_1'), {
    lastMessage: 'Spoof', lastSenderId: 'client1', lastMessageAt: 3, updatedAt: 3, unreadBy: { client1: 3, worker1: 0 },
  }));
});

test('Phase4.4: cannot change chat participants or forge participantIds', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'chats/chat_part_1'), {
      participants: ['client1', 'worker1'], participantIds: ['client1', 'worker1'], chatType: 'direct',
      lastMessage: 'Hello', lastSenderId: 'client1', lastMessageAt: 1, updatedAt: 1, unreadBy: { client1: 0, worker1: 1 }
    });
  });
  const clientDb = authed('client1');
  await assertFails(updateDoc(doc(clientDb, 'chats/chat_part_1'), {
    lastMessage: 'x', lastSenderId: 'client1', lastMessageAt: 2, updatedAt: 2,
    unreadBy: { client1: 0, other1: 1 }, participants: ['client1', 'other1'], participantIds: ['client1', 'other1'], chatType: 'direct'
  }));
});
