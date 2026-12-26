/**
 * KAAM Cloud Functions (security remediation scaffolding + trusted workflows).
 *
 * NOTE: Not deployed by this audit/remediation step.
 * Do not add secrets here. Use Firebase config/secret manager when implementing.
 */

const { onCall, HttpsError } = require('firebase-functions/v2/https');
const admin = require('firebase-admin');

admin.initializeApp();
const db = admin.firestore();

function requireAuth(request) {
  const uid = request.auth && request.auth.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Authentication required.');
  return uid;
}

exports.acceptOffer = onCall(async (request) => {
  const uid = requireAuth(request);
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

  // Discover competing offer refs (pre-read only; revalidated in tx).
  const offersByOwner = await db.collection('offers').where('taskOwnerId', '==', uid).get();
  const competingRefs = offersByOwner.docs
    .filter((d) => {
      const data = d.data() || {};
      return taskId ? String(data.taskId || '') === taskId : String(data.taskTitle || '') === taskTitle;
    })
    .map((d) => d.ref);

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

    const freshClientTask = existingTaskSnaps.find((d) => (d.data() || {}).kind === 'client') || existingTaskSnaps[0];
    const freshTaskData = freshClientTask.data() || {};
    if (String(freshTaskData.ownerId || '') !== uid) throw new HttpsError('permission-denied', 'You do not own this task.');
    if (String(freshTaskData.status || 'Open') !== 'Open') throw new HttpsError('failed-precondition', 'Task is not open for acceptance.');

    const resolvedTaskId = freshTaskId || String(freshTaskData.taskId || freshClientTask.id);
    const jobId = `job_${resolvedTaskId}`;
    const jobRef = db.collection('jobs').doc(jobId);
    const notificationId = `offer_accept_${offerId}_${freshWorkerId}`;
    const notificationRef = db.collection('notifications').doc(freshWorkerId).collection('items').doc(notificationId);

    const existingJob = await tx.get(jobRef);
    if (existingJob.exists) throw new HttpsError('already-exists', 'A job has already been created for this task.');

    const competingSnaps = [];
    for (const ref of competingRefs) {
      if (ref.path === offerRef.path) continue;
      competingSnaps.push(await tx.get(ref));
    }

    // ---- WRITES (after all reads) ----
    const now = Date.now();

    tx.update(offerRef, { status: 'Accepted', acceptedAt: now, updatedAt: now });

    for (const snap of competingSnaps) {
      if (!snap.exists) continue;
      const fd = snap.data() || {};
      // Safety: only reject offers for same owner+task relationship and still pending.
      const sameTask = freshTaskId ? String(fd.taskId || '') === freshTaskId : String(fd.taskTitle || '') === freshTaskTitle;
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

exports.submitReview = onCall(async (request) => {
  const uid = requireAuth(request);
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
