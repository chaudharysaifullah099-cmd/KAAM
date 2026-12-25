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
 * - Refuses if another user already has admin custom claim (single-admin rule).
 * - Sets custom claim { admin: true, role: "admin" } for the target user ONLY.
 * - Writes/merges a users/{uid} doc with role="admin" and accountStatus="active".
 * - Writes platform_config/admin_lock with the admin UID.
 *
 * IMPORTANT:
 * - Run only by a trusted project owner. Never expose this in the client app.
 * - After running, the admin user must sign out/in (or refresh token) to get claims.
 * - Do NOT create a public admin registration flow.
 */
const admin = require('firebase-admin');

function arg(name) {
  const i = process.argv.indexOf(`--${name}`);
  return i >= 0 ? process.argv[i + 1] : null;
}

async function main() {
  const uidArg = arg('uid');
  const emailArg = arg('email');
  if (!uidArg && !emailArg) {
    throw new Error('Provide --uid <uid> or --email <email>');
  }

  if (!admin.apps.length) {
    admin.initializeApp({
      credential: admin.credential.applicationDefault(),
    });
  }

  const auth = admin.auth();
  const db = admin.firestore();

  const target = uidArg ? await auth.getUser(uidArg) : await auth.getUserByEmail(emailArg);
  const targetUid = target.uid;

  // Enforce single admin: refuse if any other user already has admin claim.
  let nextPageToken;
  do {
    const page = await auth.listUsers(1000, nextPageToken);
    for (const u of page.users) {
      if (u.uid !== targetUid && u.customClaims && u.customClaims.admin === true) {
        throw new Error(`Refusing: another admin already exists (uid=${u.uid}). KAAM allows only one admin.`);
      }
    }
    nextPageToken = page.pageToken;
  } while (nextPageToken);

  // Set trusted custom claim.
  await auth.setCustomUserClaims(targetUid, { admin: true, role: 'admin' });

  // Mark admin user doc (for display only; claim is the real authorization).
  await db.collection('users').doc(targetUid).set({
    email: target.email || null,
    name: target.displayName || 'KAAM Admin',
    role: 'admin',
    accountStatus: 'active',
    verificationStatus: 'verified',
    isAdmin: true,
    updatedAt: Date.now(),
  }, { merge: true });

  // Single-admin lock record (informational / for backend checks).
  await db.collection('platform_config').doc('admin_lock').set({
    adminUid: targetUid,
    adminEmail: target.email || null,
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  }, { merge: true });

  console.log(`OK: ${targetUid} (${target.email || 'no-email'}) provisioned as the SINGLE KAAM admin.`);
  console.log('The admin must sign out and sign in again to refresh the ID token claim.');
}

main().catch((e) => {
  console.error('ERROR:', e.message);
  process.exit(1);
});
