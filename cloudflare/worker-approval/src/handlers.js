import { getDocument, beginTransaction, commitTransaction, rollbackTransaction, writeSet, lookupAuthUser, setAuthCustomClaims } from './firestore_rest.js';
import { requiredEnv } from './firebase_auth.js';
import { randomId } from './crypto.js';

export class HttpError extends Error {
  constructor(status, code, message, details = null) {
    super(message);
    this.status = status;
    this.code = code;
    this.details = details;
  }
}

export function json(data, status = 200, extraHeaders = {}) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { 'content-type': 'application/json; charset=utf-8', ...extraHeaders },
  });
}

export function errResponse(e) {
  if (e instanceof HttpError) {
    return json({ ok: false, error: { code: e.code, message: e.message, details: e.details } }, e.status);
  }
  const msg = String(e && e.message ? e.message : e);
  return json({ ok: false, error: { code: 'internal', message: 'Internal server error.' } }, 500);
}

export function asTrimmedString(value, max = 500) {
  if (typeof value !== 'string') return '';
  const trimmed = value.trim();
  return trimmed.length > max ? trimmed.slice(0, max) : trimmed;
}

export function requireAuthUser(authPayload) {
  const uid = authPayload && typeof authPayload.sub === 'string' ? authPayload.sub : '';
  if (!uid) throw new HttpError(401, 'unauthenticated', 'Authentication required.');
  return { uid, token: authPayload };
}

export function isAdminToken(token) {
  return !!(token && token.admin === true);
}

export function normalizeStatus(v) { return String(v || '').trim().toLowerCase(); }

export function nowMs() { return Date.now(); }

export function parseAmount(value) {
  const raw = typeof value === 'number' ? String(value) : String(value || '');
  const cleaned = raw.replace(/,/g, '').trim();
  if (!/^\d+(\.\d{1,2})?$/.test(cleaned)) return null;
  const num = Number(cleaned);
  if (!Number.isFinite(num) || num <= 0 || num > 100000000) return null;
  return { num, normalized: cleaned };
}

export function isTaskOpenStatus(status) {
  return normalizeStatus(status || 'Open') === 'open';
}

export function deterministicOfferId(taskId, workerId) {
  return `offer_${taskId}_${workerId}`;
}

export function approvalActionToStatus(action) {
  switch (action) {
    case 'approve': return 'approved';
    case 'reject': return 'rejected';
    case 'reset': return 'not_requested';
    default: return '';
  }
}

export function isIdempotentApprovalNoop(currentStatus, action) {
  const cur = normalizeStatus(currentStatus) || 'not_requested';
  if (action === 'approve' && cur === 'approved') return true;
  if (action === 'reject' && cur === 'rejected') return true;
  if (action === 'reset' && (cur === 'not_requested' || cur === '')) return true;
  return false;
}

async function getUserDoc(env, uid, tx = null) {
  const snap = await getDocument(env, `users/${uid}`, tx);
  return { exists: !!snap, data: snap ? snap.fields : null, snap };
}

function ensureAdmin(token) {
  if (!isAdminToken(token)) throw new HttpError(403, 'permission-denied', 'Admin access required.');
}

function isSuspendedLike(accountStatus) {
  return ['suspended', 'deleted', 'blocked', 'inactive', 'disabled'].includes(normalizeStatus(accountStatus || 'active'));
}

function rateLimitConfig(action) {
  // Conservative defaults matching functions/index.js.
  const m = {
    requestWorkerVerification: { max: 5, windowMs: 10 * 60_000 },
    setWorkerApproval: { max: 60, windowMs: 60_000 },
    reconcileWorkerApproval: { max: 60, windowMs: 60_000 },
    submitOffer: { max: 60, windowMs: 60_000 },
    acceptOffer: { max: 20, windowMs: 60_000 },
    adminReviewTask: { max: 60, windowMs: 60_000 },
  };
  return m[action];
}

export async function enforceRateLimit(env, uid, action) {
  const cfg = rateLimitConfig(action);
  if (!cfg) return;
  const now = nowMs();
  const windowStart = Math.floor(now / cfg.windowMs) * cfg.windowMs;
  const docId = `${uid}_${action}_${windowStart}`;
  const path = `rate_limits/${docId}`;
  for (let attempt = 0; attempt < 3; attempt++) {
    const tx = await beginTransaction(env);
    try {
      const snap = await getDocument(env, path, tx);
      const count = snap ? Number(snap.fields.count || 0) : 0;
      if (count >= cfg.max) {
        await rollbackTransaction(env, tx);
        throw new HttpError(429, 'resource-exhausted', `Rate limit exceeded for ${action}. Please try again later.`);
      }
      await commitTransaction(env, tx, [writeSet(env, path, {
        uid, action, windowStart, windowMs: cfg.windowMs, count: count + 1, updatedAt: now, expiresAt: windowStart + (cfg.windowMs * 2),
      })]);
      return;
    } catch (e) {
      await rollbackTransaction(env, tx);
      if (e instanceof HttpError) throw e;
      // contention / transient; retry
      if (attempt === 2) throw e;
    }
  }
}

async function recordApprovalError(env, meta) {
  const now = nowMs();
  const id = `worker_approval_error_${String(meta.targetUserId || 'unknown')}_${now}_${randomId(6)}`;
  const tx = await beginTransaction(env);
  try {
    await commitTransaction(env, tx, [writeSet(env, `admin_logs/${id}`, {
      action: 'worker_approval_error',
      targetType: 'user',
      targetId: meta.targetUserId || null,
      actorUid: meta.actorUid || null,
      actorRole: 'admin',
      createdAtMs: now,
      meta: { ...meta, visibleToAdmin: true, requiresReconciliation: true },
    })]);
  } catch (e) {
    await rollbackTransaction(env, tx);
  }
}

async function notifyUserVerificationStatus(env, { targetUserId, senderId, status, reason, eventType, title }) {
  const now = nowMs();
  const notificationId = `worker_approval_${targetUserId}_${status}`;
  const body = reason ? `Status: ${status}. Reason: ${reason}` : `Your worker verification status is now ${status}.`;
  const tx = await beginTransaction(env);
  try {
    await commitTransaction(env, tx, [writeSet(env, `notifications/${targetUserId}/items/${notificationId}`, {
      type: 'verification',
      title,
      body,
      data: { type: 'verification', title, body, time: 'Just now', status, ...(reason ? { reason } : {}) },
      read: false,
      audience: 'worker',
      senderId,
      recipientId: targetUserId,
      eventType,
      eventKey: notificationId,
      createdAt: now,
      updatedAt: now,
    })]);
  } catch (e) {
    await rollbackTransaction(env, tx);
    throw e;
  }
}

export async function handleRequestWorkerVerification(env, authPayload) {
  const { uid, token } = requireAuthUser(authPayload);
  await enforceRateLimit(env, uid, 'requestWorkerVerification');
  if (isAdminToken(token)) throw new HttpError(403, 'permission-denied', 'Admin accounts cannot request worker verification.');
  const roleInfo = await getUserDoc(env, uid);
  if (!roleInfo.exists) throw new HttpError(400, 'failed-precondition', 'User profile not found.');
  if (normalizeStatus(roleInfo.data.role) !== 'worker') throw new HttpError(403, 'permission-denied', 'Only worker accounts can request worker verification.');

  const now = nowMs();
  const tx = await beginTransaction(env);
  try {
    const snap = await getDocument(env, `users/${uid}`, tx);
    if (!snap) throw new HttpError(400, 'failed-precondition', 'User profile not found.');
    const data = snap.fields || {};
    const role = normalizeStatus(data.role);
    if (role !== 'worker') throw new HttpError(403, 'permission-denied', 'Only worker accounts can request worker verification.');
    if (isSuspendedLike(data.accountStatus || 'active')) {
      throw new HttpError(403, 'permission-denied', 'Suspended or inactive accounts cannot request worker verification.');
    }
    const current = normalizeStatus(data.workerApprovalStatus) || 'not_requested';
    if (current === 'approved') {
      await rollbackTransaction(env, tx);
      return { ok: true, status: 'approved', message: 'Worker account is already approved.' };
    }
    if (current === 'pending') {
      await rollbackTransaction(env, tx);
      return { ok: true, status: 'pending', message: 'Worker verification request is already pending.' };
    }
    await commitTransaction(env, tx, [
      writeSet(env, `users/${uid}`, {
        ...data,
        workerApprovalStatus: 'pending',
        workerApprovalRequestedAt: now,
        workerApprovalUpdatedAt: now,
        verificationStatus: 'pending',
        updatedAt: now,
      }),
      writeSet(env, `admin_logs/worker_request_${uid}_${now}`, {
        action: 'worker_verification_requested',
        targetType: 'user',
        targetId: uid,
        actorUid: uid,
        actorRole: 'worker',
        createdAtMs: now,
        meta: { previousStatus: current, newStatus: 'pending' },
      }),
    ]);
    return { ok: true, status: 'pending', message: 'Worker verification request submitted for admin review.' };
  } catch (e) {
    await rollbackTransaction(env, tx);
    throw e;
  }
}

export async function handleSetWorkerApproval(env, authPayload, body) {
  const { uid: adminUid, token } = requireAuthUser(authPayload);
  await enforceRateLimit(env, adminUid, 'setWorkerApproval');
  ensureAdmin(token);

  const targetUserId = asTrimmedString(body?.targetUserId, 128);
  const action = asTrimmedString(body?.action, 20).toLowerCase();
  const reason = asTrimmedString(body?.reason, 500);

  if (!targetUserId) throw new HttpError(400, 'invalid-argument', 'targetUserId is required.');
  if (!['approve', 'reject', 'reset'].includes(action)) {
    throw new HttpError(400, 'invalid-argument', 'action must be approve, reject, or reset.');
  }
  if (action === 'reject' && !reason) {
    throw new HttpError(400, 'invalid-argument', 'A rejection reason is required.');
  }
  if (targetUserId === adminUid) {
    throw new HttpError(400, 'failed-precondition', 'You cannot review your own account.');
  }

  const targetRef = `users/${targetUserId}`;
  const targetSnap = await getDocument(env, targetRef);
  if (!targetSnap) throw new HttpError(404, 'not-found', 'Target user not found.');
  const target = targetSnap.fields || {};
  const targetRole = normalizeStatus(target.role);
  if (targetRole !== 'worker') {
    throw new HttpError(400, 'failed-precondition', 'Target user is not a worker applicant/account.');
  }

  const currentStatus = normalizeStatus(target.workerApprovalStatus) || 'not_requested';
  const newStatus = approvalActionToStatus(action);
  if (!newStatus) throw new HttpError(400, 'invalid-argument', 'Unsupported approval action.');
  const approved = action === 'approve';
  const shouldHaveWorkerClaim = approved === true;

  const currentReconcileRequired = target.workerApprovalReconcileRequired === true;
  if (isIdempotentApprovalNoop(currentStatus, action) && !currentReconcileRequired) {
    return { ok: true, targetUserId, status: newStatus, workerApproved: approved, idempotent: true };
  }

  const allowed = (
    (action === 'approve' && ['pending', 'not_requested', 'rejected'].includes(currentStatus)) ||
    (action === 'reject' && ['pending', 'approved', 'not_requested'].includes(currentStatus)) ||
    (action === 'reset' && ['approved', 'pending', 'rejected', 'not_requested'].includes(currentStatus))
  );
  if (!allowed) {
    throw new HttpError(400, 'failed-precondition', `Invalid approval transition: ${currentStatus} -> ${newStatus}.`);
  }

  const now = nowMs();
  let userRecord;
  try {
    userRecord = await lookupAuthUser(env, targetUserId);
  } catch (e) {
    const code = String(e && e.code || '');
    if (code.includes('USER_NOT_FOUND') || (e && e.status === 404)) {
      throw new HttpError(404, 'not-found', 'Target Firebase Auth account was not found. Cannot update worker approval.');
    }
    console.error('setWorkerApproval: failed to load target auth user', { targetUserId, actorUid: adminUid, message: String(e && e.message || e) });
    throw new HttpError(500, 'internal', 'Failed to load target authentication record for worker approval.');
  }
  if (!userRecord) {
    throw new HttpError(404, 'not-found', 'Target Firebase Auth account was not found. Cannot update worker approval.');
  }
  const existingClaims = (userRecord && userRecord.customClaims) ? userRecord.customClaims : {};
  if (existingClaims.admin === true) {
    throw new HttpError(400, 'failed-precondition', 'Admin account cannot be modified as worker applicant.');
  }

  const opId = `worker_approval_op_${targetUserId}_${now}_${randomId(8)}`;
  const logId = `worker_approval_${targetUserId}_${action}_${currentStatus}_${newStatus}_${now}`;
  let firestoreCommitted = false;
  try {
    const tx = await beginTransaction(env);
    try {
      const freshSnap = await getDocument(env, targetRef, tx);
      if (!freshSnap) throw new HttpError(404, 'not-found', 'Target user not found.');
      const fresh = freshSnap.fields || {};
      const freshRole = normalizeStatus(fresh.role);
      if (freshRole !== 'worker') {
        throw new HttpError(400, 'failed-precondition', 'Target user is not a worker applicant/account.');
      }
      const freshStatus = normalizeStatus(fresh.workerApprovalStatus) || 'not_requested';
      if (freshStatus !== currentStatus) {
        throw new HttpError(409, 'aborted', `Approval state changed (${freshStatus}). Retry.`);
      }
      const updatedUser = {
        ...fresh,
        workerApprovalStatus: newStatus,
        verificationStatus: newStatus,
        workerApproved: shouldHaveWorkerClaim,
        workerApprovalUpdatedAt: now,
        workerApprovalReviewedAt: now,
        workerApprovalReviewedBy: adminUid,
        workerApprovalReason: reason || null,
        workerApprovalReconcileRequired: true,
        workerApprovalOpId: opId,
        ...(approved ? { workerApprovedAt: now, workerRejectedAt: null } : {}),
        ...(action === 'reject' ? { workerRejectedAt: now } : {}),
        ...(action === 'reset' ? { workerRejectedAt: null } : {}),
        updatedAt: now,
      };
      const audit = {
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
      };
      await commitTransaction(env, tx, [
        writeSet(env, targetRef, updatedUser),
        writeSet(env, `admin_logs/${logId}`, audit),
      ]);
      firestoreCommitted = true;
    } catch (e) {
      await rollbackTransaction(env, tx);
      throw e;
    }

    const nextClaims = { ...existingClaims, workerApproved: shouldHaveWorkerClaim };
    if (existingClaims.admin === true) nextClaims.admin = true;
    await setAuthCustomClaims(env, targetUserId, nextClaims);

    const verifiedUser = await lookupAuthUser(env, targetUserId);
    const verifiedClaims = (verifiedUser && verifiedUser.customClaims) ? verifiedUser.customClaims : {};
    const claimMatches = verifiedClaims.workerApproved === shouldHaveWorkerClaim;
    if (!claimMatches) {
      throw new Error('Post-claim verification failed: workerApproved claim mismatch.');
    }

    const tx2 = await beginTransaction(env);
    try {
      const snap = await getDocument(env, targetRef, tx2);
      if (!snap) throw new HttpError(404, 'not-found', 'Target user not found.');
      const cur = snap.fields || {};
      const curStatus = normalizeStatus(cur.workerApprovalStatus) || 'not_requested';
      const curOp = String(cur.workerApprovalOpId || '');
      if (curOp !== opId) {
        throw new HttpError(409, 'aborted', 'Worker approval state changed by another operation; reconciliation required.');
      }
      if (curStatus !== newStatus) {
        throw new HttpError(409, 'aborted', 'Worker approval status changed before barrier clear; reconciliation required.');
      }
      await commitTransaction(env, tx2, [writeSet(env, targetRef, {
        ...cur,
        workerApprovalReconcileRequired: false,
        workerApprovalUpdatedAt: nowMs(),
        updatedAt: nowMs(),
      })]);
    } catch (e) {
      await rollbackTransaction(env, tx2);
      throw e;
    }
  } catch (e) {
    if (firestoreCommitted) {
      try {
        await recordApprovalError(env, {
          targetUserId, actorUid: adminUid, action, previousStatus: currentStatus, intendedStatus: newStatus,
          firestoreCommitted: true, claimUpdateOrVerificationFailed: true, reconcileRequired: true, opId,
          originalError: String(e && e.message ? e.message : e),
        });
      } catch (_) {}
      // Best effort: ensure barrier remains true.
      try {
        const txb = await beginTransaction(env);
        try {
          const snap = await getDocument(env, targetRef, txb);
          if (snap) {
            const cur = snap.fields || {};
            await commitTransaction(env, txb, [writeSet(env, targetRef, { ...cur, workerApprovalReconcileRequired: true, workerApprovalUpdatedAt: nowMs(), workerApprovalOpId: opId, updatedAt: nowMs() })]);
          } else {
            await rollbackTransaction(env, txb);
          }
        } catch (_) { await rollbackTransaction(env, txb); }
      } catch (_) {}
      if (e instanceof HttpError) throw e;
      throw new HttpError(409, 'aborted', 'Approval update incomplete; reconciliation required. Worker access remains denied until reconciled.');
    }
    throw e;
  }

  const title = action === 'approve'
    ? 'Your worker account was approved'
    : (action === 'reject' ? 'Your worker verification was rejected' : 'Your worker verification status was reset');
  const eventType = action === 'approve' ? 'worker.approved' : (action === 'reject' ? 'worker.rejected' : 'worker.reset');
  try {
    await notifyUserVerificationStatus(env, { targetUserId, senderId: adminUid, status: newStatus, reason, eventType, title });
  } catch (_) {
    // Notification failure does not grant privileges.
  }

  return { ok: true, targetUserId, status: newStatus, workerApproved: shouldHaveWorkerClaim, previousStatus: currentStatus, idempotent: false };
}

export async function handleReconcileWorkerApproval(env, authPayload, body) {
  const { uid: adminUid, token } = requireAuthUser(authPayload);
  await enforceRateLimit(env, adminUid, 'reconcileWorkerApproval');
  ensureAdmin(token);
  const targetUserId = asTrimmedString(body?.targetUserId, 128);
  if (!targetUserId) throw new HttpError(400, 'invalid-argument', 'targetUserId is required.');
  if (targetUserId === adminUid) throw new HttpError(400, 'failed-precondition', 'You cannot reconcile your own account.');

  const targetRef = `users/${targetUserId}`;
  const targetSnap = await getDocument(env, targetRef);
  if (!targetSnap) throw new HttpError(404, 'not-found', 'Target user not found.');
  const target = targetSnap.fields || {};
  const role = normalizeStatus(target.role);
  if (role !== 'worker') throw new HttpError(400, 'failed-precondition', 'Target user is not a worker applicant/account.');

  const status = normalizeStatus(target.workerApprovalStatus) || 'not_requested';
  const shouldHaveWorkerClaim = status === 'approved';
  const reconcileRequired = target.workerApprovalReconcileRequired === true;
  const opId = String(target.workerApprovalOpId || '');

  let userRecord;
  try {
    userRecord = await lookupAuthUser(env, targetUserId);
  } catch (e) {
    const code = String(e && e.code || '');
    if (code.includes('USER_NOT_FOUND') || (e && e.status === 404)) {
      throw new HttpError(404, 'not-found', 'Target Firebase Auth account was not found. Cannot reconcile worker approval.');
    }
    console.error('reconcileWorkerApproval: failed to load target auth user', { targetUserId, actorUid: adminUid, message: String(e && e.message || e) });
    throw new HttpError(500, 'internal', 'Failed to load target authentication record for reconciliation.');
  }
  if (!userRecord) throw new HttpError(404, 'not-found', 'Target Firebase Auth account was not found. Cannot reconcile worker approval.');
  const existingClaims = (userRecord && userRecord.customClaims) ? userRecord.customClaims : {};
  if (existingClaims.admin === true) throw new HttpError(400, 'failed-precondition', 'Admin account cannot be modified as worker applicant.');

  const claimMatches = existingClaims.workerApproved === shouldHaveWorkerClaim;
  if (!reconcileRequired && claimMatches) {
    return { ok: true, targetUserId, status, workerApproved: shouldHaveWorkerClaim, reconciled: true, idempotent: true };
  }

  const nextClaims = { ...existingClaims, workerApproved: shouldHaveWorkerClaim };
  await setAuthCustomClaims(env, targetUserId, nextClaims);

  let verifiedUser;
  try {
    verifiedUser = await lookupAuthUser(env, targetUserId);
  } catch (e) {
    try { await recordApprovalError(env, { targetUserId, actorUid: adminUid, action: 'reconcile', intendedStatus: status, reconcileRequired: true, claimVerificationReadFailed: true, originalError: String(e && e.message || e) }); } catch (_) {}
    throw new HttpError(409, 'aborted', 'Reconciliation could not verify claim update; worker access remains denied.');
  }
  const verifiedClaims = (verifiedUser && verifiedUser.customClaims) ? verifiedUser.customClaims : {};
  if (verifiedClaims.workerApproved !== shouldHaveWorkerClaim) {
    try { await recordApprovalError(env, { targetUserId, actorUid: adminUid, action: 'reconcile', intendedStatus: status, reconcileRequired: true, claimVerificationFailed: true }); } catch (_) {}
    throw new HttpError(409, 'aborted', 'Reconciliation failed claim verification; worker access remains denied.');
  }

  const now = nowMs();
  const tx = await beginTransaction(env);
  try {
    const snap = await getDocument(env, targetRef, tx);
    if (!snap) throw new HttpError(404, 'not-found', 'Target user not found.');
    const cur = snap.fields || {};
    const curRole = normalizeStatus(cur.role);
    if (curRole !== 'worker') throw new HttpError(400, 'failed-precondition', 'Target user is not a worker applicant/account.');
    const curStatus = normalizeStatus(cur.workerApprovalStatus) || 'not_requested';
    const curOp = String(cur.workerApprovalOpId || '');
    if (opId && curOp && opId !== curOp) {
      throw new HttpError(409, 'aborted', 'Worker approval changed by another operation; retry reconciliation.');
    }
    if (curStatus !== status) {
      throw new HttpError(409, 'aborted', 'Worker approval status changed during reconciliation; retry.');
    }
    await commitTransaction(env, tx, [
      writeSet(env, targetRef, { ...cur, workerApproved: shouldHaveWorkerClaim, workerApprovalReconcileRequired: false, workerApprovalUpdatedAt: now, workerApprovalReviewedBy: adminUid, updatedAt: now }),
      writeSet(env, `admin_logs/worker_approval_reconcile_${targetUserId}_${now}_${randomId(6)}`, {
        action: 'worker_approval_reconciled', targetType: 'user', targetId: targetUserId, actorUid: adminUid, actorRole: 'admin', createdAtMs: now,
        meta: { status, claimWorkerApproved: shouldHaveWorkerClaim, opId: opId || null },
      }),
    ]);
  } catch (e) {
    await rollbackTransaction(env, tx);
    try { await recordApprovalError(env, { targetUserId, actorUid: adminUid, action: 'reconcile', intendedStatus: status, reconcileRequired: true, firestoreClearFailed: true, originalError: String(e && e.message || e) }); } catch (_) {}
    if (e instanceof HttpError) throw e;
    throw new HttpError(409, 'aborted', 'Reconciliation failed; worker access remains denied.');
  }
  return { ok: true, targetUserId, status, workerApproved: shouldHaveWorkerClaim, reconciled: true, idempotent: false };
}

export async function handleAdminReviewTask(env, authPayload, body) {
  const { uid: adminUid, token } = requireAuthUser(authPayload);
  await enforceRateLimit(env, adminUid, 'adminReviewTask');
  ensureAdmin(token);

  const taskId = asTrimmedString(body?.taskId, 128);
  const action = asTrimmedString(body?.action, 20).toLowerCase();
  const reason = asTrimmedString(body?.reason, 1000);
  if (!taskId) throw new HttpError(400, 'invalid-argument', 'taskId is required.');
  if (!['approve', 'reject'].includes(action)) throw new HttpError(400, 'invalid-argument', 'action must be approve or reject.');
  if (action === 'reject' && !reason) throw new HttpError(400, 'invalid-argument', 'reason is required when rejecting a task.');

  const now = nowMs();
  const tx = await beginTransaction(env);
  try {
    const snap = await getDocument(env, `tasks/${taskId}`, tx);
    if (!snap) throw new HttpError(404, 'not-found', 'Task not found.');
    const task = snap.fields || {};
    const status = String(task.status || '').trim();
    if (status !== 'Pending Admin Approval') {
      throw new HttpError(400, 'failed-precondition', `Task cannot be reviewed from status: ${status || 'unknown'}.`);
    }

    const ownerId = asTrimmedString(String(task.ownerId || task.clientId || ''), 128);
    const nextStatus = action === 'approve' ? 'Open' : 'Rejected';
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

    const writes = [writeSet(env, `tasks/${taskId}`, { ...task, ...patch })];

    if (action === 'approve') {
      const taskData = (task.data && typeof task.data === 'object' && !Array.isArray(task.data)) ? task.data : {};
      const title = String(task.title || taskData.title || 'Task');
      writes.push(writeSet(env, `tasks/${taskId}_open`, {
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
      }));
    }

    writes.push(writeSet(env, `admin_logs/task_review_${taskId}_${action}_${now}_${randomId(6)}`, {
      action: action === 'approve' ? 'task_approved' : 'task_rejected',
      targetType: 'task',
      targetId: taskId,
      meta: { from: status, to: nextStatus, reason: reason.slice(0, 500) },
      adminUid,
      adminEmail: (token && token.email) || null,
      createdAt: now,
      createdAtMs: now,
    }));

    if (ownerId) {
      const notifId = `task_review_${taskId}_${nextStatus}_${now}`;
      writes.push(writeSet(env, `notifications/${ownerId}/items/${notifId}`, {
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
      }));
    }

    await commitTransaction(env, tx, writes);
    return { ok: true, taskId, status: nextStatus };
  } catch (e) {
    await rollbackTransaction(env, tx);
    throw e;
  }
}

function assertApprovedWorkerForOffer(roleInfo, token, userData) {
  if (isAdminToken(token)) {
    throw new HttpError(403, 'permission-denied', 'Admin accounts cannot submit worker offers.');
  }
  const role = normalizeStatus(roleInfo?.data?.role);
  if (role !== 'worker') {
    throw new HttpError(403, 'permission-denied', 'Only approved worker accounts can submit offers.');
  }
  if (!roleInfo.exists) {
    throw new HttpError(400, 'failed-precondition', 'User profile not found.');
  }
  const accountStatus = normalizeStatus((userData && userData.accountStatus) || 'active');
  if (isSuspendedLike(accountStatus)) {
    throw new HttpError(403, 'permission-denied', 'Worker account is not active.');
  }
  if (userData && userData.canAcceptTasks === false) {
    throw new HttpError(403, 'permission-denied', 'Worker account is not approved by admin.');
  }
  const claimApproved = token && token.workerApproved === true;
  const trustedDocStatus = normalizeStatus((userData && userData.workerApprovalStatus) || '');
  const trustedDocApproved = trustedDocStatus === 'approved';
  const reconcileRequired = userData && userData.workerApprovalReconcileRequired === true;
  if (trustedDocStatus === 'rejected' || trustedDocStatus === 'pending' || trustedDocStatus === 'not_requested' || trustedDocStatus === '' || !trustedDocApproved) {
    throw new HttpError(403, 'permission-denied', 'Worker account is not approved by admin.');
  }
  if (reconcileRequired) {
    throw new HttpError(403, 'permission-denied', 'Worker approval state requires reconciliation. Contact admin.');
  }
  if (!claimApproved) {
    throw new HttpError(403, 'permission-denied', 'Worker approval state is inconsistent. Please sign in again or contact admin.');
  }
}

export async function handleSubmitOffer(env, authPayload, body) {
  const { uid, token } = requireAuthUser(authPayload);
  await enforceRateLimit(env, uid, 'submitOffer');
  const taskId = asTrimmedString(body?.taskId, 120);
  const workerName = asTrimmedString(body?.workerName, 80) || 'Worker';
  const message = asTrimmedString(body?.message, 1000);
  const amount = parseAmount(body?.price ?? body?.amount);
  if (!taskId) throw new HttpError(400, 'invalid-argument', 'taskId is required.');
  if (!amount) throw new HttpError(400, 'invalid-argument', 'A valid offer amount is required.');
  if (!message || message.length < 10) throw new HttpError(400, 'invalid-argument', 'Offer message must be at least 10 characters.');

  const roleInfo = await getUserDoc(env, uid);
  assertApprovedWorkerForOffer(roleInfo, token, roleInfo.data);

  // Read task (common path: canonical doc id == taskId)
  let taskSnap = await getDocument(env, `tasks/${taskId}`);
  let taskData = taskSnap ? taskSnap.fields : null;
  if (!taskSnap || normalizeStatus(taskData?.kind) === 'open') {
    // fallback to open mirror for owner/title recovery only
    const openSnap = await getDocument(env, `tasks/${taskId}_open`);
    if (!taskSnap && openSnap) { taskSnap = openSnap; taskData = openSnap.fields || {}; }
  }
  if (!taskSnap || !taskData) throw new HttpError(404, 'not-found', 'Task not found.');

  const taskOwnerId = String(taskData.ownerId || '');
  const taskTitle = asTrimmedString(String(taskData.title || (taskData.data && taskData.data.title) || ''), 200);
  const taskStatus = String(taskData.status || (taskData.data && taskData.data.status) || 'Open');
  if (!taskOwnerId) throw new HttpError(400, 'failed-precondition', 'Task owner is missing.');
  if (!taskTitle) throw new HttpError(400, 'failed-precondition', 'Task title is missing.');
  if (taskOwnerId === uid) throw new HttpError(403, 'permission-denied', 'You cannot submit an offer on your own task.');
  if (!isTaskOpenStatus(taskStatus)) throw new HttpError(400, 'failed-precondition', 'This task is not open for offers.');
  if (String(taskData.acceptedWorkerId || '') || String(taskData.acceptedOfferId || '') || String(taskData.assignedWorkerId || '')) {
    throw new HttpError(400, 'failed-precondition', 'This task is already assigned.');
  }

  const offerId = deterministicOfferId(taskId, uid);
  const offerRef = `offers/${offerId}`;
  const tx = await beginTransaction(env);
  try {
    const freshTaskSnap = await getDocument(env, `tasks/${taskId}`, tx);
    let freshTask = freshTaskSnap ? freshTaskSnap.fields : null;
    let freshTaskRefPath = `tasks/${taskId}`;
    if (!freshTaskSnap || normalizeStatus(freshTask?.kind) === 'open') {
      const altSnap = await getDocument(env, `tasks/${taskSnap.name ? taskSnap.name.split('/').pop() : taskId}`, tx);
      if (altSnap) { freshTask = altSnap.fields || {}; freshTaskRefPath = `tasks/${altSnap.name.split('/').pop()}`; }
    }
    if (!freshTask) throw new HttpError(404, 'not-found', 'Task not found.');
    const freshOwnerId = String(freshTask.ownerId || '');
    const freshTitle = asTrimmedString(String(freshTask.title || (freshTask.data && freshTask.data.title) || ''), 200);
    const freshStatus = String(freshTask.status || (freshTask.data && freshTask.data.status) || 'Open');
    if (!freshOwnerId) throw new HttpError(400, 'failed-precondition', 'Task owner is missing.');
    if (freshOwnerId === uid) throw new HttpError(403, 'permission-denied', 'You cannot submit an offer on your own task.');
    if (!isTaskOpenStatus(freshStatus)) throw new HttpError(400, 'failed-precondition', 'This task is not open for offers.');
    if (String(freshTask.acceptedWorkerId || '') || String(freshTask.acceptedOfferId || '') || String(freshTask.assignedWorkerId || '')) {
      throw new HttpError(400, 'failed-precondition', 'This task is already assigned.');
    }

    const existing = await getDocument(env, offerRef, tx);
    if (existing) {
      const existingStatus = normalizeStatus(existing.fields?.status || 'pending');
      if (existingStatus === 'pending' || existingStatus === 'accepted') {
        throw new HttpError(409, 'already-exists', 'You have already submitted an offer for this task.');
      }
    }

    const now = nowMs();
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
      createdAt: existing ? (existing.fields?.createdAt || now) : now,
      updatedAt: now,
      submittedBy: uid,
    };
    const writes = [writeSet(env, offerRef, offerDoc)];
    if (freshOwnerId && freshOwnerId !== uid) {
      const notifId = `offer_received_${offerId}`;
      writes.push(writeSet(env, `notifications/${freshOwnerId}/items/${notifId}`, {
        type: 'offer_received',
        title: 'New offer received',
        body: `${workerName} sent an offer for "${offerDoc.taskTitle}".`,
        data: { type: 'offer_received', taskId, taskTitle: offerDoc.taskTitle, offerId, workerId: uid, workerName, amount: amount.normalized, status: 'Pending' },
        read: false,
        createdAt: now,
        updatedAt: now,
        recipientId: freshOwnerId,
        senderId: uid,
        eventType: 'offer.received',
        eventKey: notifId,
      }));
    }
    await commitTransaction(env, tx, writes);
    return { ok: true, offerId, taskId, taskTitle: offerDoc.taskTitle, taskOwnerId: freshOwnerId, workerId: uid, status: 'Pending' };
  } catch (e) {
    await rollbackTransaction(env, tx);
    throw e;
  }
}
