/**
 * KAAM single-admin provisioning (trusted, server-side only).
 *
 * Usage (from backend/):
 *   npm install
 *   set GOOGLE_APPLICATION_CREDENTIALS=C:\path\service-account.json
 *   node provision_admin.js --uid <FIREBASE_AUTH_UID>
 *   node provision_admin.js --email <ADMIN_EMAIL>
 *
 * What it does:
 * - Confirms the target Firebase Auth user exists.
 * - Refuses if another Firebase Auth user already has admin custom claim.
 * - Atomically creates/validates platform_config/admin_lock (single-admin lock).
 * - Preserves existing custom claims and adds { admin: true, role: "admin" }.
 * - On claim-set failure after creating a NEW pending lock, rolls back ONLY that
 *   same-UID pending lock (never deletes another user's lock).
 * - Writes/merges users/{uid} admin marker doc (display only; claim is auth source).
 *
 * IMPORTANT:
 * - Run only by a trusted project owner. Never expose this in the client app.
 * - Never hardcode or commit service account credentials/private keys.
 * - After running, the admin user must sign out/in (or refresh token) to get claims.
 * - Do NOT create a public admin registration flow.
 */
const { getApps, initializeApp, applicationDefault } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');

const LOCK_REF_PATH = ['platform_config', 'admin_lock'];

function arg(name) {
  const i = process.argv.indexOf(`--${name}`);
  return i >= 0 ? process.argv[i + 1] : null;
}

function usageError() {
  return new Error('Provide --uid <uid> or --email <email> (exactly one target).');
}

async function findOtherAdminClaim(auth, targetUid) {
  let nextPageToken;
  do {
    const page = typeof nextPageToken === 'string' && nextPageToken.length > 0
      ? await auth.listUsers(1000, nextPageToken)
      : await auth.listUsers(1000);
    const users = Array.isArray(page && page.users) ? page.users : [];
    for (const u of users) {
      if (u && u.uid !== targetUid && u.customClaims && u.customClaims.admin === true) {
        return u.uid;
      }
    }
    nextPageToken = (page && typeof page.pageToken === 'string' && page.pageToken.length > 0)
      ? page.pageToken
      : undefined;
  } while (nextPageToken);
  return null;
}

async function claimLock(db, targetUid, targetEmail) {
  const ref = db.collection(LOCK_REF_PATH[0]).doc(LOCK_REF_PATH[1]);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) {
      tx.create(ref, {
        adminUid: targetUid,
        adminEmail: targetEmail || null,
        status: 'pending_claim',
        createdAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
        createdBy: 'backend/provision_admin.js',
      });
      return { created: true, rerun: false };
    }

    const data = snap.data() || {};
    const existingUid = data.adminUid;
    if (existingUid === targetUid) {
      // Safe rerun for the same admin UID.
      tx.set(ref, {
        adminEmail: targetEmail || data.adminEmail || null,
        updatedAt: FieldValue.serverTimestamp(),
        lastRerunAt: FieldValue.serverTimestamp(),
      }, { merge: true });
      return { created: false, rerun: true };
    }

    throw new Error(
      `Refusing: admin_lock already belongs to a different UID (${existingUid}). KAAM allows only one admin.`,
    );
  });
}

async function rollbackPendingLockIfOwned(db, targetUid) {
  const ref = db.collection(LOCK_REF_PATH[0]).doc(LOCK_REF_PATH[1]);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) return false;
    const data = snap.data() || {};
    // Only delete a lock we just created for the same UID while it is still pending.
    // Never delete another user's lock, and never delete an already-active same-UID lock.
    if (data.adminUid === targetUid && data.status === 'pending_claim') {
      tx.delete(ref);
      return true;
    }
    return false;
  });
}

async function markLockActive(db, targetUid, targetEmail) {
  const ref = db.collection(LOCK_REF_PATH[0]).doc(LOCK_REF_PATH[1]);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) {
      throw new Error('admin_lock missing after claim was set; refusing to recreate automatically.');
    }
    const data = snap.data() || {};
    if (data.adminUid !== targetUid) {
      throw new Error('admin_lock ownership changed unexpectedly; refusing to modify.');
    }
    tx.set(ref, {
      adminUid: targetUid,
      adminEmail: targetEmail || data.adminEmail || null,
      status: 'active',
      updatedAt: FieldValue.serverTimestamp(),
      claimSetAt: FieldValue.serverTimestamp(),
    }, { merge: true });
  });
}

async function main() {
  const uidArg = arg('uid');
  const emailArg = arg('email');
  if ((!uidArg && !emailArg) || (uidArg && emailArg)) {
    throw usageError();
  }

  // Credentials must come from the trusted environment (e.g. GOOGLE_APPLICATION_CREDENTIALS).
  // Do not pass private keys in code or CLI arguments.
  const app = getApps().length
    ? getApps()[0]
    : initializeApp({
        credential: applicationDefault(),
      });

  const auth = getAuth(app);
  const db = getFirestore(app);

  const target = uidArg ? await auth.getUser(uidArg) : await auth.getUserByEmail(emailArg);
  const targetUid = target.uid;
  const targetEmail = target.email || null;

  // Enforce single admin: refuse if any other user already has admin claim.
  const otherAdminUid = await findOtherAdminClaim(auth, targetUid);
  if (otherAdminUid) {
    throw new Error(
      `Refusing: another admin already exists (uid=${otherAdminUid}). KAAM allows only one admin.`,
    );
  }

  // Preserve existing custom claims when adding admin claim.
  const existingClaims = (target.customClaims && typeof target.customClaims === 'object')
    ? { ...target.customClaims }
    : {};
  const mergedClaims = { ...existingClaims, admin: true, role: 'admin' };

  // Atomic lock transaction (create only if missing; same UID rerun allowed).
  const lockResult = await claimLock(db, targetUid, targetEmail);
  console.log(lockResult.created ? 'Admin lock created (pending_claim).' : 'Admin lock already belongs to target UID (safe rerun).');

  try {
    await auth.setCustomUserClaims(targetUid, mergedClaims);
  } catch (e) {
    if (lockResult.created) {
      try {
        const rolledBack = await rollbackPendingLockIfOwned(db, targetUid);
        if (rolledBack) {
          console.error('Rolled back pending admin_lock because custom-claim update failed.');
        } else {
          console.error('Custom-claim update failed; pending lock was not rolled back (it was not a same-UID pending lock).');
        }
      } catch (rollbackErr) {
        console.error('Custom-claim update failed AND lock rollback failed:', rollbackErr.message);
      }
    } else {
      console.error('Custom-claim update failed; existing same-UID lock was left in place for rerun.');
    }
    throw e;
  }

  await markLockActive(db, targetUid, targetEmail);

  // Mark admin user doc (for display only; claim is the real authorization).
  await db.collection('users').doc(targetUid).set({
    email: targetEmail,
    name: target.displayName || 'KAAM Admin',
    role: 'admin',
    accountStatus: 'active',
    verificationStatus: 'verified',
    isAdmin: true,
    updatedAt: FieldValue.serverTimestamp(),
  }, { merge: true });

  console.log(`OK: ${targetUid} (${targetEmail || 'no-email'}) provisioned as the SINGLE KAAM admin.`);
  console.log('The admin must sign out and sign in again to refresh the ID token claim.');
}

main().catch((e) => {
  if (e && e.stack) {
    console.error('ERROR:', e.stack);
  } else {
    console.error('ERROR:', e);
  }
  process.exit(1);
});
