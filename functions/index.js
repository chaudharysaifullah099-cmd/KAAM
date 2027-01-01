/**
 * KAAM Cloud Functions (security remediation scaffolding + trusted workflows).
 *
 * NOTE: Not deployed by this audit/remediation step.
 * Do not add secrets here. Use Firebase config/secret manager when implementing.
 */

const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { onDocumentCreated } = require('firebase-functions/v2/firestore');
const admin = require('firebase-admin');

admin.initializeApp();
const db = admin.firestore();

function maybeThrowTestFailPoint(name) {
  // Test-only seam. Never active in production deployments.
  const isEmulator = process.env.FUNCTIONS_EMULATOR === 'true';
  if (!isEmulator) return;
  const fp = String(process.env.KAAM_TEST_FAIL_POINT || '').trim();
  if (fp && fp === name) {
    throw new Error(`TEST_FAIL_POINT:${name}`);
  }
}

function envInt(name, fallback) {
  const n = Number(process.env[name]);
  return Number.isFinite(n) && n > 0 ? Math.floor(n) : fallback;
}
const RATE_LIMITS = Object.freeze({
  acceptOffer: { max: envInt('KAAM_RL_ACCEPT_OFFER_MAX', 20), windowMs: envInt('KAAM_RL_ACCEPT_OFFER_WINDOW_MS', 60_000) },
  submitOffer: { max: envInt('KAAM_RL_SUBMIT_OFFER_MAX', 60), windowMs: envInt('KAAM_RL_SUBMIT_OFFER_WINDOW_MS', 60_000) },
  requestWorkerVerification: { max: envInt('KAAM_RL_REQUEST_VERIFICATION_MAX', 5), windowMs: envInt('KAAM_RL_REQUEST_VERIFICATION_WINDOW_MS', 10 * 60_000) },
  setWorkerApproval: { max: envInt('KAAM_RL_SET_APPROVAL_MAX', 60), windowMs: envInt('KAAM_RL_SET_APPROVAL_WINDOW_MS', 60_000) },
  reconcileWorkerApproval: { max: envInt('KAAM_RL_RECONCILE_MAX', 60), windowMs: envInt('KAAM_RL_RECONCILE_WINDOW_MS', 60_000) },
  submitReview: { max: envInt('KAAM_RL_SUBMIT_REVIEW_MAX', 20), windowMs: envInt('KAAM_RL_SUBMIT_REVIEW_WINDOW_MS', 60_000) },
  withdrawOffer: { max: envInt('KAAM_RL_WITHDRAW_OFFER_MAX', 30), windowMs: envInt('KAAM_RL_WITHDRAW_OFFER_WINDOW_MS', 60_000) },
  cancelTask: { max: envInt('KAAM_RL_CANCEL_TASK_MAX', 20), windowMs: envInt('KAAM_RL_CANCEL_TASK_WINDOW_MS', 60_000) },
  reopenTask: { max: envInt('KAAM_RL_REOPEN_TASK_MAX', 20), windowMs: envInt('KAAM_RL_REOPEN_TASK_WINDOW_MS', 60_000) },
  editTask: { max: envInt('KAAM_RL_EDIT_TASK_MAX', 30), windowMs: envInt('KAAM_RL_EDIT_TASK_WINDOW_MS', 60_000) },
  createReport: { max: envInt('KAAM_RL_CREATE_REPORT_MAX', 10), windowMs: envInt('KAAM_RL_CREATE_REPORT_WINDOW_MS', 10 * 60_000) },
  startJob: { max: envInt('KAAM_RL_START_JOB_MAX', 30), windowMs: envInt('KAAM_RL_START_JOB_WINDOW_MS', 60_000) },
  requestJobCompletion: { max: envInt('KAAM_RL_REQUEST_JOB_COMPLETION_MAX', 30), windowMs: envInt('KAAM_RL_REQUEST_JOB_COMPLETION_WINDOW_MS', 60_000) },
  confirmJobCompletion: { max: envInt('KAAM_RL_CONFIRM_JOB_COMPLETION_MAX', 30), windowMs: envInt('KAAM_RL_CONFIRM_JOB_COMPLETION_WINDOW_MS', 60_000) },
  updateJobTracking: { max: envInt('KAAM_RL_UPDATE_JOB_TRACKING_MAX', 60), windowMs: envInt('KAAM_RL_UPDATE_JOB_TRACKING_WINDOW_MS', 60_000) },
  initiatePayment: { max: envInt('KAAM_RL_INITIATE_PAYMENT_MAX', 20), windowMs: envInt('KAAM_RL_INITIATE_PAYMENT_WINDOW_MS', 10 * 60_000) },
  requestRefund: { max: envInt('KAAM_RL_REQUEST_REFUND_MAX', 10), windowMs: envInt('KAAM_RL_REQUEST_REFUND_WINDOW_MS', 10 * 60_000) },
  adminResolveRefund: { max: envInt('KAAM_RL_ADMIN_RESOLVE_REFUND_MAX', 60), windowMs: envInt('KAAM_RL_ADMIN_RESOLVE_REFUND_WINDOW_MS', 60_000) },
  requestWithdrawal: { max: envInt('KAAM_RL_REQUEST_WITHDRAWAL_MAX', 10), windowMs: envInt('KAAM_RL_REQUEST_WITHDRAWAL_WINDOW_MS', 10 * 60_000) },
  adminResolveWithdrawal: { max: envInt('KAAM_RL_ADMIN_RESOLVE_WITHDRAWAL_MAX', 60), windowMs: envInt('KAAM_RL_ADMIN_RESOLVE_WITHDRAWAL_WINDOW_MS', 60_000) },
  updateReportStatus: { max: envInt('KAAM_RL_UPDATE_REPORT_STATUS_MAX', 60), windowMs: envInt('KAAM_RL_UPDATE_REPORT_STATUS_WINDOW_MS', 60_000) },
  adminSetAccountStatus: { max: envInt('KAAM_RL_ADMIN_ACCOUNT_STATUS_MAX', 60), windowMs: envInt('KAAM_RL_ADMIN_ACCOUNT_STATUS_WINDOW_MS', 60_000) },
  adminDeleteContent: { max: envInt('KAAM_RL_ADMIN_DELETE_MAX', 60), windowMs: envInt('KAAM_RL_ADMIN_DELETE_WINDOW_MS', 60_000) },
  createDispute: { max: envInt('KAAM_RL_CREATE_DISPUTE_MAX', 20), windowMs: envInt('KAAM_RL_CREATE_DISPUTE_WINDOW_MS', 10 * 60_000) },
  updateDisputeStatus: { max: envInt('KAAM_RL_UPDATE_DISPUTE_STATUS_MAX', 60), windowMs: envInt('KAAM_RL_UPDATE_DISPUTE_STATUS_WINDOW_MS', 60_000) },
  adminSetWorkerVerificationNote: { max: envInt('KAAM_RL_ADMIN_VERIF_NOTE_MAX', 60), windowMs: envInt('KAAM_RL_ADMIN_VERIF_NOTE_WINDOW_MS', 60_000) },
  adminReviewTask: { max: envInt('KAAM_RL_ADMIN_REVIEW_TASK_MAX', 60), windowMs: envInt('KAAM_RL_ADMIN_REVIEW_TASK_WINDOW_MS', 60_000) },
});

async function enforceRateLimit(uid, action) {
  const cfg = RATE_LIMITS[action];
  if (!cfg) return;
  const now = Date.now();
  const windowStart = Math.floor(now / cfg.windowMs) * cfg.windowMs;
  const ref = db.collection('rate_limits').doc(`${uid}_${action}_${windowStart}`);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const count = snap.exists ? Number((snap.data() || {}).count || 0) : 0;
    if (count >= cfg.max) {
      throw new HttpsError('resource-exhausted', `Rate limit exceeded for ${action}. Please try again later.`);
    }
    tx.set(ref, {
      uid,
      action,
      windowStart,
      windowMs: cfg.windowMs,
      count: count + 1,
      updatedAt: now,
      expiresAt: windowStart + (cfg.windowMs * 2),
    }, { merge: true });
  });
}

function requireAuth(request) {
  const uid = request.auth && request.auth.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Authentication required.');
  return uid;
}

function asTrimmedString(value, max = 500) {
  if (typeof value !== 'string') return '';
  const trimmed = value.trim();
  return trimmed.length > max ? trimmed.slice(0, max) : trimmed;
}

function parseAmount(value) {
  const raw = typeof value === 'number' ? String(value) : String(value || '');
  const cleaned = raw.replace(/,/g, '').trim();
  if (!/^\d+(\.\d{1,2})?$/.test(cleaned)) return null;
  const num = Number(cleaned);
  if (!Number.isFinite(num) || num <= 0 || num > 100000000) return null;
  return { num, normalized: cleaned };
}

function isTaskOpenStatus(status) {
  const s = String(status || 'Open').trim().toLowerCase();
  return s === 'open';
}

async function getTrustedUserRole(uid) {
  const snap = await db.collection('users').doc(uid).get();
  if (!snap.exists) return { exists: false, role: '', data: {} };
  const data = snap.data() || {};
  return { exists: true, role: String(data.role || '').trim().toLowerCase(), data };
}

function assertCanSubmitOfferRole(roleInfo, authToken) {
  // Trusted role source: Firestore users/{uid}.role. Phase 2.9 closes the
  // missing-role compatibility bypass: only explicit worker role is accepted.
  // Admin custom-claim holders are not treated as workers for marketplace actions.
  if (authToken && authToken.admin === true) {
    throw new HttpsError('permission-denied', 'Admin accounts cannot submit worker offers.');
  }
  const role = roleInfo.role;
  if (role !== 'worker') {
    throw new HttpsError(
      'permission-denied',
      'Only verified worker accounts can submit offers. Please select/confirm a worker account role.',
    );
  }
  if (!roleInfo.exists) {
    throw new HttpsError('failed-precondition', 'User profile not found.');
  }
}

function deterministicOfferId(taskId, workerId) {
  return `offer_${taskId}_${workerId}`;
}

exports.acceptOffer = onCall(async (request) => {
  const uid = requireAuth(request);
  await enforceRateLimit(uid, 'acceptOffer');
  const offerId = String((request.data && request.data.offerId) || '').trim();
  if (!offerId) throw new HttpsError('invalid-argument', 'offerId is required.');

  const offerRef = db.collection('offers').doc(offerId);

  // Pre-read (non-transactional) to discover related refs. All authoritative
  // checks are re-done inside the transaction using tx.get() before any writes.
  const offerSnap = await offerRef.get();
  if (!offerSnap.exists) throw new HttpsError('not-found', 'Offer not found.');
  const offer = offerSnap.data() || {};
  const taskOwnerId = String(offer.taskOwnerId || '');
  const workerId = String(offer.workerId || '');
  const taskId = String(offer.taskId || '');
  const taskTitle = String(offer.taskTitle || '');
  const workerName = String(offer.workerName || 'Worker');
  const price = String(offer.price || '0');
  const status = String(offer.status || 'Pending');

  if (taskOwnerId !== uid) throw new HttpsError('permission-denied', 'You do not own this task.');
  if (status !== 'Pending') throw new HttpsError('failed-precondition', 'Offer is no longer pending.');
  if (!workerId || !taskTitle) throw new HttpsError('failed-precondition', 'Offer data is incomplete.');

  // Discover task refs (prefer taskId; fallback to legacy title-owned docs).
  let taskRefs = [];
  if (taskId) {
    const byField = await db.collection('tasks').where('taskId', '==', taskId).get();
    taskRefs = byField.docs.map((d) => d.ref);
    if (taskRefs.length === 0) {
      taskRefs = [db.collection('tasks').doc(taskId), db.collection('tasks').doc(`${taskId}_open`)];
    }
  } else {
    const legacy = await db.collection('tasks').where('title', '==', taskTitle).get();
    taskRefs = legacy.docs
      .filter((d) => String((d.data() || {}).ownerId || '') === uid)
      .map((d) => d.ref);
  }
  // Deduplicate refs.
  const seen = new Set();
  taskRefs = taskRefs.filter((r) => { if (seen.has(r.path)) return false; seen.add(r.path); return true; });
  if (taskRefs.length === 0) throw new HttpsError('not-found', 'Task not found.');

  const result = await db.runTransaction(async (tx) => {
    // ---- READS (all before any write) ----
    const freshOfferSnap = await tx.get(offerRef);
    if (!freshOfferSnap.exists) throw new HttpsError('not-found', 'Offer not found.');
    const freshOffer = freshOfferSnap.data() || {};
    const freshTaskOwnerId = String(freshOffer.taskOwnerId || '');
    const freshWorkerId = String(freshOffer.workerId || '');
    const freshTaskId = String(freshOffer.taskId || taskId || '');
    const freshTaskTitle = String(freshOffer.taskTitle || taskTitle || '');
    const freshWorkerName = String(freshOffer.workerName || workerName || 'Worker');
    const freshPrice = String(freshOffer.price || price || '0');
    const freshStatus = String(freshOffer.status || 'Pending');

    if (freshTaskOwnerId !== uid) throw new HttpsError('permission-denied', 'You do not own this task.');
    if (freshStatus !== 'Pending') throw new HttpsError('failed-precondition', 'Offer is no longer pending.');
    if (!freshWorkerId || !freshTaskTitle) throw new HttpsError('failed-precondition', 'Offer data is incomplete.');

    const freshTaskSnaps = [];
    for (const ref of taskRefs) freshTaskSnaps.push(await tx.get(ref));
    const existingTaskSnaps = freshTaskSnaps.filter((s) => s.exists);
    if (existingTaskSnaps.length === 0) throw new HttpsError('not-found', 'Task not found.');

    // Require canonical client task as authoritative source (never trust mirror-only/stale state).
    const freshClientTask = existingTaskSnaps.find((d) => String((d.data() || {}).kind || '') === 'client');
    if (!freshClientTask) throw new HttpsError('failed-precondition', 'Task is not available for acceptance.');
    const freshTaskData = freshClientTask.data() || {};
    if (String(freshTaskData.ownerId || '') !== uid) throw new HttpsError('permission-denied', 'You do not own this task.');
    if (String(freshTaskData.status || 'Open') !== 'Open') throw new HttpsError('failed-precondition', 'Task is not open for acceptance.');
    if (String(freshTaskData.acceptedOfferId || '') || String(freshTaskData.acceptedWorkerId || '') || String(freshTaskData.assignedWorkerId || '')) {
      throw new HttpsError('failed-precondition', 'Task is not open for acceptance.');
    }

    const resolvedTaskId = freshTaskId || String(freshTaskData.taskId || freshClientTask.id);
    const jobId = `job_${resolvedTaskId}`;
    const jobRef = db.collection('jobs').doc(jobId);
    const notificationId = `offer_accept_${offerId}_${freshWorkerId}`;
    const notificationRef = db.collection('notifications').doc(freshWorkerId).collection('items').doc(notificationId);

    const existingJob = await tx.get(jobRef);
    if (existingJob.exists) throw new HttpsError('already-exists', 'A job has already been created for this task.');

    // Verify worker eligibility server-side (fail closed). Never trust client-supplied worker identity.
    const workerRef = db.collection('users').doc(freshWorkerId);
    const workerSnap = await tx.get(workerRef);
    if (!workerSnap.exists) throw new HttpsError('failed-precondition', 'Worker profile not found.');
    const workerData = workerSnap.data() || {};
    const workerRole = String(workerData.role || '').trim().toLowerCase();
    if (workerRole !== 'worker') throw new HttpsError('failed-precondition', 'Offer worker is not eligible.');
    const accountStatus = String(workerData.accountStatus || 'active').trim().toLowerCase();
    if (['suspended', 'deleted', 'blocked', 'inactive', 'disabled'].includes(accountStatus)) {
      throw new HttpsError('failed-precondition', 'Worker account is not active.');
    }
    const approvalStatus = String(workerData.workerApprovalStatus || workerData.verificationStatus || '').trim().toLowerCase();
    const reconcileRequired = workerData.workerApprovalReconcileRequired === true;
    const workerApprovedFlag = workerData.workerApproved === true;
    const canAcceptTasks = workerData.canAcceptTasks;
    const isApprovedStatus = approvalStatus === 'approved' || approvalStatus === 'verified';
    if (reconcileRequired) {
      throw new HttpsError('failed-precondition', 'Worker is not approved to accept tasks.');
    }
    if (canAcceptTasks === false) {
      throw new HttpsError('failed-precondition', 'Worker is not approved to accept tasks.');
    }
    // Require trusted approved status; fail closed for pending/unverified/rejected/missing.
    if (!isApprovedStatus) {
      throw new HttpsError('failed-precondition', 'Worker is not approved to accept tasks.');
    }
    // If explicit approval flag exists, it must not contradict approved status.
    if (workerData.workerApproved === false) {
      throw new HttpsError('failed-precondition', 'Worker is not approved to accept tasks.');
    }
    // Keep compatibility with existing trusted records that carry status+canAcceptTasks true.
    if (canAcceptTasks !== true && workerApprovedFlag !== true && !isApprovedStatus) {
      throw new HttpsError('failed-precondition', 'Worker is not approved to accept tasks.');
    }

    // Transactional competing-offer discovery: avoids TOCTOU where a new offer is
    // created after a pre-transaction query but before the transaction writes.
    const competingQuery = resolvedTaskId
      ? db.collection('offers').where('taskOwnerId', '==', uid).where('taskId', '==', resolvedTaskId)
      : db.collection('offers').where('taskOwnerId', '==', uid).where('taskTitle', '==', freshTaskTitle);
    const competingSnap = await tx.get(competingQuery);
    const competingSnaps = competingSnap.docs.filter((d) => d.ref.path !== offerRef.path);

    // ---- WRITES (after all reads) ----
    maybeThrowTestFailPoint('after_accept_offer_reads_before_writes');
    const now = Date.now();

    tx.update(offerRef, { status: 'Accepted', acceptedAt: now, updatedAt: now });

    for (const snap of competingSnaps) {
      if (!snap.exists) continue;
      const fd = snap.data() || {};
      // Safety: only reject offers for same owner+task relationship and still pending.
      const sameTask = resolvedTaskId ? String(fd.taskId || '') === resolvedTaskId : String(fd.taskTitle || '') === freshTaskTitle;
      if (String(fd.taskOwnerId || '') === uid && sameTask && String(fd.status || 'Pending') === 'Pending') {
        tx.update(snap.ref, { status: 'Rejected', rejectedAt: now, updatedAt: now });
      }
    }

    for (const d of existingTaskSnaps) {
      const data = d.data() || {};
      if (String(data.ownerId || '') !== uid) continue; // never mutate unrelated owner's task doc
      const kind = String(data.kind || '');
      if (kind === 'client') {
        tx.update(d.ref, {
          status: 'In Progress',
          title: freshTaskTitle,
          taskId: resolvedTaskId,
          acceptedOfferId: offerId,
          acceptedWorkerId: freshWorkerId,
          acceptedWorkerName: freshWorkerName,
          'data.status': 'In Progress',
          'data.info': `Rs. ${freshPrice} - Hired: ${freshWorkerName}`,
          'data.action': 'Open Chat',
          'data.worker': freshWorkerName,
          'data.workerId': freshWorkerId,
          'data.taskId': resolvedTaskId,
          updatedAt: now,
        });
      } else if (kind === 'open') {
        tx.update(d.ref, { status: 'In Progress', taskId: resolvedTaskId, title: freshTaskTitle, 'data.status': 'In Progress', 'data.taskId': resolvedTaskId, updatedAt: now });
      } else {
        tx.update(d.ref, { status: 'In Progress', taskId: resolvedTaskId, updatedAt: now });
      }
    }

    tx.set(jobRef, {
      jobId, taskId: resolvedTaskId, offerId, ownerId: uid, clientId: uid, workerId: freshWorkerId, workerName: freshWorkerName,
      taskTitle: freshTaskTitle, title: freshTaskTitle, status: 'In Progress', amount: `Rs. ${freshPrice}`, price: freshPrice,
      createdAt: now, updatedAt: now,
      data: { title: freshTaskTitle, worker: freshWorkerName, status: 'In Progress', amount: `Rs. ${freshPrice}`, taskId: resolvedTaskId, offerId, clientId: uid, workerId: freshWorkerId, jobId }
    });

    tx.set(notificationRef, {
      data: { type: 'accepted', title: `Your offer for \"${freshTaskTitle}\" was accepted`, time: 'Just now', taskTitle: freshTaskTitle, taskId: resolvedTaskId, offerId, jobId, status: 'Accepted' },
      audience: 'worker', senderId: uid, recipientId: freshWorkerId, eventType: 'offer.accepted', eventKey: notificationId, createdAt: now, updatedAt: now,
    }, { merge: true });

    return { ok: true, jobId, taskId: resolvedTaskId, workerId: freshWorkerId, workerName: freshWorkerName, taskTitle: freshTaskTitle, price: freshPrice };
  });

  return result;
});

exports.submitOffer = onCall(async (request) => {
  const uid = requireAuth(request);
  await enforceRateLimit(uid, 'submitOffer');
  const data = request.data || {};

  const taskId = asTrimmedString(data.taskId, 120);
  const workerName = asTrimmedString(data.workerName, 80) || 'Worker';
  const message = asTrimmedString(data.message, 1000);
  const amount = parseAmount(data.price ?? data.amount);

  if (!taskId) throw new HttpsError('invalid-argument', 'taskId is required.');
  if (!amount) throw new HttpsError('invalid-argument', 'A valid offer amount is required.');
  if (!message || message.length < 10) {
    throw new HttpsError('invalid-argument', 'Offer message must be at least 10 characters.');
  }

  // Trusted role + admin-approval validation.
  const roleInfo = await getTrustedUserRole(uid);
  assertApprovedWorkerForOffer(roleInfo, request.auth && request.auth.token, roleInfo.data);

  // Read task (authoritative). Prefer canonical task doc; fall back to _open.
  let taskSnap = await db.collection('tasks').doc(taskId).get();
  let taskData = taskSnap.exists ? (taskSnap.data() || {}) : null;
  if (!taskSnap.exists || String(taskData?.kind || '') === 'open') {
    // Try to find canonical client task by taskId field.
    const byField = await db.collection('tasks').where('taskId', '==', taskId).where('kind', '==', 'client').limit(1).get();
    if (!byField.empty) {
      taskSnap = byField.docs[0];
      taskData = taskSnap.data() || {};
    } else if (!taskSnap.exists) {
      // try open doc to recover owner/title but require canonical data later
      const openSnap = await db.collection('tasks').doc(`${taskId}_open`).get();
      if (openSnap.exists) {
        taskSnap = openSnap;
        taskData = openSnap.data() || {};
      }
    }
  }
  if (!taskSnap.exists || !taskData) throw new HttpsError('not-found', 'Task not found.');

  const taskOwnerId = String(taskData.ownerId || '');
  const taskTitle = asTrimmedString(String(taskData.title || (taskData.data && taskData.data.title) || ''), 200);
  const taskStatus = String(taskData.status || (taskData.data && taskData.data.status) || 'Open');

  if (!taskOwnerId) throw new HttpsError('failed-precondition', 'Task owner is missing.');
  if (!taskTitle) throw new HttpsError('failed-precondition', 'Task title is missing.');
  if (taskOwnerId === uid) throw new HttpsError('permission-denied', 'You cannot submit an offer on your own task.');
  if (!isTaskOpenStatus(taskStatus)) throw new HttpsError('failed-precondition', 'This task is not open for offers.');
  // Guard against already-assigned tasks.
  if (String(taskData.acceptedWorkerId || '') || String(taskData.acceptedOfferId || '') || String(taskData.assignedWorkerId || '')) {
    throw new HttpsError('failed-precondition', 'This task is already assigned.');
  }

  const offerId = deterministicOfferId(taskId, uid);
  const offerRef = db.collection('offers').doc(offerId);

  const result = await db.runTransaction(async (tx) => {
    // Re-read task and offer inside transaction for consistency.
    const freshTaskSnap = await tx.get(db.collection('tasks').doc(taskId));
    let freshTask = freshTaskSnap.exists ? (freshTaskSnap.data() || {}) : null;
    let freshTaskRefSnap = freshTaskSnap;
    if (!freshTaskSnap.exists || String(freshTask?.kind || '') === 'open') {
      // Use the discovered task ref from pre-read when canonical doc id differs.
      const altRef = db.collection('tasks').doc(taskSnap.id);
      const altSnap = await tx.get(altRef);
      if (altSnap.exists) {
        freshTaskRefSnap = altSnap;
        freshTask = altSnap.data() || {};
      }
    }
    if (!freshTaskRefSnap.exists || !freshTask) {
      throw new HttpsError('not-found', 'Task not found.');
    }

    const freshOwnerId = String(freshTask.ownerId || '');
    const freshTitle = asTrimmedString(String(freshTask.title || (freshTask.data && freshTask.data.title) || ''), 200);
    const freshStatus = String(freshTask.status || (freshTask.data && freshTask.data.status) || 'Open');
    if (!freshOwnerId) throw new HttpsError('failed-precondition', 'Task owner is missing.');
    if (freshOwnerId === uid) throw new HttpsError('permission-denied', 'You cannot submit an offer on your own task.');
    if (!isTaskOpenStatus(freshStatus)) throw new HttpsError('failed-precondition', 'This task is not open for offers.');
    if (String(freshTask.acceptedWorkerId || '') || String(freshTask.acceptedOfferId || '') || String(freshTask.assignedWorkerId || '')) {
      throw new HttpsError('failed-precondition', 'This task is already assigned.');
    }

    const existing = await tx.get(offerRef);
    if (existing.exists) {
      const existingData = existing.data() || {};
      const existingStatus = String(existingData.status || 'Pending').toLowerCase();
      // Idempotent-safe: if same worker already has an active/pending/accepted offer, reject duplicate.
      if (existingStatus === 'pending' || existingStatus === 'accepted') {
        throw new HttpsError('already-exists', 'You have already submitted an offer for this task.');
      }
      // If previously rejected/cancelled, allow a new submission by replacing with a pending offer.
      // Preserve deterministic ID and protect identity fields.
    }

    const now = Date.now();
    const offerDoc = {
      offerId,
      taskId,
      taskTitle: freshTitle || taskTitle,
      taskOwnerId: freshOwnerId,
      workerId: uid,
      workerName,
      price: amount.normalized,
      message,
      status: 'Pending',
      createdAt: existing.exists ? (existing.data().createdAt || now) : now,
      updatedAt: now,
      // server-owned metadata
      submittedBy: uid,
    };
    tx.set(offerRef, offerDoc, { merge: false });

    // Notify task owner about the new offer (deterministic ID prevents duplicates on retry).
    if (freshOwnerId && freshOwnerId !== uid) {
      const notifId = `offer_received_${offerId}`;
      tx.set(db.collection('notifications').doc(freshOwnerId).collection('items').doc(notifId), {
        type: 'offer_received',
        title: 'New offer received',
        body: `${workerName} sent an offer for "${offerDoc.taskTitle}".`,
        data: {
          type: 'offer_received',
          taskId,
          taskTitle: offerDoc.taskTitle,
          offerId,
          workerId: uid,
          workerName,
          amount: amount.normalized,
          status: 'Pending',
        },
        read: false,
        createdAt: now,
        updatedAt: now,
        recipientId: freshOwnerId,
        senderId: uid,
        eventType: 'offer.received',
        eventKey: notifId,
      }, { merge: false });
    }

    return {
      ok: true,
      offerId,
      taskId,
      taskTitle: offerDoc.taskTitle,
      taskOwnerId: freshOwnerId,
      workerId: uid,
      status: 'Pending',
    };
  });

  return result;
});

function isAdminToken(authToken) {
  return !!(authToken && authToken.admin === true);
}

function normalizeApprovalStatus(value) {
  const s = String(value || '').trim().toLowerCase();
  if (['approved', 'rejected', 'pending', 'not_requested', 'unverified'].includes(s)) return s;
  return '';
}

async function getUserDoc(uid) {
  const snap = await db.collection('users').doc(uid).get();
  return { snap, data: snap.exists ? (snap.data() || {}) : null };
}

function assertApprovedWorkerForOffer(roleInfo, authToken, userData) {
  if (isAdminToken(authToken)) {
    throw new HttpsError('permission-denied', 'Admin accounts cannot submit worker offers.');
  }
  const role = roleInfo.role;
  if (role !== 'worker') {
    throw new HttpsError('permission-denied', 'Only approved worker accounts can submit offers.');
  }
  if (!roleInfo.exists) {
    throw new HttpsError('failed-precondition', 'User profile not found.');
  }
  const accountStatus = String((userData && userData.accountStatus) || 'active').trim().toLowerCase();
  if (['suspended', 'deleted', 'blocked', 'inactive', 'disabled'].includes(accountStatus)) {
    throw new HttpsError('permission-denied', 'Worker account is not active.');
  }
  if (userData && userData.canAcceptTasks === false) {
    throw new HttpsError('permission-denied', 'Worker account is not approved by admin.');
  }
  const claimApproved = authToken && authToken.workerApproved === true;
  const trustedDocStatus = String((userData && userData.workerApprovalStatus) || '').trim().toLowerCase();
  const trustedDocApproved = trustedDocStatus === 'approved';
  const reconcileRequired = userData && userData.workerApprovalReconcileRequired === true;

  // Authorization invariant (fail closed): explicit Firestore approved state is required.
  // Custom claim alone NEVER grants access when Firestore is pending/missing/rejected/inconsistent.
  if (trustedDocStatus === 'rejected' || trustedDocStatus === 'pending' || trustedDocStatus === 'not_requested' || trustedDocStatus === '' || !trustedDocApproved) {
    throw new HttpsError('permission-denied', 'Worker account is not approved by admin.');
  }
  // Reconciliation-required is a mandatory deny barrier until admin/server reconciliation confirms consistency.
  if (reconcileRequired) {
    throw new HttpsError('permission-denied', 'Worker approval state requires reconciliation. Contact admin.');
  }
  // Claim/Firestore mismatch must be denied (missing/false claim cannot grant privileges).
  if (!claimApproved) {
    throw new HttpsError('permission-denied', 'Worker approval state is inconsistent. Please sign in again or contact admin.');
  }
  return { claimApproved, trustedDocApproved };
}

function approvalActionToStatus(action) {
  switch (action) {
    case 'approve': return 'approved';
    case 'reject': return 'rejected';
    case 'reset': return 'not_requested';
    default: return '';
  }
}

function isIdempotentApprovalNoop(currentStatus, action) {
  const cur = String(currentStatus || '').trim().toLowerCase() || 'not_requested';
  if (action === 'approve' && cur === 'approved') return true;
  if (action === 'reject' && cur === 'rejected') return true;
  if (action === 'reset' && (cur === 'not_requested' || cur === '')) return true;
  return false;
}

async function recordApprovalError(meta) {
  const now = Date.now();
  const id = `worker_approval_error_${String(meta.targetUserId || 'unknown')}_${now}`;
  await db.collection('admin_logs').doc(id).set({
    action: 'worker_approval_error',
    targetType: 'user',
    targetId: meta.targetUserId || null,
    actorUid: meta.actorUid || null,
    actorRole: 'admin',
    createdAtMs: now,
    meta: {
      ...meta,
      visibleToAdmin: true,
      requiresReconciliation: true,
    },
  }, { merge: false });
}

async function notifyUserVerificationStatus({ targetUserId, senderId, status, reason, eventType, title }) {
  const now = Date.now();
  const notificationId = `worker_approval_${targetUserId}_${status}`;
  const body = reason ? `Status: ${status}. Reason: ${reason}` : `Your worker verification status is now ${status}.`;
  await db.collection('notifications').doc(targetUserId).collection('items').doc(notificationId).set({
    type: 'verification',
    title,
    body,
    data: {
      type: 'verification',
      title,
      body,
      time: 'Just now',
      status,
      ...(reason ? { reason } : {}),
    },
    read: false,
    audience: 'worker',
    senderId,
    recipientId: targetUserId,
    eventType,
    eventKey: notificationId,
    createdAt: now,
    updatedAt: now,
  }, { merge: true });
}

exports.requestWorkerVerification = onCall(async (request) => {
  const uid = requireAuth(request);
  await enforceRateLimit(uid, 'requestWorkerVerification');
  if (isAdminToken(request.auth && request.auth.token)) {
    throw new HttpsError('permission-denied', 'Admin accounts cannot request worker verification.');
  }
  const roleInfo = await getTrustedUserRole(uid);
  if (!roleInfo.exists) throw new HttpsError('failed-precondition', 'User profile not found.');
  if (roleInfo.role !== 'worker') {
    throw new HttpsError('permission-denied', 'Only worker accounts can request worker verification.');
  }
  const now = Date.now();
  const userRef = db.collection('users').doc(uid);
  const result = await db.runTransaction(async (tx) => {
    const snap = await tx.get(userRef);
    if (!snap.exists) throw new HttpsError('failed-precondition', 'User profile not found.');
    const data = snap.data() || {};
    const role = String(data.role || '').trim().toLowerCase();
    if (role !== 'worker') throw new HttpsError('permission-denied', 'Only worker accounts can request worker verification.');
    const accountStatus = String(data.accountStatus || 'active').trim().toLowerCase();
    if (['suspended', 'deleted', 'blocked', 'inactive', 'disabled'].includes(accountStatus)) {
      throw new HttpsError('permission-denied', 'Suspended or inactive accounts cannot request worker verification.');
    }
    const current = String(data.workerApprovalStatus || '').trim().toLowerCase() || 'not_requested';
    if (current === 'approved') {
      return { ok: true, status: 'approved', message: 'Worker account is already approved.' };
    }
    if (current === 'pending') {
      return { ok: true, status: 'pending', message: 'Worker verification request is already pending.' };
    }
    // Reapplication after rejection is explicitly allowed; worker remains unprivileged until admin approval.
    tx.set(userRef, {
      workerApprovalStatus: 'pending',
      workerApprovalRequestedAt: now,
      workerApprovalUpdatedAt: now,
      verificationStatus: 'pending',
      updatedAt: now,
    }, { merge: true });
    tx.set(db.collection('admin_logs').doc(`worker_request_${uid}_${now}`), {
      action: 'worker_verification_requested',
      targetType: 'user',
      targetId: uid,
      actorUid: uid,
      actorRole: 'worker',
      createdAtMs: now,
      meta: { previousStatus: current, newStatus: 'pending' },
    }, { merge: false });
    return { ok: true, status: 'pending', message: 'Worker verification request submitted for admin review.' };
  });
  return result;
});

exports.setWorkerApproval = onCall(async (request) => {
  const adminUid = requireAuth(request);
  await enforceRateLimit(adminUid, 'setWorkerApproval');
  const token = request.auth && request.auth.token ? request.auth.token : {};
  if (!isAdminToken(token)) {
    throw new HttpsError('permission-denied', 'Admin access required.');
  }

  const data = request.data || {};
  const targetUserId = asTrimmedString(data.targetUserId, 128);
  const action = asTrimmedString(data.action, 20).toLowerCase();
  const reason = asTrimmedString(data.reason, 500);

  if (!targetUserId) throw new HttpsError('invalid-argument', 'targetUserId is required.');
  if (!['approve', 'reject', 'reset'].includes(action)) {
    throw new HttpsError('invalid-argument', 'action must be approve, reject, or reset.');
  }
  if (action === 'reject' && !reason) {
    throw new HttpsError('invalid-argument', 'A rejection reason is required.');
  }
  if (targetUserId === adminUid) {
    throw new HttpsError('failed-precondition', 'You cannot review your own account.');
  }

  const targetRef = db.collection('users').doc(targetUserId);
  const targetSnap = await targetRef.get();
  if (!targetSnap.exists) throw new HttpsError('not-found', 'Target user not found.');
  const target = targetSnap.data() || {};
  const targetRole = String(target.role || '').trim().toLowerCase();
  if (targetRole !== 'worker') {
    throw new HttpsError('failed-precondition', 'Target user is not a worker applicant/account.');
  }

  const currentStatus = String(target.workerApprovalStatus || '').trim().toLowerCase() || 'not_requested';
  const newStatus = approvalActionToStatus(action);
  if (!newStatus) throw new HttpsError('invalid-argument', 'Unsupported approval action.');
  const approved = action === 'approve';
  const shouldHaveWorkerClaim = approved === true;

  const currentReconcileRequired = target.workerApprovalReconcileRequired === true;
  if (isIdempotentApprovalNoop(currentStatus, action) && !currentReconcileRequired) {
    // Idempotent no-op: do not create duplicate audit records.
    return { ok: true, targetUserId, status: newStatus, workerApproved: approved, idempotent: true };
  }

  // Explicit state-machine policy:
  // - approve/reject allowed from pending, not_requested, rejected (admin override recorded), approved->rejected allowed via reject.
  // - reset allowed from approved/pending/rejected/not_requested to revoke privileges to not_requested.
  // - no transition to approved from self/client flows (callable is admin-only).
  // - reapplication after rejection is handled by requestWorkerVerification (rejected -> pending).
  const allowed = (
    (action === 'approve' && ['pending', 'not_requested', 'rejected'].includes(currentStatus)) ||
    (action === 'reject' && ['pending', 'approved', 'not_requested'].includes(currentStatus)) ||
    (action === 'reset' && ['approved', 'pending', 'rejected', 'not_requested'].includes(currentStatus))
  );
  if (!allowed) {
    throw new HttpsError('failed-precondition', `Invalid approval transition: ${currentStatus} -> ${newStatus}.`);
  }

  const now = Date.now();
  let userRecord;
  try {
    userRecord = await admin.auth().getUser(targetUserId);
  } catch (e) {
    if (e && e.code === 'auth/user-not-found') {
      throw new HttpsError('not-found', 'Target Firebase Auth account was not found. Cannot update worker approval.');
    }
    console.error('setWorkerApproval: failed to load target auth user', {
      targetUserId,
      actorUid: adminUid,
      code: e && e.code ? String(e.code) : null,
      message: e && e.message ? String(e.message) : String(e),
    });
    throw new HttpsError('internal', 'Failed to load target authentication record for worker approval.');
  }
  const existingClaims = (userRecord && userRecord.customClaims) ? userRecord.customClaims : {};
  if (existingClaims.admin === true) {
    throw new HttpsError('failed-precondition', 'Admin account cannot be modified as worker applicant.');
  }

  // Sequence chosen for fail-closed safety (Auth and Firestore are NOT atomic):
  // 1) Transaction: persist intended Firestore state + audit AND set workerApprovalReconcileRequired=true (deny barrier).
  // 2) Update Auth custom claim to match intended state.
  // 3) Verify claim + Firestore state, then clear reconcile barrier only if still consistent.
  // If any step fails, keep reconcileRequired=true so privileged access remains denied.
  const opId = `worker_approval_op_${targetUserId}_${now}_${Math.random().toString(36).slice(2, 10)}`;
  const logId = `worker_approval_${targetUserId}_${action}_${currentStatus}_${newStatus}_${now}`;
  let firestoreCommitted = false;
  try {
    await db.runTransaction(async (tx) => {
      const freshSnap = await tx.get(targetRef);
      if (!freshSnap.exists) throw new HttpsError('not-found', 'Target user not found.');
      const fresh = freshSnap.data() || {};
      const freshRole = String(fresh.role || '').trim().toLowerCase();
      if (freshRole !== 'worker') {
        throw new HttpsError('failed-precondition', 'Target user is not a worker applicant/account.');
      }
      const freshStatus = String(fresh.workerApprovalStatus || '').trim().toLowerCase() || 'not_requested';
      if (freshStatus !== currentStatus) {
        // State changed concurrently; require retry to keep transition explicit/idempotent.
        throw new HttpsError('aborted', `Approval state changed (${freshStatus}). Retry.`);
      }
      const freshOp = String(fresh.workerApprovalOpId || '');
      const freshReconcile = fresh.workerApprovalReconcileRequired === true;
      // If another operation is already in reconciliation-required state, allow explicit admin retry/reconcile
      // by taking ownership with a new opId; stale operations cannot clear the barrier because clear step checks opId.

      tx.set(targetRef, {
        workerApprovalStatus: newStatus,
        verificationStatus: newStatus, // UI compatibility
        workerApproved: shouldHaveWorkerClaim,
        workerApprovalUpdatedAt: now,
        workerApprovalReviewedAt: now,
        workerApprovalReviewedBy: adminUid,
        workerApprovalReason: reason || null,
        workerApprovalReconcileRequired: true, // mandatory deny barrier until claim+state verified
        workerApprovalOpId: opId,
        ...(approved ? { workerApprovedAt: now, workerRejectedAt: null } : {}),
        ...(action === 'reject' ? { workerRejectedAt: now } : {}),
        ...(action === 'reset' ? { workerRejectedAt: null } : {}),
        updatedAt: now,
      }, { merge: true });

      tx.set(db.collection('admin_logs').doc(logId), {
        action: action === 'approve' ? 'worker_approved' : (action === 'reject' ? 'worker_rejected' : 'worker_approval_reset'),
        targetType: 'user',
        targetId: targetUserId,
        actorUid: adminUid,
        actorRole: 'admin',
        createdAtMs: now,
        meta: {
          previousStatus: currentStatus,
          newStatus,
          reason: reason || null,
          claimWorkerApproved: shouldHaveWorkerClaim,
          transition: `${currentStatus}->${newStatus}`,
          opId,
          reconcileRequired: true,
        },
      }, { merge: false });
    });
    firestoreCommitted = true;

    const nextClaims = { ...existingClaims, workerApproved: shouldHaveWorkerClaim };
    if (existingClaims.admin === true) nextClaims.admin = true; // preserve (should not happen due to guard)
    maybeThrowTestFailPoint('before_claim_update');
    await admin.auth().setCustomUserClaims(targetUserId, nextClaims);

    // Verify resulting state before clearing deny barrier.
    const verifiedUser = await admin.auth().getUser(targetUserId);
    const verifiedClaims = verifiedUser.customClaims || {};
    const claimMatches = verifiedClaims.workerApproved === shouldHaveWorkerClaim;
    if (!claimMatches) {
      throw new Error('Post-claim verification failed: workerApproved claim mismatch.');
    }
    maybeThrowTestFailPoint('after_claim_before_clear');
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(targetRef);
      if (!snap.exists) throw new HttpsError('not-found', 'Target user not found.');
      const cur = snap.data() || {};
      const curStatus = String(cur.workerApprovalStatus || '').trim().toLowerCase() || 'not_requested';
      const curOp = String(cur.workerApprovalOpId || '');
      if (curOp !== opId) {
        throw new HttpsError('aborted', 'Worker approval state changed by another operation; reconciliation required.');
      }
      if (curStatus !== newStatus) {
        throw new HttpsError('aborted', 'Worker approval status changed before barrier clear; reconciliation required.');
      }
      tx.set(targetRef, {
        workerApprovalReconcileRequired: false,
        workerApprovalUpdatedAt: Date.now(),
        updatedAt: Date.now(),
      }, { merge: true });
      // Sync trusted verified badge flag to public workers/{uid} profile.
      tx.set(db.collection('workers').doc(targetUserId), {
        verified: shouldHaveWorkerClaim,
        workerApproved: shouldHaveWorkerClaim,
        workerApprovalStatus: newStatus,
        verificationStatus: newStatus,
        updatedAt: Date.now(),
      }, { merge: true });
    });
  } catch (e) {
    if (firestoreCommitted) {
      // Keep deny barrier enabled. Do NOT clear reconcileRequired on any failure.
      try {
        await recordApprovalError({
          targetUserId,
          actorUid: adminUid,
          action,
          previousStatus: currentStatus,
          intendedStatus: newStatus,
          firestoreCommitted: true,
          claimUpdateOrVerificationFailed: true,
          reconcileRequired: true,
          opId,
          originalError: String(e && e.message ? e.message : e),
        });
      } catch (_) {
        // Best effort only.
      }
      try {
        await db.collection('users').doc(targetUserId).set({
          workerApprovalReconcileRequired: true,
          workerApprovalUpdatedAt: Date.now(),
          workerApprovalOpId: opId,
          updatedAt: Date.now(),
        }, { merge: true });
      } catch (_) {
        // Best effort; barrier may already be true.
      }
      throw new HttpsError('aborted', 'Approval update incomplete; reconciliation required. Worker access remains denied until reconciled.');
    }
    throw e;
  }

  const title = action === 'approve'
    ? 'Your worker account was approved'
    : (action === 'reject' ? 'Your worker verification was rejected' : 'Your worker verification status was reset');
  const eventType = action === 'approve'
    ? 'worker.approved'
    : (action === 'reject' ? 'worker.rejected' : 'worker.reset');
  try {
    await notifyUserVerificationStatus({
      targetUserId,
      senderId: adminUid,
      status: newStatus,
      reason,
      eventType,
      title,
    });
  } catch (_) {
    // Notification failure does not grant privileges; audit already recorded.
  }

  return { ok: true, targetUserId, status: newStatus, workerApproved: shouldHaveWorkerClaim, previousStatus: currentStatus, idempotent: false };
});

exports.reconcileWorkerApproval = onCall(async (request) => {
  const adminUid = requireAuth(request);
  await enforceRateLimit(adminUid, 'reconcileWorkerApproval');
  const token = request.auth && request.auth.token ? request.auth.token : {};
  if (!isAdminToken(token)) {
    throw new HttpsError('permission-denied', 'Admin access required.');
  }
  const data = request.data || {};
  const targetUserId = asTrimmedString(data.targetUserId, 128);
  if (!targetUserId) throw new HttpsError('invalid-argument', 'targetUserId is required.');
  if (targetUserId === adminUid) {
    throw new HttpsError('failed-precondition', 'You cannot reconcile your own account.');
  }

  const targetRef = db.collection('users').doc(targetUserId);
  const targetSnap = await targetRef.get();
  if (!targetSnap.exists) throw new HttpsError('not-found', 'Target user not found.');
  const target = targetSnap.data() || {};
  const role = String(target.role || '').trim().toLowerCase();
  if (role !== 'worker') throw new HttpsError('failed-precondition', 'Target user is not a worker applicant/account.');

  const status = String(target.workerApprovalStatus || '').trim().toLowerCase() || 'not_requested';
  const shouldHaveWorkerClaim = status === 'approved';
  const reconcileRequired = target.workerApprovalReconcileRequired === true;
  const opId = String(target.workerApprovalOpId || '');

  let userRecord;
  try {
    userRecord = await admin.auth().getUser(targetUserId);
  } catch (e) {
    if (e && e.code === 'auth/user-not-found') {
      throw new HttpsError('not-found', 'Target Firebase Auth account was not found. Cannot reconcile worker approval.');
    }
    console.error('reconcileWorkerApproval: failed to load target auth user', {
      targetUserId,
      actorUid: adminUid,
      code: e && e.code ? String(e.code) : null,
      message: e && e.message ? String(e.message) : String(e),
    });
    throw new HttpsError('internal', 'Failed to load target authentication record for reconciliation.');
  }
  const existingClaims = (userRecord && userRecord.customClaims) ? userRecord.customClaims : {};
  if (existingClaims.admin === true) {
    throw new HttpsError('failed-precondition', 'Admin account cannot be modified as worker applicant.');
  }

  // Idempotent no-op: already consistent and no reconciliation barrier.
  const claimMatches = existingClaims.workerApproved === shouldHaveWorkerClaim;
  if (!reconcileRequired && claimMatches) {
    return { ok: true, targetUserId, status, workerApproved: shouldHaveWorkerClaim, reconciled: true, idempotent: true };
  }

  const nextClaims = { ...existingClaims, workerApproved: shouldHaveWorkerClaim };
  await admin.auth().setCustomUserClaims(targetUserId, nextClaims);

  // Verify claim actually applied before clearing deny barrier.
  let verifiedUser;
  try {
    verifiedUser = await admin.auth().getUser(targetUserId);
  } catch (e) {
    console.error('reconcileWorkerApproval: failed to verify target auth user after claim update', {
      targetUserId,
      actorUid: adminUid,
      code: e && e.code ? String(e.code) : null,
      message: e && e.message ? String(e.message) : String(e),
    });
    try {
      await recordApprovalError({
        targetUserId,
        actorUid: adminUid,
        action: 'reconcile',
        intendedStatus: status,
        reconcileRequired: true,
        claimVerificationReadFailed: true,
        originalError: String(e && e.message ? e.message : e),
      });
    } catch (_) {}
    throw new HttpsError('aborted', 'Reconciliation could not verify claim update; worker access remains denied.');
  }
  const verifiedClaims = (verifiedUser && verifiedUser.customClaims) ? verifiedUser.customClaims : {};
  if (verifiedClaims.workerApproved !== shouldHaveWorkerClaim) {
    try {
      await recordApprovalError({
        targetUserId,
        actorUid: adminUid,
        action: 'reconcile',
        intendedStatus: status,
        reconcileRequired: true,
        claimVerificationFailed: true,
      });
    } catch (_) {}
    throw new HttpsError('aborted', 'Reconciliation failed claim verification; worker access remains denied.');
  }

  const now = Date.now();
  try {
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(targetRef);
      if (!snap.exists) throw new HttpsError('not-found', 'Target user not found.');
      const cur = snap.data() || {};
      const curRole = String(cur.role || '').trim().toLowerCase();
      if (curRole !== 'worker') throw new HttpsError('failed-precondition', 'Target user is not a worker applicant/account.');
      const curStatus = String(cur.workerApprovalStatus || '').trim().toLowerCase() || 'not_requested';
      const curOp = String(cur.workerApprovalOpId || '');
      // Prevent stale reconciliation from clearing a newer operation's barrier.
      if (opId && curOp && opId !== curOp) {
        throw new HttpsError('aborted', 'Worker approval changed by another operation; retry reconciliation.');
      }
      if (curStatus !== status) {
        throw new HttpsError('aborted', 'Worker approval status changed during reconciliation; retry.');
      }
      tx.set(targetRef, {
        workerApproved: shouldHaveWorkerClaim,
        workerApprovalReconcileRequired: false,
        workerApprovalUpdatedAt: now,
        workerApprovalReviewedBy: adminUid,
        updatedAt: now,
      }, { merge: true });
      tx.set(db.collection('workers').doc(targetUserId), {
        verified: shouldHaveWorkerClaim,
        workerApproved: shouldHaveWorkerClaim,
        workerApprovalStatus: status,
        verificationStatus: status,
        updatedAt: now,
      }, { merge: true });
      tx.set(db.collection('admin_logs').doc(`worker_approval_reconcile_${targetUserId}_${now}`), {
        action: 'worker_approval_reconciled',
        targetType: 'user',
        targetId: targetUserId,
        actorUid: adminUid,
        actorRole: 'admin',
        createdAtMs: now,
        meta: { status, claimWorkerApproved: shouldHaveWorkerClaim, opId: opId || null },
      }, { merge: false });
    });
  } catch (e) {
    try {
      await recordApprovalError({
        targetUserId,
        actorUid: adminUid,
        action: 'reconcile',
        intendedStatus: status,
        reconcileRequired: true,
        firestoreClearFailed: true,
        originalError: String(e && e.message ? e.message : e),
      });
    } catch (_) {}
    throw e instanceof HttpsError ? e : new HttpsError('aborted', 'Reconciliation failed; worker access remains denied.');
  }

  return { ok: true, targetUserId, status, workerApproved: shouldHaveWorkerClaim, reconciled: true, idempotent: false };
});

exports.submitReview = onCall(async (request) => {
  const uid = requireAuth(request);
  await enforceRateLimit(uid, 'submitReview');
  const data = request.data || {};
  const jobId = String(data.jobId || '').trim();
  const rating = Number(data.rating);
  const text = String(data.text || '').trim();
  if (!jobId) throw new HttpsError('invalid-argument', 'jobId is required.');
  if (!Number.isInteger(rating) || rating < 1 || rating > 5) throw new HttpsError('invalid-argument', 'rating must be 1-5.');
  if (text.length > 1000) throw new HttpsError('invalid-argument', 'Review text is too long.');

  const jobRef = db.collection('jobs').doc(jobId);
  const result = await db.runTransaction(async (tx) => {
    const jobSnap = await tx.get(jobRef);
    if (!jobSnap.exists) throw new HttpsError('not-found', 'Job not found.');
    const job = jobSnap.data() || {};
    const clientId = String(job.clientId || job.ownerId || '');
    const workerId = String(job.workerId || '');
    const status = String(job.status || (job.data && job.data.status) || '');
    if (clientId !== uid) throw new HttpsError('permission-denied', 'You are not the job client.');
    if (!workerId) throw new HttpsError('failed-precondition', 'Job worker is missing.');
    if (workerId === uid) throw new HttpsError('failed-precondition', 'You cannot review yourself.');
    if (status !== 'Completed') throw new HttpsError('failed-precondition', 'Job is not completed.');

    const reviewId = `review_${jobId}_${uid}`;
    const reviewRef = db.collection('reviews').doc(reviewId);
    const existing = await tx.get(reviewRef);
    if (existing.exists) throw new HttpsError('already-exists', 'Review already submitted for this job.');

    const now = Date.now();
    tx.set(reviewRef, {
      authorId: uid,
      reviewerId: uid,
      reviewedUserId: workerId,
      jobId,
      taskId: String(job.taskId || ''),
      taskTitle: String(job.taskTitle || job.title || ''),
      rating,
      text,
      createdAt: now,
      updatedAt: now,
      data: { rating: String(rating), text, task: String(job.taskTitle || job.title || ''), name: String(job.workerName || 'Worker') }
    });

    return { ok: true, reviewId };
  });

  return result;
});

exports.withdrawOffer = onCall(async (request) => {
  const uid = requireAuth(request);
  await enforceRateLimit(uid, 'withdrawOffer');
  const offerId = String((request.data || {}).offerId || '').trim();
  if (!offerId) throw new HttpsError('invalid-argument', 'offerId is required.');
  const offerRef = db.collection('offers').doc(offerId);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(offerRef);
    if (!snap.exists) throw new HttpsError('not-found', 'Offer not found.');
    const offer = snap.data() || {};
    if (String(offer.workerId || '') !== uid) throw new HttpsError('permission-denied', 'You do not own this offer.');
    const status = String(offer.status || '').trim();
    if (status !== 'Pending') throw new HttpsError('failed-precondition', 'Only pending offers can be withdrawn.');
    tx.update(offerRef, { status: 'Withdrawn', updatedAt: Date.now(), withdrawnAt: Date.now() });
  });
  return { ok: true, offerId, status: 'Withdrawn' };
});

exports.cancelTask = onCall(async (request) => {
  const uid = requireAuth(request);
  await enforceRateLimit(uid, 'cancelTask');
  const taskId = String((request.data || {}).taskId || '').trim();
  if (!taskId) throw new HttpsError('invalid-argument', 'taskId is required.');
  const taskRef = db.collection('tasks').doc(taskId);
  const now = Date.now();
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(taskRef);
    if (!snap.exists) throw new HttpsError('not-found', 'Task not found.');
    const task = snap.data() || {};
    if (String(task.ownerId || '') !== uid) throw new HttpsError('permission-denied', 'You do not own this task.');
    const status = String(task.status || 'Open');
    if (status === 'Completed' || status === 'Cancelled') {
      throw new HttpsError('failed-precondition', 'Task cannot be cancelled in its current state.');
    }
    if (status === 'In Progress' || status === 'Assigned' || status === 'CompletionRequested' || status === 'Pending Confirmation') {
      throw new HttpsError('failed-precondition', 'Assigned/in-progress/completion-requested tasks require a supported resolution flow.');
    }
    // Only owner-cancellable pre-assignment states.
    if (!['Open', 'Pending Admin Approval', 'Rejected'].includes(status)) {
      throw new HttpsError('failed-precondition', `Task cannot be cancelled from status: ${status}.`);
    }
    // All reads before writes (transaction requirement).
    const offersQ = await tx.get(db.collection('offers').where('taskId', '==', taskId).where('status', '==', 'Pending'));
    const openMirrorRef = db.collection('tasks').doc(`${taskId}_open`);
    const openMirrorSnap = await tx.get(openMirrorRef);
    tx.update(taskRef, { status: 'Cancelled', cancelledAt: now, updatedAt: now });
    if (openMirrorSnap.exists) {
      tx.update(openMirrorRef, { status: 'Cancelled', updatedAt: now, cancelledAt: now });
    }
    for (const doc of offersQ.docs) {
      tx.update(doc.ref, { status: 'Rejected', updatedAt: now, rejectionReason: 'task_cancelled' });
    }
  });
  return { ok: true, taskId, status: 'Cancelled' };
});

exports.reopenTask = onCall(async (request) => {
  const uid = requireAuth(request);
  await enforceRateLimit(uid, 'reopenTask');
  const taskId = asTrimmedString((request.data || {}).taskId, 128);
  if (!taskId) throw new HttpsError('invalid-argument', 'taskId is required.');
  const taskRef = db.collection('tasks').doc(taskId);
  const openMirrorRef = db.collection('tasks').doc(`${taskId}_open`);
  const now = Date.now();
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(taskRef);
    if (!snap.exists) throw new HttpsError('not-found', 'Task not found.');
    const task = snap.data() || {};
    if (String(task.ownerId || '') !== uid) throw new HttpsError('permission-denied', 'You do not own this task.');
    const status = String(task.status || '').trim();
    if (status !== 'Cancelled') {
      throw new HttpsError('failed-precondition', 'Only cancelled tasks can be reopened.');
    }
    if (
      String(task.acceptedOfferId || '') ||
      String(task.acceptedWorkerId || '') ||
      String(task.assignedWorkerId || '') ||
      String(task.jobId || '')
    ) {
      throw new HttpsError('failed-precondition', 'Assigned tasks cannot be reopened.');
    }
    const openMirrorSnap = await tx.get(openMirrorRef);
    const existingData = (task.data && typeof task.data === 'object') ? task.data : {};
    const title = asTrimmedString(String(task.title || existingData.title || ''), 120);
    const budget = asTrimmedString(String(task.budget || existingData.budget || ''), 40);
    const deadline = asTrimmedString(String(task.deadline || existingData.deadline || ''), 60);
    const location = asTrimmedString(String(task.location || existingData.location || 'Remote'), 120);
    const workType = asTrimmedString(String(task.workType || existingData.workType || 'Remote'), 60);
    const category = asTrimmedString(String(task.category || existingData.category || 'Other'), 80);
    const description = asTrimmedString(String(task.description || existingData.description || ''), 2000);
    const info = budget ? `Rs. ${budget} · reopened` : 'Reopened · waiting for offers';

    tx.update(taskRef, {
      status: 'Open',
      approvalStatus: 'not_required',
      cancelledAt: null,
      reopenedAt: now,
      updatedAt: now,
      'data.status': 'Open',
      'data.info': info,
      'data.action': 'View Offers',
    });

    const mirrorData = {
      kind: 'open',
      taskId,
      ownerId: uid,
      title,
      status: 'Open',
      approvalStatus: 'not_required',
      createdAt: Number(task.createdAt || (openMirrorSnap.data() || {}).createdAt || now),
      updatedAt: now,
      data: {
        taskId,
        title,
        category,
        due: deadline ? `Due ${deadline}` : 'Due soon',
        price: String(budget || '0').replace(/[^0-9]/g, ''),
        where: location || 'Remote',
        mode: workType || 'Remote',
        km: String((openMirrorSnap.data() || {}).data?.km || ''),
        client: String((openMirrorSnap.data() || {}).data?.client || existingData.client || 'Client'),
        ownerId: uid,
        posted: 'Reopened just now',
        description,
      },
    };
    tx.set(openMirrorRef, mirrorData, { merge: true });

    tx.set(db.collection('admin_logs').doc(), {
      action: 'task_reopened',
      targetType: 'task',
      targetId: taskId,
      meta: { from: status, to: 'Open' },
      actorUid: uid,
      actorRole: 'client',
      createdAt: now,
      createdAtMs: now,
    });
  });
  return { ok: true, taskId, status: 'Open', message: 'Task reopened.' };
});

exports.editTask = onCall(async (request) => {
  const uid = requireAuth(request);
  await enforceRateLimit(uid, 'editTask');
  const data = request.data || {};
  const taskId = asTrimmedString(data.taskId, 128);
  if (!taskId) throw new HttpsError('invalid-argument', 'taskId is required.');

  const title = asTrimmedString(data.title, 120);
  const description = asTrimmedString(data.description, 2000);
  const category = asTrimmedString(data.category, 80);
  const budget = asTrimmedString(data.budget, 40);
  const location = asTrimmedString(data.location, 120);
  const deadline = asTrimmedString(data.deadline, 60);
  const workType = asTrimmedString(data.workType, 60);
  if (!title) throw new HttpsError('invalid-argument', 'title is required.');
  if (!description) throw new HttpsError('invalid-argument', 'description is required.');

  const taskRef = db.collection('tasks').doc(taskId);
  const openMirrorRef = db.collection('tasks').doc(`${taskId}_open`);
  const now = Date.now();

  await db.runTransaction(async (tx) => {
    const snap = await tx.get(taskRef);
    if (!snap.exists) throw new HttpsError('not-found', 'Task not found.');
    const task = snap.data() || {};
    if (String(task.ownerId || '') !== uid) throw new HttpsError('permission-denied', 'You do not own this task.');
    const status = String(task.status || '').trim();
    if (['Assigned', 'In Progress', 'CompletionRequested', 'Pending Confirmation', 'Completed', 'Cancelled'].includes(status)) {
      throw new HttpsError('failed-precondition', `Task cannot be edited from status: ${status}.`);
    }
    if (!['Pending Admin Approval', 'Rejected', 'Open'].includes(status)) {
      throw new HttpsError('failed-precondition', `Task cannot be edited from status: ${status || 'unknown'}.`);
    }

    const openMirrorSnap = await tx.get(openMirrorRef);
    const existingData = (task.data && typeof task.data === 'object') ? task.data : {};
    const nextData = {
      ...existingData,
      title,
      description,
      category: category || String(existingData.category || 'Other'),
      budget: budget || String(existingData.budget || ''),
      location: location || String(existingData.location || ''),
      deadline: deadline || String(existingData.deadline || ''),
      workType: workType || String(existingData.workType || ''),
      docId: taskId,
      taskId,
    };

    const patch = {
      title,
      description,
      category: category || String(task.category || existingData.category || 'Other'),
      budget: budget || String(task.budget || existingData.budget || ''),
      location: location || String(task.location || existingData.location || ''),
      deadline: deadline || String(task.deadline || existingData.deadline || ''),
      workType: workType || String(task.workType || existingData.workType || ''),
      data: nextData,
      status: 'Open',
      approvalStatus: 'not_required',
      taskApprovalReason: null,
      reviewedBy: null,
      reviewedAt: null,
      approvedAt: null,
      rejectedAt: null,
      updatedAt: now,
      resubmittedAt: null,
      previousStatusBeforeEdit: status,
    };
    tx.update(taskRef, patch);

    // Keep worker-visible open mirror in sync (no admin re-review required).
    const mirrorData = {
      kind: 'open',
      taskId,
      ownerId: uid,
      data: {
        taskId,
        title,
        category: String(patch.category || 'Other'),
        due: patch.deadline ? `Due ${patch.deadline}` : 'Due soon',
        price: String(patch.budget || '0').replace(/[^0-9]/g, ''),
        where: String(patch.location || 'Remote'),
        mode: String(patch.workType || 'Remote'),
        km: String((openMirrorSnap.data() || {}).data?.km || ''),
        client: String((openMirrorSnap.data() || {}).data?.client || existingData.client || 'Client'),
        ownerId: uid,
        posted: String((openMirrorSnap.data() || {}).data?.posted || 'Just now'),
        description: String(patch.description || ''),
      },
      title,
      status: 'Open',
      approvalStatus: 'not_required',
      createdAt: Number(task.createdAt || (openMirrorSnap.data() || {}).createdAt || now),
      updatedAt: now,
    };
    tx.set(openMirrorRef, mirrorData, { merge: true });

    tx.set(db.collection('admin_logs').doc(), {
      action: 'task_edited',
      targetType: 'task',
      targetId: taskId,
      meta: { from: status, to: 'Open' },
      actorUid: uid,
      actorRole: 'client',
      createdAt: now,
      createdAtMs: now,
    });
  });

  return { ok: true, taskId, status: 'Open' };
});

exports.createReport = onCall(async (request) => {
  const uid = requireAuth(request);
  await enforceRateLimit(uid, 'createReport');
  const data = request.data || {};
  const targetType = String(data.targetType || '').trim(); // user|task|job|offer|review
  const targetId = String(data.targetId || '').trim();
  const reason = String(data.reason || '').trim();
  const details = String(data.details || '').trim();
  const allowed = ['user','task','job','offer','review'];
  if (!allowed.includes(targetType)) throw new HttpsError('invalid-argument', 'Invalid targetType.');
  if (!targetId) throw new HttpsError('invalid-argument', 'targetId is required.');
  if (!reason) throw new HttpsError('invalid-argument', 'reason is required.');
  if (details.length > 2000) throw new HttpsError('invalid-argument', 'details too long.');
  const ref = db.collection('reports').doc();
  const now = Date.now();
  await ref.set({
    reporterId: uid,
    targetType,
    targetId,
    reason: reason.slice(0, 200),
    details,
    status: 'open',
    createdAt: now,
    updatedAt: now,
  });
  return { ok: true, reportId: ref.id, status: 'open' };
});

exports.updateReportStatus = onCall(async (request) => {
  const adminUid = requireAuth(request);
  await enforceRateLimit(adminUid, 'updateReportStatus');
  const token = request.auth && request.auth.token ? request.auth.token : {};
  if (!isAdminToken(token)) {
    throw new HttpsError('permission-denied', 'Admin access required.');
  }
  const data = request.data || {};
  const reportId = String(data.reportId || '').trim();
  const status = String(data.status || '').trim().toLowerCase();
  const resolution = String(data.resolution || '').trim();
  const allowed = ['open', 'reviewing', 'resolved', 'rejected'];
  if (!reportId) throw new HttpsError('invalid-argument', 'reportId is required.');
  if (!allowed.includes(status)) throw new HttpsError('invalid-argument', 'Invalid status.');
  if (resolution.length > 2000) throw new HttpsError('invalid-argument', 'resolution too long.');
  const ref = db.collection('reports').doc(reportId);
  const now = Date.now();
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) throw new HttpsError('not-found', 'Report not found.');
    const before = snap.data() || {};
    const beforeStatus = String(before.status || 'open').toLowerCase();
    // basic lifecycle: open/reviewing -> reviewing/resolved/rejected; resolved/rejected are terminal
    if ((beforeStatus === 'resolved' || beforeStatus === 'rejected') && status !== beforeStatus) {
      throw new HttpsError('failed-precondition', 'Resolved/rejected reports cannot be reopened.');
    }
    const history = Array.isArray(before.statusHistory) ? before.statusHistory.slice() : [];
    history.push({
      from: beforeStatus,
      to: status,
      by: adminUid,
      at: now,
      resolution: resolution.slice(0, 500),
    });
    tx.update(ref, {
      status,
      resolution: resolution.slice(0, 2000),
      updatedAt: now,
      reviewedBy: adminUid,
      reviewedAt: now,
      statusHistory: history,
    });
    const logRef = db.collection('admin_logs').doc();
    tx.set(logRef, {
      action: 'update_report_status',
      targetType: 'report',
      targetId: reportId,
      meta: { from: beforeStatus, to: status, resolution: resolution.slice(0, 500) },
      adminUid,
      adminEmail: (request.auth.token && request.auth.token.email) || null,
      createdAt: now,
      createdAtMs: now,
    });
    const reporterId = asTrimmedString(before.reporterId, 128);
    if (reporterId) {
      const notifId = `report_status_${reportId}_${status}_${now}`;
      tx.set(db.collection('notifications').doc(reporterId).collection('items').doc(notifId), {
        type: 'report_status', title: 'Report updated', body: `Your report status is now ${status}.`,
        data: { reportId, status }, read: false, createdAt: now, updatedAt: now,
        recipientId: reporterId, senderId: adminUid, eventType: 'report.status', eventKey: notifId,
      });
    }
  });
  return { ok: true, reportId, status };
});

async function adminAudit(adminUid, request, action, targetType, targetId, meta) {
  const now = Date.now();
  await db.collection('admin_logs').doc().set({
    action,
    targetType,
    targetId,
    meta: meta || {},
    adminUid,
    adminEmail: (request && request.auth && request.auth.token && request.auth.token.email) || null,
    createdAt: now,
    createdAtMs: now,
  });
}

exports.adminSetWorkerVerificationNote = onCall(async (request) => {
  const adminUid = requireAuth(request);
  await enforceRateLimit(adminUid, 'adminSetWorkerVerificationNote');
  const token = request.auth && request.auth.token ? request.auth.token : {};
  if (!isAdminToken(token)) throw new HttpsError('permission-denied', 'Admin access required.');
  const data = request.data || {};
  const targetUserId = asTrimmedString(data.targetUserId, 128);
  const note = asTrimmedString(data.note, 1000);
  if (!targetUserId) throw new HttpsError('invalid-argument', 'targetUserId is required.');
  if (!note) throw new HttpsError('invalid-argument', 'note is required.');
  const ref = db.collection('users').doc(targetUserId);
  const snap = await ref.get();
  if (!snap.exists) throw new HttpsError('not-found', 'Target user not found.');
  const target = snap.data() || {};
  const role = String(target.role || '').trim().toLowerCase();
  if (role !== 'worker') throw new HttpsError('failed-precondition', 'Target user is not a worker applicant/account.');
  const now = Date.now();
  await ref.set({
    workerApprovalNote: note,
    verificationNote: note, // UI compatibility
    workerApprovalNoteUpdatedAt: now,
    workerApprovalNoteUpdatedBy: adminUid,
    updatedAt: now,
  }, { merge: true });
  await adminAudit(adminUid, request, 'set_worker_verification_note', 'user', targetUserId, { note: note.slice(0, 500) });
  return { ok: true, targetUserId };
});

exports.adminSetAccountStatus = onCall(async (request) => {
  const adminUid = requireAuth(request);
  await enforceRateLimit(adminUid, 'adminSetAccountStatus');
  const token = request.auth && request.auth.token ? request.auth.token : {};
  if (!isAdminToken(token)) throw new HttpsError('permission-denied', 'Admin access required.');
  const data = request.data || {};
  const targetUserId = asTrimmedString(data.targetUserId, 128);
  const status = asTrimmedString(data.status, 30).toLowerCase();
  const reason = asTrimmedString(data.reason, 500);
  if (!targetUserId) throw new HttpsError('invalid-argument', 'targetUserId is required.');
  if (!['active', 'suspended'].includes(status)) throw new HttpsError('invalid-argument', 'Invalid status.');
  if (status === 'suspended' && !reason) {
    throw new HttpsError('invalid-argument', 'A suspension reason is required.');
  }
  if (targetUserId === adminUid) throw new HttpsError('failed-precondition', 'You cannot change your own account status.');

  const ref = db.collection('users').doc(targetUserId);
  const now = Date.now();
  let previousStatus = 'active';
  let targetRole = '';
  let workerApprovalStatus = '';
  let result = { ok: true, targetUserId, status, idempotent: false };

  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) throw new HttpsError('not-found', 'Target user not found.');
    const target = snap.data() || {};
    targetRole = String(target.role || '').trim().toLowerCase();
    previousStatus = String(target.accountStatus || 'active').trim().toLowerCase() || 'active';
    workerApprovalStatus = String(target.workerApprovalStatus || '').trim().toLowerCase() || 'not_requested';
    const isDeletedOrBlocked = ['deleted', 'blocked'].includes(previousStatus);

    if (status === 'suspended') {
      if (targetRole !== 'worker') {
        // Keep support for general account moderation but enforce reasoned suspension.
        // (Admin UI for this fix targets workers.)
      }
      if (previousStatus === 'suspended') {
        result = { ok: true, targetUserId, status: 'suspended', idempotent: true, previousStatus };
        return;
      }
      if (isDeletedOrBlocked) {
        throw new HttpsError('failed-precondition', `Cannot suspend an account with status: ${previousStatus}.`);
      }
      const patch = {
        accountStatus: 'suspended',
        accountStatusReason: reason,
        suspensionReason: reason,
        suspendedAt: now,
        suspendedBy: adminUid,
        reactivatedAt: null,
        reactivatedBy: null,
        accountStatusUpdatedAt: now,
        accountStatusUpdatedBy: adminUid,
        updatedAt: now,
      };
      tx.set(ref, patch, { merge: true });
      const auditId = `account_status_${targetUserId}_suspended_${previousStatus}_${now}`;
      tx.set(db.collection('admin_logs').doc(auditId), {
        action: 'account_suspended',
        targetType: 'user',
        targetId: targetUserId,
        targetUserId,
        actorUid: adminUid,
        actorRole: 'admin',
        createdAtMs: now,
        reason,
        meta: {
          previousStatus,
          newStatus: 'suspended',
          targetRole,
          workerApprovalStatus,
          reason,
        },
      }, { merge: false });
      // Deterministic notification; does not grant/alter worker approval.
      const notifId = `account_suspended_${targetUserId}`;
      tx.set(db.collection('notifications').doc(targetUserId).collection('items').doc(notifId), {
        type: 'account.suspended',
        title: 'Your account was suspended',
        message: reason,
        reason,
        isRead: false,
        read: false,
        audience: targetRole || 'user',
        senderId: adminUid,
        recipientId: targetUserId,
        eventType: 'account.suspended',
        eventKey: notifId,
        createdAt: now,
        updatedAt: now,
      }, { merge: true });
      result = { ok: true, targetUserId, status: 'suspended', previousStatus, idempotent: false };
      return;
    }

    // Reactivation (status === 'active')
    if (previousStatus === 'active') {
      result = { ok: true, targetUserId, status: 'active', idempotent: true, previousStatus };
      return;
    }
    if (isDeletedOrBlocked) {
      throw new HttpsError('failed-precondition', `Cannot reactivate an account with status: ${previousStatus}. Admin review required.`);
    }
    if (previousStatus !== 'suspended') {
      throw new HttpsError('failed-precondition', `Cannot reactivate account from status: ${previousStatus}.`);
    }
    // Do not auto-approve unverified workers; preserve workerApprovalStatus.
    const patch = {
      accountStatus: 'active',
      accountStatusReason: reason || null,
      reactivatedAt: now,
      reactivatedBy: adminUid,
      accountStatusUpdatedAt: now,
      accountStatusUpdatedBy: adminUid,
      updatedAt: now,
    };
    tx.set(ref, patch, { merge: true });
    const auditId = `account_status_${targetUserId}_active_${previousStatus}_${now}`;
    tx.set(db.collection('admin_logs').doc(auditId), {
      action: 'account_reactivated',
      targetType: 'user',
      targetId: targetUserId,
      targetUserId,
      actorUid: adminUid,
      actorRole: 'admin',
      createdAtMs: now,
      reason: reason || null,
      meta: {
        previousStatus,
        newStatus: 'active',
        targetRole,
        workerApprovalStatus,
        reason: reason || null,
      },
    }, { merge: false });
    const notifId = `account_reactivated_${targetUserId}_${now}`;
    // Keep eventKey stable per action instance? reactivation may happen multiple times over time; use timestamped id but deterministic enough not to duplicate on retries within same tx.
    tx.set(db.collection('notifications').doc(targetUserId).collection('items').doc(`account_reactivated_${targetUserId}`), {
      type: 'account.reactivated',
      title: 'Your account was reactivated',
      message: reason || 'Your account has been reactivated by an admin.',
      reason: reason || null,
      isRead: false,
      read: false,
      audience: targetRole || 'user',
      senderId: adminUid,
      recipientId: targetUserId,
      eventType: 'account.reactivated',
      eventKey: `account_reactivated_${targetUserId}`,
      createdAt: now,
      updatedAt: now,
    }, { merge: true });
    result = { ok: true, targetUserId, status: 'active', previousStatus, idempotent: false };
  });

  return result;
});

exports.adminReviewTask = onCall(async (request) => {
  const adminUid = requireAuth(request);
  await enforceRateLimit(adminUid, 'adminReviewTask');
  const token = request.auth && request.auth.token ? request.auth.token : {};
  if (!isAdminToken(token)) throw new HttpsError('permission-denied', 'Admin access required.');
  const data = request.data || {};
  const taskId = asTrimmedString(data.taskId, 128);
  const action = asTrimmedString(data.action, 20).toLowerCase();
  const reason = asTrimmedString(data.reason, 1000);
  if (!taskId) throw new HttpsError('invalid-argument', 'taskId is required.');
  if (!['approve', 'reject'].includes(action)) throw new HttpsError('invalid-argument', 'action must be approve or reject.');
  if (action === 'reject' && !reason) throw new HttpsError('invalid-argument', 'reason is required when rejecting a task.');

  const ref = db.collection('tasks').doc(taskId);
  const now = Date.now();
  let ownerId = '';
  let nextStatus = '';
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) throw new HttpsError('not-found', 'Task not found.');
    const task = snap.data() || {};
    ownerId = asTrimmedString(task.ownerId || task.clientId, 128);
    const status = String(task.status || '').trim();
    if (status !== 'Pending Admin Approval') {
      throw new HttpsError('failed-precondition', `Task cannot be reviewed from status: ${status || 'unknown'}.`);
    }
    nextStatus = action === 'approve' ? 'Open' : 'Rejected';
    const patch = {
      status: nextStatus,
      approvalStatus: action === 'approve' ? 'approved' : 'rejected',
      reviewedBy: adminUid,
      reviewedAt: now,
      updatedAt: now,
      taskApprovalReason: reason || null,
    };
    if (action === 'approve') {
      patch.approvedAt = now;
      patch.rejectedAt = null;
    } else {
      patch.rejectedAt = now;
    }
    tx.update(ref, patch);

    // On approval, create/update worker-visible open mirror (compatible with existing browse query).
    if (action === 'approve') {
      const taskData = (task.data && typeof task.data === 'object') ? task.data : {};
      const title = String(task.title || taskData.title || 'Task');
      const openRef = db.collection('tasks').doc(`${taskId}_open`);
      tx.set(openRef, {
        kind: 'open',
        taskId,
        ownerId,
        data: {
          taskId,
          title,
          category: String(taskData.category || 'Other'),
          due: taskData.deadline ? `Due ${taskData.deadline}` : 'Due soon',
          price: String(taskData.budget || '0').replace(/[^0-9]/g, ''),
          where: String(taskData.location || 'Remote'),
          mode: String(taskData.workType || 'Remote'),
          km: '',
          client: String(taskData.client || 'Client'),
          ownerId,
          posted: 'Just now',
          description: String(taskData.description || ''),
        },
        title,
        status: 'Open',
        approvalStatus: 'approved',
        createdAt: Number(task.createdAt || now),
        updatedAt: now,
      }, { merge: true });
    }

    tx.set(db.collection('admin_logs').doc(), {
      action: action === 'approve' ? 'task_approved' : 'task_rejected',
      targetType: 'task',
      targetId: taskId,
      meta: { from: status, to: nextStatus, reason: reason.slice(0, 500) },
      adminUid,
      adminEmail: (request.auth && request.auth.token && request.auth.token.email) || null,
      createdAt: now,
      createdAtMs: now,
    });
    if (ownerId) {
      const notifId = `task_review_${taskId}_${nextStatus}_${now}`;
      tx.set(db.collection('notifications').doc(ownerId).collection('items').doc(notifId), {
        type: 'task_review',
        title: action === 'approve' ? 'Task approved' : 'Task rejected',
        body: action === 'approve' ? 'Your task was approved and is now visible to workers.' : `Your task was rejected. Reason: ${reason.slice(0, 300)}`,
        data: { taskId, status: nextStatus },
        read: false,
        createdAt: now,
        updatedAt: now,
        recipientId: ownerId,
        senderId: adminUid,
        eventType: 'task.review',
        eventKey: notifId,
      });
    }
  });
  return { ok: true, taskId, status: nextStatus };
});

exports.adminDeleteContent = onCall(async (request) => {
  const adminUid = requireAuth(request);
  await enforceRateLimit(adminUid, 'adminDeleteContent');
  const token = request.auth && request.auth.token ? request.auth.token : {};
  if (!isAdminToken(token)) throw new HttpsError('permission-denied', 'Admin access required.');
  const data = request.data || {};
  const targetType = asTrimmedString(data.targetType, 30).toLowerCase();
  const targetId = asTrimmedString(data.targetId, 128);
  const allowed = { task: 'tasks', job: 'jobs', review: 'reviews', offer: 'offers' };
  if (!allowed[targetType]) throw new HttpsError('invalid-argument', 'Invalid targetType.');
  if (!targetId) throw new HttpsError('invalid-argument', 'targetId is required.');
  const ref = db.collection(allowed[targetType]).doc(targetId);
  const snap = await ref.get();
  if (!snap.exists) throw new HttpsError('not-found', 'Target not found.');
  await ref.delete();
  await adminAudit(adminUid, request, `delete_${targetType}`, targetType, targetId, {});
  return { ok: true, targetType, targetId, deleted: true };
});

exports.createDispute = onCall(async (request) => {
  const uid = requireAuth(request);
  await enforceRateLimit(uid, 'createDispute');
  const data = request.data || {};
  const taskId = asTrimmedString(data.taskId, 128);
  const reason = asTrimmedString(data.reason, 200);
  const details = asTrimmedString(data.details, 2000);
  if (!taskId) throw new HttpsError('invalid-argument', 'taskId is required.');
  if (!reason) throw new HttpsError('invalid-argument', 'reason is required.');
  const taskRef = db.collection('tasks').doc(taskId);
  const taskSnap = await taskRef.get();
  if (!taskSnap.exists) throw new HttpsError('not-found', 'Task not found.');
  const task = taskSnap.data() || {};
  const clientId = asTrimmedString(task.ownerId || task.clientId, 128);
  const workerId = asTrimmedString(task.workerId || task.acceptedWorkerId || (task.data && task.data.workerId), 128);
  if (uid !== clientId && uid !== workerId) {
    throw new HttpsError('permission-denied', 'Only task participants can create a dispute.');
  }
  // prevent duplicate open dispute by same reporter for same task
  const existing = await db.collection('disputes')
    .where('taskId', '==', taskId)
    .where('reporterId', '==', uid)
    .where('status', 'in', ['open', 'reviewing'])
    .limit(1).get();
  if (!existing.empty) throw new HttpsError('already-exists', 'An open dispute already exists for this task.');
  const now = Date.now();
  const ref = db.collection('disputes').doc();
  await ref.set({
    reporterId: uid,
    taskId,
    jobId: asTrimmedString(task.jobId, 128),
    clientId,
    workerId,
    reason,
    details,
    status: 'open',
    createdAt: now,
    updatedAt: now,
    statusHistory: [{ from: null, to: 'open', by: uid, at: now, note: reason.slice(0, 500) }],
  });
  return { ok: true, disputeId: ref.id, status: 'open' };
});

exports.updateDisputeStatus = onCall(async (request) => {
  const adminUid = requireAuth(request);
  await enforceRateLimit(adminUid, 'updateDisputeStatus');
  const token = request.auth && request.auth.token ? request.auth.token : {};
  if (!isAdminToken(token)) throw new HttpsError('permission-denied', 'Admin access required.');
  const data = request.data || {};
  const disputeId = asTrimmedString(data.disputeId, 128);
  const status = asTrimmedString(data.status, 30).toLowerCase();
  const resolution = asTrimmedString(data.resolution, 2000);
  const allowed = ['open', 'reviewing', 'resolved', 'rejected'];
  if (!disputeId) throw new HttpsError('invalid-argument', 'disputeId is required.');
  if (!allowed.includes(status)) throw new HttpsError('invalid-argument', 'Invalid status.');
  const ref = db.collection('disputes').doc(disputeId);
  const now = Date.now();
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) throw new HttpsError('not-found', 'Dispute not found.');
    const before = snap.data() || {};
    const beforeStatus = String(before.status || 'open').toLowerCase();
    if ((beforeStatus === 'resolved' || beforeStatus === 'rejected') && status !== beforeStatus) {
      throw new HttpsError('failed-precondition', 'Resolved/rejected disputes cannot be reopened.');
    }
    const history = Array.isArray(before.statusHistory) ? before.statusHistory.slice() : [];
    history.push({ from: beforeStatus, to: status, by: adminUid, at: now, note: resolution.slice(0, 500) });
    tx.update(ref, { status, resolution: resolution.slice(0, 2000), updatedAt: now, reviewedBy: adminUid, reviewedAt: now, statusHistory: history });
    const logRef = db.collection('admin_logs').doc();
    tx.set(logRef, { action: 'update_dispute_status', targetType: 'dispute', targetId: disputeId, meta: { from: beforeStatus, to: status, resolution: resolution.slice(0, 500) }, adminUid, adminEmail: (request.auth.token && request.auth.token.email) || null, createdAt: now, createdAtMs: now });
    const reporterId = asTrimmedString(before.reporterId, 128);
    if (reporterId) {
      const notifId = `dispute_status_${disputeId}_${status}_${now}`;
      tx.set(db.collection('notifications').doc(reporterId).collection('items').doc(notifId), {
        type: 'dispute_status', title: 'Dispute updated', body: `Your dispute status is now ${status}.`,
        data: { disputeId, status, taskId: asTrimmedString(before.taskId, 128) }, read: false, createdAt: now, updatedAt: now,
        recipientId: reporterId, senderId: adminUid, eventType: 'dispute.status', eventKey: notifId,
      });
    }
  });
  return { ok: true, disputeId, status };
});

exports.startJob = onCall(async (request) => {
  const uid = requireAuth(request);
  await enforceRateLimit(uid, 'startJob');
  const jobId = asTrimmedString((request.data || {}).jobId, 128);
  if (!jobId) throw new HttpsError('invalid-argument', 'jobId is required.');
  const jobRef = db.collection('jobs').doc(jobId);
  const now = Date.now();
  await db.runTransaction(async (tx) => {
    const jobSnap = await tx.get(jobRef);
    if (!jobSnap.exists) throw new HttpsError('not-found', 'Job not found.');
    const job = jobSnap.data() || {};
    if (String(job.workerId || '') !== uid) throw new HttpsError('permission-denied', 'You do not own this job.');
    const status = String(job.status || (job.data && job.data.status) || '').trim();
    if (status === 'Cancelled') throw new HttpsError('failed-precondition', 'Cancelled jobs cannot be started.');
    if (status === 'Completed' || status === 'CompletionRequested') throw new HttpsError('failed-precondition', 'Job cannot be started in its current state.');
    if (!['Assigned', 'In Progress'].includes(status)) {
      throw new HttpsError('failed-precondition', 'Job is not in a startable state.');
    }
    const startedAt = Number(job.startedAt || 0) || 0;
    if (status === 'In Progress' && startedAt > 0) {
      return; // idempotent
    }

    const taskId = asTrimmedString(job.taskId, 128);
    const clientId = asTrimmedString(job.clientId || job.ownerId, 128);
    const taskRef = taskId ? db.collection('tasks').doc(taskId) : null;
    const mirrorRef = taskId ? db.collection('tasks').doc(`${taskId}_open`) : null;
    const taskSnap = taskRef ? await tx.get(taskRef) : null;
    const mirrorSnap = mirrorRef ? await tx.get(mirrorRef) : null;

    if (taskRef && (!taskSnap || !taskSnap.exists)) throw new HttpsError('failed-precondition', 'Task not found for this job.');
    if (taskSnap && taskSnap.exists) {
      const task = taskSnap.data() || {};
      if (String(task.ownerId || task.clientId || '') !== clientId) throw new HttpsError('failed-precondition', 'Job/task client mismatch.');
      if (String(task.workerId || task.acceptedWorkerId || task.assignedWorkerId || '') && String(task.workerId || task.acceptedWorkerId || task.assignedWorkerId || '') !== uid) {
        throw new HttpsError('permission-denied', 'You are not the assigned worker for this task.');
      }
      const taskStatus = String(task.status || '').trim();
      if (['Cancelled', 'Completed', 'CompletionRequested'].includes(taskStatus)) {
        throw new HttpsError('failed-precondition', 'Task cannot be started in its current state.');
      }
      if (!['Assigned', 'In Progress', 'Open'].includes(taskStatus) && taskStatus !== 'In Progress') {
        // allow only assigned/accepted workflow states
      }
      if (!['Assigned', 'In Progress'].includes(taskStatus)) {
        throw new HttpsError('failed-precondition', 'Task is not in a startable state.');
      }
    }

    maybeThrowTestFailPoint('after_start_job_reads_before_writes');
    const jobPatch = {
      status: 'In Progress',
      startedAt: startedAt > 0 ? startedAt : now,
      workStartedAt: Number(job.workStartedAt || 0) || now,
      startedBy: uid,
      updatedAt: now,
      'data.status': 'In Progress',
    };
    tx.update(jobRef, jobPatch);

    if (taskRef && taskSnap && taskSnap.exists) {
      const task = taskSnap.data() || {};
      if (String(task.ownerId || '') === clientId || String(task.clientId || '') === clientId) {
        const taskPatch = { status: 'In Progress', startedAt: Number(task.startedAt || 0) || now, workStartedAt: Number(task.workStartedAt || 0) || now, updatedAt: now, workerId: uid };
        if (task.data && typeof task.data === 'object') taskPatch['data.status'] = 'In Progress';
        tx.update(taskRef, taskPatch);
      }
    }
    if (mirrorRef && mirrorSnap && mirrorSnap.exists) {
      const mirror = mirrorSnap.data() || {};
      if (String(mirror.ownerId || '') === clientId) {
        const mPatch = { status: 'In Progress', startedAt: Number(mirror.startedAt || 0) || now, updatedAt: now };
        if (mirror.data && typeof mirror.data === 'object') mPatch['data.status'] = 'In Progress';
        tx.update(mirrorRef, mPatch);
      }
    }

    const auditId = `start_job_${jobId}`;
    tx.set(db.collection('admin_logs').doc(auditId), {
      action: 'start_job', targetType: 'job', targetId: jobId,
      meta: { taskId: taskId || null, clientId: clientId || null, workerId: uid, from: status, to: 'In Progress' },
      actorUid: uid, actorRole: 'worker', createdAt: now, createdAtMs: now,
    }, { merge: true });
    if (clientId) {
      const notifId = `job_started_${jobId}_${uid}`;
      tx.set(db.collection('notifications').doc(clientId).collection('items').doc(notifId), {
        type: 'job_started', title: 'Work started', body: 'Your worker has started working on the task.',
        data: { jobId, taskId: taskId || null, workerId: uid, status: 'In Progress' },
        read: false, createdAt: now, updatedAt: now,
        recipientId: clientId, senderId: uid, eventType: 'job.started', eventKey: notifId,
      }, { merge: true });
    }
  });
  return { ok: true, jobId, status: 'In Progress' };
});

exports.requestJobCompletion = onCall(async (request) => {
  const uid = requireAuth(request);
  await enforceRateLimit(uid, 'requestJobCompletion');
  const reqData = request.data || {};
  const jobId = asTrimmedString(reqData.jobId, 128);
  const completionNote = asTrimmedString(reqData.completionNote, 1000);
  const rawProofUrls = Array.isArray(reqData.proofUrls) ? reqData.proofUrls : [];
  const proofUrls = [];
  for (const u of rawProofUrls.slice(0, 5)) {
    const s = asTrimmedString(typeof u === 'string' ? u : '', 2000);
    if (s && /^https:\/\//i.test(s)) proofUrls.push(s);
  }
  if (!jobId) throw new HttpsError('invalid-argument', 'jobId is required.');
  const jobRef = db.collection('jobs').doc(jobId);
  const now = Date.now();
  await db.runTransaction(async (tx) => {
    const jobSnap = await tx.get(jobRef);
    if (!jobSnap.exists) throw new HttpsError('not-found', 'Job not found.');
    const job = jobSnap.data() || {};
    if (String(job.workerId || '') !== uid) throw new HttpsError('permission-denied', 'You do not own this job.');
    const status = String(job.status || (job.data && job.data.status) || '').trim();
    if (status === 'Completed') throw new HttpsError('failed-precondition', 'Job is already completed.');
    if (status === 'Cancelled') throw new HttpsError('failed-precondition', 'Cancelled jobs cannot be completed.');
    if (status === 'CompletionRequested') {
      // Allow adding proof/note idempotently if provided, without re-triggering transition.
      if (proofUrls.length > 0 || completionNote) {
        const extra = { updatedAt: now };
        if (proofUrls.length > 0) extra.completionProofUrls = proofUrls;
        if (completionNote) extra.completionNote = completionNote;
        tx.update(jobRef, extra);
      }
      return;
    }
    if (status === 'Assigned') {
      throw new HttpsError('failed-precondition', 'Job must be started before requesting completion.');
    }
    if (status !== 'In Progress') {
      throw new HttpsError('failed-precondition', 'Job is not in a completable state.');
    }
    const taskId = asTrimmedString(job.taskId, 128);
    const clientId = asTrimmedString(job.clientId || job.ownerId, 128);
    const taskRef = taskId ? db.collection('tasks').doc(taskId) : null;
    const mirrorRef = taskId ? db.collection('tasks').doc(`${taskId}_open`) : null;
    const taskSnap = taskRef ? await tx.get(taskRef) : null;
    const mirrorSnap = mirrorRef ? await tx.get(mirrorRef) : null;
    if (taskRef && (!taskSnap || !taskSnap.exists)) throw new HttpsError('failed-precondition', 'Task not found for this job.');
    if (taskSnap && taskSnap.exists) {
      const task = taskSnap.data() || {};
      if (String(task.ownerId || task.clientId || '') !== clientId) throw new HttpsError('failed-precondition', 'Job/task client mismatch.');
      const assigned = String(task.workerId || task.acceptedWorkerId || task.assignedWorkerId || '');
      if (assigned && assigned !== uid) throw new HttpsError('permission-denied', 'You are not the assigned worker for this task.');
      const taskStatus = String(task.status || '').trim();
      if (['Cancelled', 'Completed'].includes(taskStatus)) throw new HttpsError('failed-precondition', 'Task is not in a completable state.');
      if (taskStatus === 'CompletionRequested') {
        // keep idempotent behavior consistent with job
      } else if (taskStatus !== 'In Progress' && taskStatus !== 'Assigned') {
        // allow In Progress; Assigned handled above by job status
        if (taskStatus !== 'In Progress') throw new HttpsError('failed-precondition', 'Task is not in a completable state.');
      }
    }

    maybeThrowTestFailPoint('after_request_completion_reads_before_writes');
    const jobUpdate = {
      status: 'CompletionRequested',
      completionRequestedAt: now,
      completionRequestedBy: uid,
      updatedAt: now,
      'data.status': 'CompletionRequested',
    };
    if (proofUrls.length > 0) jobUpdate.completionProofUrls = proofUrls;
    if (completionNote) jobUpdate.completionNote = completionNote;
    if (proofUrls.length > 0 || completionNote) jobUpdate.completionEvidenceSubmittedAt = now;
    tx.update(jobRef, jobUpdate);
    if (taskRef && taskSnap && taskSnap.exists) {
      const task = taskSnap.data() || {};
      if (String(task.ownerId || '') === clientId || String(task.clientId || '') === clientId) {
        const patch = { status: 'CompletionRequested', completionRequestedAt: now, completionRequestedBy: uid, updatedAt: now };
        if (task.data && typeof task.data === 'object') patch['data.status'] = 'CompletionRequested';
        if (proofUrls.length > 0) patch.completionProofUrls = proofUrls;
        if (completionNote) patch.completionNote = completionNote;
        tx.update(taskRef, patch);
      }
    }
    if (mirrorRef && mirrorSnap && mirrorSnap.exists) {
      const mirror = mirrorSnap.data() || {};
      if (String(mirror.ownerId || '') === clientId) {
        const mPatch = { status: 'CompletionRequested', completionRequestedAt: now, updatedAt: now };
        if (mirror.data && typeof mirror.data === 'object') mPatch['data.status'] = 'CompletionRequested';
        tx.update(mirrorRef, mPatch);
      }
    }

    const auditId = `request_completion_${jobId}`;
    tx.set(db.collection('admin_logs').doc(auditId), {
      action: 'request_job_completion', targetType: 'job', targetId: jobId,
      meta: { taskId: taskId || null, clientId: clientId || null, workerId: uid, from: status, to: 'CompletionRequested', proofCount: proofUrls.length },
      actorUid: uid, actorRole: 'worker', createdAt: now, createdAtMs: now,
    }, { merge: true });
    if (clientId) {
      const notifId = `completion_requested_${jobId}_${uid}`;
      const proofText = proofUrls.length > 0 ? ` (${proofUrls.length} proof photo${proofUrls.length === 1 ? '' : 's'} attached)` : '';
      tx.set(db.collection('notifications').doc(clientId).collection('items').doc(notifId), {
        type: 'completion_requested', title: 'Completion requested', body: `Worker requested completion confirmation for your task${proofText}.`,
        data: { jobId, taskId: taskId || null, workerId: uid, status: 'CompletionRequested', proofCount: String(proofUrls.length) },
        read: false, createdAt: now, updatedAt: now,
        recipientId: clientId, senderId: uid, eventType: 'job.completion_requested', eventKey: notifId,
      }, { merge: true });
    }
  });
  return { ok: true, jobId, status: 'CompletionRequested', proofCount: proofUrls.length };
});

exports.confirmJobCompletion = onCall(async (request) => {
  const uid = requireAuth(request);
  await enforceRateLimit(uid, 'confirmJobCompletion');
  const jobId = asTrimmedString((request.data || {}).jobId, 128);
  if (!jobId) throw new HttpsError('invalid-argument', 'jobId is required.');
  const jobRef = db.collection('jobs').doc(jobId);
  const now = Date.now();
  await db.runTransaction(async (tx) => {
    const jobSnap = await tx.get(jobRef);
    if (!jobSnap.exists) throw new HttpsError('not-found', 'Job not found.');
    const job = jobSnap.data() || {};
    const clientId = asTrimmedString(job.clientId || job.ownerId, 128);
    if (clientId !== uid) throw new HttpsError('permission-denied', 'You do not own this job.');
    const status = String(job.status || (job.data && job.data.status) || '').trim();
    if (status === 'Completed') return; // idempotent
    if (status === 'Cancelled') throw new HttpsError('failed-precondition', 'Cancelled jobs cannot be completed.');
    if (status !== 'CompletionRequested') {
      throw new HttpsError('failed-precondition', 'Job must be in CompletionRequested state before client confirmation.');
    }
    const taskId = asTrimmedString(job.taskId, 128);
    const workerId = asTrimmedString(job.workerId, 128);
    const taskRef = taskId ? db.collection('tasks').doc(taskId) : null;
    const mirrorRef = taskId ? db.collection('tasks').doc(`${taskId}_open`) : null;
    const taskSnap = taskRef ? await tx.get(taskRef) : null;
    const mirrorSnap = mirrorRef ? await tx.get(mirrorRef) : null;
    if (taskRef && (!taskSnap || !taskSnap.exists)) throw new HttpsError('failed-precondition', 'Task not found for this job.');
    if (taskSnap && taskSnap.exists) {
      const task = taskSnap.data() || {};
      if (String(task.ownerId || task.clientId || '') !== uid) throw new HttpsError('permission-denied', 'You do not own this task.');
      const taskStatus = String(task.status || '').trim();
      if (taskStatus === 'Completed') {
        // allow idempotent convergence if job was not yet marked
      } else if (taskStatus !== 'CompletionRequested') {
        throw new HttpsError('failed-precondition', 'Task must be completion-requested before confirmation.');
      }
      const assigned = String(task.workerId || task.acceptedWorkerId || task.assignedWorkerId || '');
      if (workerId && assigned && assigned !== workerId) throw new HttpsError('failed-precondition', 'Task/job worker mismatch.');
    }

    maybeThrowTestFailPoint('after_confirm_completion_reads_before_writes');
    tx.update(jobRef, { status: 'Completed', completedAt: now, completedBy: uid, updatedAt: now, 'data.status': 'Completed' });
    if (taskRef && taskSnap && taskSnap.exists) {
      const task = taskSnap.data() || {};
      if (String(task.ownerId || '') === uid) {
        const patch = { status: 'Completed', completedAt: now, completedBy: uid, updatedAt: now };
        if (task.data && typeof task.data === 'object') patch['data.status'] = 'Completed';
        tx.update(taskRef, patch);
      }
    }
    if (mirrorRef && mirrorSnap && mirrorSnap.exists) {
      const mirror = mirrorSnap.data() || {};
      if (String(mirror.ownerId || '') === uid) {
        const mPatch = { status: 'Completed', completedAt: now, updatedAt: now };
        if (mirror.data && typeof mirror.data === 'object') mPatch['data.status'] = 'Completed';
        tx.update(mirrorRef, mPatch);
      }
    }

    const auditId = `confirm_completion_${jobId}`;
    tx.set(db.collection('admin_logs').doc(auditId), {
      action: 'confirm_job_completion', targetType: 'job', targetId: jobId,
      meta: { taskId: taskId || null, clientId: uid, workerId: workerId || null, from: status, to: 'Completed' },
      actorUid: uid, actorRole: 'client', createdAt: now, createdAtMs: now,
    }, { merge: true });
    if (workerId) {
      const notifId = `job_completed_${jobId}_${uid}`;
      tx.set(db.collection('notifications').doc(workerId).collection('items').doc(notifId), {
        type: 'job_completed', title: 'Job completed', body: 'Client confirmed job completion.',
        data: { jobId, taskId: taskId || null, clientId: uid, status: 'Completed' },
        read: false, createdAt: now, updatedAt: now,
        recipientId: workerId, senderId: uid, eventType: 'job.completed', eventKey: notifId,
      }, { merge: true });
    }
  });
  return { ok: true, jobId, status: 'Completed' };
});

exports.updateJobTracking = onCall(async (request) => {
  const uid = requireAuth(request);
  await enforceRateLimit(uid, 'updateJobTracking');
  const data = request.data || {};
  const jobId = asTrimmedString(data.jobId, 128);
  const stage = asTrimmedString(data.stage, 40);
  const note = asTrimmedString(data.note, 300);
  const rawEta = data.etaMinutes;
  let etaMinutes = null;
  if (rawEta !== undefined && rawEta !== null && String(rawEta).trim() !== '') {
    const parsed = Number(rawEta);
    if (!Number.isInteger(parsed) || parsed < 1 || parsed > 300) {
      throw new HttpsError('invalid-argument', 'etaMinutes must be a whole number between 1 and 300.');
    }
    etaMinutes = parsed;
  }

  const allowedStages = ['On the Way', 'Arrived', 'Working'];
  if (!jobId) throw new HttpsError('invalid-argument', 'jobId is required.');
  if (!allowedStages.includes(stage)) {
    throw new HttpsError('invalid-argument', 'stage must be On the Way, Arrived, or Working.');
  }

  const jobRef = db.collection('jobs').doc(jobId);
  const now = Date.now();
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(jobRef);
    if (!snap.exists) throw new HttpsError('not-found', 'Job not found.');
    const job = snap.data() || {};
    const workerId = String(job.workerId || '');
    const clientId = String(job.clientId || job.ownerId || '');
    const status = String(job.status || '');
    if (workerId !== uid) {
      throw new HttpsError('permission-denied', 'Only the assigned worker can update job tracking.');
    }
    if (['Completed', 'Cancelled'].includes(status)) {
      throw new HttpsError('failed-precondition', `Tracking cannot be updated when job is ${status}.`);
    }

    const history = Array.isArray(job.trackingHistory) ? job.trackingHistory.slice(-29) : [];
    history.push({
      stage,
      note: note || null,
      etaMinutes,
      at: now,
      by: uid,
    });

    tx.update(jobRef, {
      trackingStatus: stage,
      trackingNote: note || null,
      etaMinutes,
      trackingUpdatedAt: now,
      trackingHistory: history,
      updatedAt: now,
    });

    if (clientId && clientId !== uid) {
      const taskTitle = asTrimmedString(String(job.taskTitle || job.title || 'your job'), 120);
      const workerName = asTrimmedString(String(job.workerName || 'Worker'), 60);
      const notifId = `tracking_${jobId}_${stage.replace(/\s+/g, '_').toLowerCase()}_${now}`;
      const etaSuffix = (stage === 'On the Way' && etaMinutes) ? ` (ETA ~${etaMinutes} min)` : '';
      const body = note
        ? `${workerName}: ${stage}${etaSuffix} — ${note}`
        : `${workerName} is now "${stage}" for "${taskTitle}"${etaSuffix}.`;
      tx.set(db.collection('notifications').doc(clientId).collection('items').doc(notifId), {
        type: 'job_tracking',
        title: `Worker Update: ${stage}`,
        body,
        data: {
          type: 'job_tracking',
          jobId,
          taskId: String(job.taskId || ''),
          taskTitle,
          workerId: uid,
          workerName,
          stage,
          etaMinutes: etaMinutes != null ? String(etaMinutes) : '',
        },
        read: false,
        createdAt: now,
        updatedAt: now,
        recipientId: clientId,
        senderId: uid,
        eventType: 'job.tracking',
        eventKey: notifId,
      }, { merge: true });
    }
  });

  return { ok: true, jobId, trackingStatus: stage, etaMinutes, message: `Status updated to "${stage}".` };
});

// =========================================================================
// SECURE PAYMENTS & REFUND LEDGER (GATEWAY-READY, FAIL-CLOSED)
// Clients can NEVER forge Paid/Verified payment records. Amount is always
// derived server-side from jobs/{jobId}. Live gateway secrets (Stripe,
// JazzCash, Easypaisa, PayFast) belong in Firebase Secret Manager.
// =========================================================================
function buildReceiptNumber(nowMs, suffix) {
  const dt = new Date(nowMs);
  const y = dt.getUTCFullYear();
  const m = String(dt.getUTCMonth() + 1).padStart(2, '0');
  const d = String(dt.getUTCDate()).padStart(2, '0');
  const code = String(suffix || '').replace(/[^a-zA-Z0-9]/g, '').slice(-4).toUpperCase().padStart(4, '0');
  return `KAAM-${y}${m}${d}-${code}`;
}

exports.initiatePayment = onCall(async (request) => {
  const uid = requireAuth(request);
  await enforceRateLimit(uid, 'initiatePayment');
  const data = request.data || {};
  const jobId = asTrimmedString(data.jobId, 128);
  const method = asTrimmedString(data.method, 40).toLowerCase();
  const allowedMethods = ['stripe', 'jazzcash', 'easypaisa', 'bank_transfer', 'cash_on_completion'];
  if (!jobId) throw new HttpsError('invalid-argument', 'jobId is required.');
  if (!allowedMethods.includes(method)) {
    throw new HttpsError('invalid-argument', 'Invalid payment method.');
  }

  const jobRef = db.collection('jobs').doc(jobId);
  const now = Date.now();
  const result = await db.runTransaction(async (tx) => {
    const jobSnap = await tx.get(jobRef);
    if (!jobSnap.exists) throw new HttpsError('not-found', 'Job not found.');
    const job = jobSnap.data() || {};
    const clientId = String(job.clientId || job.ownerId || '');
    const workerId = String(job.workerId || '');
    const status = String(job.status || '');
    if (clientId !== uid) {
      throw new HttpsError('permission-denied', 'Only the job client can initiate payment.');
    }
    if (status === 'Cancelled') {
      throw new HttpsError('failed-precondition', 'Cannot pay for a cancelled job.');
    }
    const rawAmount = String(job.price || job.amount || '').replace(/rs\.?/i, '').trim();
    const parsedAmount = parseAmount(rawAmount);
    if (!parsedAmount) {
      throw new HttpsError('failed-precondition', 'Job amount is missing or invalid.');
    }

    const paymentId = `pay_${jobId}`;
    const paymentRef = db.collection('payments').doc(paymentId);
    const existing = await tx.get(paymentRef);
    if (existing.exists) {
      const ex = existing.data() || {};
      const exStatus = String(ex.status || '');
      if (exStatus === 'Paid' || exStatus === 'Refunded') {
        throw new HttpsError('already-exists', `Payment already exists with status: ${exStatus}.`);
      }
      return {
        ok: true,
        paymentId,
        receiptNumber: String(ex.receiptNumber || buildReceiptNumber(now, paymentId)),
        status: exStatus || 'Pending Verification',
        amount: String(ex.amount || parsedAmount.normalized),
        method: String(ex.method || method),
        idempotent: true,
        message: 'Existing payment record returned.',
      };
    }

    const gatewayConfigured = method === 'stripe' ? Boolean(process.env.STRIPE_SECRET_KEY) : false;
    // Live gateway intent creation goes here when STRIPE_SECRET_KEY / JazzCash /
    // PayFast credentials are configured in Firebase Secret Manager. Until then,
    // payments stay strictly unverified so no fake Paid state is ever recorded.
    const paymentStatus = method === 'cash_on_completion'
      ? 'Pending Cash Settlement'
      : (gatewayConfigured ? 'Awaiting Gateway Confirmation' : 'Pending Verification');
    const receiptNumber = buildReceiptNumber(now, `${jobId}${now}`);
    const taskTitle = asTrimmedString(String(job.taskTitle || job.title || 'Task'), 160);
    const workerName = asTrimmedString(String(job.workerName || 'Worker'), 80);

    tx.set(paymentRef, {
      paymentId,
      receiptNumber,
      jobId,
      taskId: String(job.taskId || ''),
      taskTitle,
      clientId: uid,
      workerId,
      workerName,
      amount: parsedAmount.normalized,
      amountValue: parsedAmount.num,
      currency: 'PKR',
      method,
      status: paymentStatus,
      refundStatus: 'none',
      gatewayConfigured,
      gatewayRef: null,
      verified: false,
      createdAt: now,
      updatedAt: now,
    });

    tx.set(db.collection('admin_logs').doc(), {
      action: 'payment_initiated',
      targetType: 'payment',
      targetId: paymentId,
      actorUid: uid,
      actorRole: 'client',
      createdAt: now,
      createdAtMs: now,
      meta: { jobId, method, amount: parsedAmount.normalized, status: paymentStatus },
    });

    return {
      ok: true,
      paymentId,
      receiptNumber,
      status: paymentStatus,
      amount: parsedAmount.normalized,
      method,
      gatewayConfigured,
      message: gatewayConfigured
        ? 'Payment initiated. Complete checkout to verify.'
        : 'Payment record created (awaiting verified gateway/admin confirmation).',
    };
  });

  return result;
});

exports.requestRefund = onCall(async (request) => {
  const uid = requireAuth(request);
  await enforceRateLimit(uid, 'requestRefund');
  const data = request.data || {};
  const paymentId = asTrimmedString(data.paymentId, 128);
  const reason = asTrimmedString(data.reason, 200);
  const details = asTrimmedString(data.details, 1500);
  if (!paymentId) throw new HttpsError('invalid-argument', 'paymentId is required.');
  if (!reason) throw new HttpsError('invalid-argument', 'reason is required.');

  const paymentRef = db.collection('payments').doc(paymentId);
  const now = Date.now();
  const result = await db.runTransaction(async (tx) => {
    const pSnap = await tx.get(paymentRef);
    if (!pSnap.exists) throw new HttpsError('not-found', 'Payment record not found.');
    const payment = pSnap.data() || {};
    if (String(payment.clientId || '') !== uid) {
      throw new HttpsError('permission-denied', 'Only the paying client can request a refund.');
    }
    if (String(payment.status || '') === 'Refunded') {
      throw new HttpsError('failed-precondition', 'This payment has already been refunded.');
    }
    const existingRefunds = await tx.get(
      db.collection('refundRequests')
        .where('paymentId', '==', paymentId)
        .where('status', 'in', ['open', 'reviewing'])
        .limit(1),
    );
    if (!existingRefunds.empty) {
      throw new HttpsError('already-exists', 'An active refund request already exists for this payment.');
    }

    const refundRef = db.collection('refundRequests').doc();
    tx.set(refundRef, {
      refundId: refundRef.id,
      paymentId,
      receiptNumber: String(payment.receiptNumber || ''),
      jobId: String(payment.jobId || ''),
      taskId: String(payment.taskId || ''),
      taskTitle: String(payment.taskTitle || ''),
      clientId: uid,
      workerId: String(payment.workerId || ''),
      amount: String(payment.amount || '0'),
      currency: String(payment.currency || 'PKR'),
      reason,
      details,
      status: 'open',
      resolution: '',
      createdAt: now,
      updatedAt: now,
    });

    tx.update(paymentRef, {
      refundStatus: 'requested',
      updatedAt: now,
    });

    tx.set(db.collection('admin_logs').doc(), {
      action: 'refund_requested',
      targetType: 'payment',
      targetId: paymentId,
      actorUid: uid,
      actorRole: 'client',
      createdAt: now,
      createdAtMs: now,
      meta: { refundId: refundRef.id, reason },
    });

    return {
      ok: true,
      refundId: refundRef.id,
      status: 'open',
      message: 'Refund request submitted for review.',
    };
  });

  return result;
});

exports.adminResolveRefund = onCall(async (request) => {
  const adminUid = requireAuth(request);
  await enforceRateLimit(adminUid, 'adminResolveRefund');
  const token = request.auth && request.auth.token ? request.auth.token : {};
  if (!isAdminToken(token)) throw new HttpsError('permission-denied', 'Admin access required.');

  const data = request.data || {};
  const refundId = asTrimmedString(data.refundId, 128);
  const status = asTrimmedString(data.status, 30).toLowerCase();
  const resolution = asTrimmedString(data.resolution, 1000);
  const allowed = ['reviewing', 'approved', 'refunded', 'rejected'];
  if (!refundId) throw new HttpsError('invalid-argument', 'refundId is required.');
  if (!allowed.includes(status)) throw new HttpsError('invalid-argument', 'Invalid status.');

  const refundRef = db.collection('refundRequests').doc(refundId);
  const now = Date.now();
  await db.runTransaction(async (tx) => {
    const rSnap = await tx.get(refundRef);
    if (!rSnap.exists) throw new HttpsError('not-found', 'Refund request not found.');
    const refund = rSnap.data() || {};
    const before = String(refund.status || 'open').toLowerCase();
    if (['refunded', 'rejected'].includes(before) && status !== before) {
      throw new HttpsError('failed-precondition', 'Closed refund requests cannot be reopened.');
    }
    const paymentId = String(refund.paymentId || '');
    const clientId = String(refund.clientId || '');

    tx.update(refundRef, {
      status,
      resolution,
      reviewedBy: adminUid,
      updatedAt: now,
    });

    if (paymentId) {
      const pRef = db.collection('payments').doc(paymentId);
      const pSnap = await tx.get(pRef);
      if (pSnap.exists) {
        const pPatch = { refundStatus: status, updatedAt: now };
        if (status === 'refunded') pPatch.status = 'Refunded';
        tx.update(pRef, pPatch);
      }
    }

    if (clientId) {
      const notifId = `refund_${refundId}_${status}`;
      tx.set(db.collection('notifications').doc(clientId).collection('items').doc(notifId), {
        type: 'payment_refund',
        title: `Refund request ${status}`,
        body: resolution || `Your refund request for "${refund.taskTitle || 'payment'}" is now ${status}.`,
        data: { type: 'payment_refund', refundId, paymentId, status },
        read: false,
        createdAt: now,
        updatedAt: now,
        recipientId: clientId,
        senderId: adminUid,
        eventType: 'refund.updated',
        eventKey: notifId,
      }, { merge: true });
    }
  });

  return { ok: true, refundId, status };
});

// =========================================================================
// WORKER WALLET & WITHDRAWALS (SERVER-AUTHORITATIVE, GENUINE VERIFIED ONLY)
// Available balance is strictly computed from verified earnings minus
// active/approved/paid withdrawal requests inside a Firestore transaction.
// =========================================================================
function parseNumericAmount(raw) {
  const cleaned = String(raw ?? '').replace(/rs\.?/gi, '').replace(/,/g, '').trim();
  const n = Number(cleaned);
  return Number.isFinite(n) && n > 0 ? n : 0;
}

function isVerifiedEarningStatus(status) {
  const s = String(status || '').trim().toLowerCase();
  return s === 'paid' || s === 'verified' || s === 'released';
}

exports.requestWithdrawal = onCall(async (request) => {
  const uid = requireAuth(request);
  await enforceRateLimit(uid, 'requestWithdrawal');
  const roleInfo = await getTrustedUserRole(uid);
  assertApprovedWorkerForOffer(roleInfo, request.auth && request.auth.token, roleInfo.data);

  const data = request.data || {};
  const amount = parseAmount(data.amount);
  const method = asTrimmedString(data.method, 40).toLowerCase();
  const accountTitle = asTrimmedString(data.accountTitle, 120);
  const accountNumber = asTrimmedString(data.accountNumber, 80);
  const allowedMethods = ['jazzcash', 'easypaisa', 'bank_transfer'];

  if (!amount) throw new HttpsError('invalid-argument', 'A valid withdrawal amount is required.');
  if (!allowedMethods.includes(method)) {
    throw new HttpsError('invalid-argument', 'Withdrawal method must be JazzCash, Easypaisa, or Bank Transfer.');
  }
  if (!accountTitle) throw new HttpsError('invalid-argument', 'Account title is required.');
  if (!accountNumber || accountNumber.length < 6) {
    throw new HttpsError('invalid-argument', 'Valid account number or IBAN is required.');
  }

  const now = Date.now();
  const result = await db.runTransaction(async (tx) => {
    const earningsSnap = await tx.get(db.collection('earnings').where('ownerId', '==', uid));
    const withdrawalsSnap = await tx.get(db.collection('withdrawals').where('workerId', '==', uid));

    let verifiedTotal = 0;
    for (const doc of earningsSnap.docs) {
      const e = doc.data() || {};
      const nested = (e.data && typeof e.data === 'object') ? e.data : {};
      const status = String(e.status || e.verificationStatus || nested.status || '');
      if (!isVerifiedEarningStatus(status)) continue;
      verifiedTotal += parseNumericAmount(e.amount ?? nested.amount);
    }

    let reservedOrPaid = 0;
    for (const doc of withdrawalsSnap.docs) {
      const w = doc.data() || {};
      const status = String(w.status || 'pending').trim().toLowerCase();
      if (['pending', 'reviewing', 'approved', 'paid'].includes(status)) {
        reservedOrPaid += parseNumericAmount(w.amountValue ?? w.amount);
      }
    }

    const availableBalance = Math.max(0, Math.round((verifiedTotal - reservedOrPaid) * 100) / 100);
    if (amount.num > availableBalance) {
      throw new HttpsError(
        'failed-precondition',
        `Insufficient available verified balance. Available: Rs. ${availableBalance}.`,
      );
    }

    const ref = db.collection('withdrawals').doc();
    const workerName = asTrimmedString(String((roleInfo.data && roleInfo.data.name) || 'Worker'), 80);
    tx.set(ref, {
      withdrawalId: ref.id,
      workerId: uid,
      workerName,
      amount: amount.normalized,
      amountValue: amount.num,
      currency: 'PKR',
      method,
      accountTitle,
      accountNumber,
      status: 'pending',
      payoutStatus: 'pending',
      payoutRef: null,
      resolution: '',
      createdAt: now,
      updatedAt: now,
    });

    tx.set(db.collection('admin_logs').doc(), {
      action: 'withdrawal_requested',
      targetType: 'withdrawal',
      targetId: ref.id,
      actorUid: uid,
      actorRole: 'worker',
      createdAt: now,
      createdAtMs: now,
      meta: { amount: amount.normalized, method, availableBefore: availableBalance },
    });

    return {
      ok: true,
      withdrawalId: ref.id,
      status: 'pending',
      amount: amount.normalized,
      availableBalance: Math.max(0, Math.round((availableBalance - amount.num) * 100) / 100),
      message: 'Withdrawal request submitted for admin review.',
    };
  });

  return result;
});

exports.adminResolveWithdrawal = onCall(async (request) => {
  const adminUid = requireAuth(request);
  await enforceRateLimit(adminUid, 'adminResolveWithdrawal');
  const token = request.auth && request.auth.token ? request.auth.token : {};
  if (!isAdminToken(token)) throw new HttpsError('permission-denied', 'Admin access required.');

  const data = request.data || {};
  const withdrawalId = asTrimmedString(data.withdrawalId, 128);
  const status = asTrimmedString(data.status, 30).toLowerCase();
  const payoutRef = asTrimmedString(data.payoutRef, 120);
  const resolution = asTrimmedString(data.resolution, 1000);
  const allowed = ['reviewing', 'approved', 'paid', 'rejected'];
  if (!withdrawalId) throw new HttpsError('invalid-argument', 'withdrawalId is required.');
  if (!allowed.includes(status)) throw new HttpsError('invalid-argument', 'Invalid withdrawal status.');
  if (status === 'rejected' && !resolution) {
    throw new HttpsError('invalid-argument', 'A reason is required when rejecting a withdrawal.');
  }

  const ref = db.collection('withdrawals').doc(withdrawalId);
  const now = Date.now();
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) throw new HttpsError('not-found', 'Withdrawal request not found.');
    const before = snap.data() || {};
    const prevStatus = String(before.status || 'pending').toLowerCase();
    if (['paid', 'rejected'].includes(prevStatus) && status !== prevStatus) {
      throw new HttpsError('failed-precondition', 'Closed withdrawal requests cannot be reopened.');
    }
    const workerId = String(before.workerId || '');
    tx.update(ref, {
      status,
      payoutStatus: status,
      payoutRef: payoutRef || before.payoutRef || null,
      resolution,
      reviewedBy: adminUid,
      reviewedAt: now,
      ...(status === 'paid' ? { paidAt: now } : {}),
      updatedAt: now,
    });
    tx.set(db.collection('admin_logs').doc(), {
      action: 'withdrawal_resolved',
      targetType: 'withdrawal',
      targetId: withdrawalId,
      actorUid: adminUid,
      actorRole: 'admin',
      createdAt: now,
      createdAtMs: now,
      meta: { from: prevStatus, to: status, payoutRef: payoutRef || null, resolution: resolution.slice(0, 500) },
    });
    if (workerId) {
      const notifId = `withdrawal_${withdrawalId}_${status}`;
      tx.set(db.collection('notifications').doc(workerId).collection('items').doc(notifId), {
        type: 'payment',
        title: `Withdrawal ${status}`,
        body: status === 'paid'
          ? `Your withdrawal of Rs. ${before.amount || '0'} has been paid${payoutRef ? ` (Ref: ${payoutRef})` : ''}.`
          : (resolution || `Your withdrawal request is now ${status}.`),
        data: {
          type: 'payment',
          withdrawalId,
          status,
          payoutRef: payoutRef || '',
        },
        read: false,
        audience: 'worker',
        createdAt: now,
        updatedAt: now,
        recipientId: workerId,
        senderId: adminUid,
        eventType: 'withdrawal.status',
        eventKey: notifId,
      }, { merge: true });
    }
  });

  return { ok: true, withdrawalId, status };
});

// =========================================================================
// NEW TASK PUSH NOTIFICATIONS FOR APPROVED WORKERS
// When an open mirror task is created, notify matching approved workers who
// have nearbyAlerts enabled. onNotificationCreated handles FCM dispatch.
// =========================================================================
exports.onOpenTaskCreated = onDocumentCreated(
  'tasks/{taskId}',
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const task = snap.data() || {};
    if (String(task.kind || '') !== 'open' || String(task.status || '') !== 'Open') return;
    const taskId = String(task.taskId || event.params.taskId.replace(/_open$/, ''));
    const ownerId = String(task.ownerId || '');
    const nested = (task.data && typeof task.data === 'object') ? task.data : {};
    const title = asTrimmedString(String(task.title || nested.title || 'New task'), 100);
    const category = String(task.category || nested.category || '').trim().toLowerCase();
    const location = String(task.location || nested.where || '').trim().toLowerCase();
    const price = String(nested.price || task.budget || '').trim();

    try {
      const workersSnap = await db.collection('users')
        .where('role', '==', 'worker')
        .where('workerApprovalStatus', '==', 'approved')
        .limit(100)
        .get();
      if (workersSnap.empty) return;
      const now = Date.now();
      const batch = db.batch();
      let count = 0;
      for (const doc of workersSnap.docs) {
        if (doc.id === ownerId) continue;
        if (count >= 40) break;
        const w = doc.data() || {};
        const acc = String(w.accountStatus || 'active').toLowerCase();
        if (['suspended', 'deleted', 'blocked', 'inactive', 'disabled'].includes(acc)) continue;
        if (w.workerApprovalReconcileRequired === true) continue;
        if (w.toggles && w.toggles.nearbyAlerts === false) continue;

        const wCity = String(w.city || '').trim().toLowerCase();
        const skills = Array.isArray(w.skills) ? w.skills.map((s) => String(s).toLowerCase()) : [];
        const cats = Array.isArray(w.serviceCategories) ? w.serviceCategories.map((s) => String(s).toLowerCase()) : [];
        const matchesSkill = !category || skills.some((s) => category.includes(s) || s.includes(category)) || cats.some((c) => category.includes(c) || c.includes(category));
        const matchesCity = !location || location === 'remote' || (wCity && (location.includes(wCity) || wCity.includes(location)));
        if (!matchesSkill && !matchesCity) continue;

        const notifId = `new_task_${taskId}`;
        const notifRef = db.collection('notifications').doc(doc.id).collection('items').doc(notifId);
        const bodyParts = [title];
        if (price && price !== '0') bodyParts.push(`Rs. ${price}`);
        if (location) bodyParts.push(String(nested.where || task.location || location));
        batch.set(notifRef, {
          type: 'task',
          title: 'New matching task available',
          body: bodyParts.join(' • '),
          data: {
            type: 'task',
            taskId,
            taskTitle: title,
            category: String(nested.category || task.category || ''),
            location: String(nested.where || task.location || ''),
          },
          read: false,
          audience: 'worker',
          createdAt: now,
          updatedAt: now,
          recipientId: doc.id,
          senderId: ownerId || 'system',
          eventType: 'task.created',
          eventKey: notifId,
        }, { merge: true });
        count++;
      }
      if (count > 0) await batch.commit();
    } catch (e) {
      console.error('onOpenTaskCreated failed:', {
        taskId,
        message: e && e.message ? e.message : String(e),
      });
    }
  },
);

// =========================================================================
// FCM PUSH NOTIFICATIONS DISPATCH
// Automatically delivers push notifications when backend notifications or
// chat messages are created in Firestore. Cleans up invalid tokens.
// =========================================================================
function stringifyDataMap(input) {
  const out = {};
  if (!input || typeof input !== 'object') return out;
  for (const [k, v] of Object.entries(input)) {
    if (v === undefined || v === null) continue;
    out[String(k)] = typeof v === 'string' ? v : String(v);
  }
  return out;
}

async function sendPushToUser(recipientId, { title, body, data }) {
  const uid = asTrimmedString(String(recipientId || ''), 128);
  if (!uid) return { sent: 0, skipped: 'missing_uid' };
  const userRef = db.collection('users').doc(uid);
  const userSnap = await userRef.get();
  if (!userSnap.exists) return { sent: 0, skipped: 'user_not_found' };
  const user = userSnap.data() || {};
  if (user.toggles && user.toggles.pushNotifications === false) {
    return { sent: 0, skipped: 'opted_out' };
  }
  const tokenSet = new Set();
  if (Array.isArray(user.fcmTokens)) {
    for (const t of user.fcmTokens) {
      if (typeof t === 'string' && t.trim()) tokenSet.add(t.trim());
    }
  }
  if (typeof user.lastFcmToken === 'string' && user.lastFcmToken.trim()) {
    tokenSet.add(user.lastFcmToken.trim());
  }
  const tokens = Array.from(tokenSet);
  if (tokens.length === 0) return { sent: 0, skipped: 'no_tokens' };

  const message = {
    tokens,
    notification: {
      title: asTrimmedString(String(title || 'KAAM'), 120) || 'KAAM',
      body: asTrimmedString(String(body || ''), 240),
    },
    data: stringifyDataMap({
      ...data,
      title: title || 'KAAM',
      body: body || '',
    }),
    android: {
      priority: 'high',
      notification: { channelId: 'kaam_notifications', sound: 'default' },
    },
    apns: {
      payload: { aps: { sound: 'default' } },
    },
  };

  const resp = await admin.messaging().sendEachForMulticast(message);
  const staleTokens = [];
  resp.responses.forEach((r, idx) => {
    if (!r.success && r.error) {
      const code = r.error.code || '';
      if (
        code === 'messaging/registration-token-not-registered' ||
        code === 'messaging/invalid-registration-token'
      ) {
        staleTokens.push(tokens[idx]);
      }
    }
  });
  if (staleTokens.length > 0) {
    const patch = {
      fcmTokens: admin.firestore.FieldValue.arrayRemove(...staleTokens),
      updatedAt: Date.now(),
    };
    if (staleTokens.includes(user.lastFcmToken)) {
      patch.lastFcmToken = null;
    }
    await userRef.set(patch, { merge: true }).catch(() => {});
  }
  return { sent: resp.successCount, failed: resp.failureCount, cleaned: staleTokens.length };
}

exports.onNotificationCreated = onDocumentCreated(
  'notifications/{userId}/items/{itemId}',
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const recipientId = event.params.userId;
    const item = snap.data() || {};
    const nested = (item.data && typeof item.data === 'object') ? item.data : {};
    const title = item.title || nested.title || 'New notification';
    const body = item.body || nested.body || '';
    const type = item.type || nested.type || 'general';
    try {
      await sendPushToUser(recipientId, {
        title,
        body,
        data: {
          type,
          notificationId: event.params.itemId,
          taskId: nested.taskId || '',
          taskTitle: nested.taskTitle || '',
          jobId: nested.jobId || '',
          offerId: nested.offerId || '',
          senderId: item.senderId || nested.senderId || '',
          target: nested.target || nested.taskTitle || '',
        },
      });
    } catch (e) {
      console.error('onNotificationCreated push failed:', {
        recipientId,
        itemId: event.params.itemId,
        message: e && e.message ? e.message : String(e),
      });
    }
  },
);

exports.onChatMessageCreated = onDocumentCreated(
  'chats/{chatId}/messages/{messageId}',
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const chatId = event.params.chatId;
    const msg = snap.data() || {};
    const senderId = String(msg.senderId || '').trim();
    if (!senderId) return;
    try {
      const chatSnap = await db.collection('chats').doc(chatId).get();
      if (!chatSnap.exists) return;
      const chat = chatSnap.data() || {};
      const participants = Array.isArray(chat.participants) ? chat.participants : [];
      const recipientId = participants.find((p) => String(p) !== senderId);
      if (!recipientId) return;

      const senderSnap = await db.collection('users').doc(senderId).get();
      const senderName = senderSnap.exists
        ? asTrimmedString(String((senderSnap.data() || {}).name || ''), 60) || 'New message'
        : 'New message';

      const msgType = String(msg.type || 'text');
      const body = msgType === 'image'
        ? (asTrimmedString(String(msg.text || ''), 120) || '📷 Sent a photo')
        : (asTrimmedString(String(msg.text || (msg.data && msg.data.text) || ''), 160) || 'Sent a message');

      await sendPushToUser(recipientId, {
        title: senderName,
        body,
        data: {
          type: 'message',
          chatId,
          senderId,
          senderName,
          target: senderName,
        },
      });
    } catch (e) {
      console.error('onChatMessageCreated push failed:', {
        chatId,
        messageId: event.params.messageId,
        message: e && e.message ? e.message : String(e),
      });
    }
  },
);
