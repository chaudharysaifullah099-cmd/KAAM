/* Local demo/admin seeding for Firebase Auth+Firestore emulators ONLY.
 * NEVER use against production. Refuses unless --demo is passed.
 */
const admin = require('firebase-admin');

async function main() {
  const demo = process.argv.includes('--demo');
  if (!demo) {
    console.error('Refusing to run: pass --demo to confirm this is for LOCAL EMULATORS ONLY.');
    process.exit(2);
  }

  const projectId = process.env.KAAM_DEMO_PROJECT_ID || 'kaam-efa04-rules-test';
  const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST || '127.0.0.1:9099';
  const firestoreHost = process.env.FIRESTORE_EMULATOR_HOST || '127.0.0.1:8080';

  // Force emulator targets (local only). Admin SDK uses these env vars.
  process.env.FIREBASE_AUTH_EMULATOR_HOST = authHost;
  process.env.FIRESTORE_EMULATOR_HOST = firestoreHost;
  process.env.GCLOUD_PROJECT = projectId;

  const email = process.env.KAAM_DEMO_ADMIN_EMAIL || 'admin.demo@kaam.local';
  const password = process.env.KAAM_DEMO_ADMIN_PASSWORD || 'AdminDemo#12345';
  const name = process.env.KAAM_DEMO_ADMIN_NAME || 'Demo Admin';

  if (!admin.apps.length) {
    admin.initializeApp({ projectId });
  }
  const auth = admin.auth();
  const db = admin.firestore();

  let user;
  try {
    user = await auth.getUserByEmail(email);
    console.log(`[demo-admin] existing auth user found: ${user.uid}`);
  } catch (e) {
    if (e && e.code === 'auth/user-not-found') {
      user = await auth.createUser({
        email,
        password,
        emailVerified: true,
        displayName: name,
      });
      console.log(`[demo-admin] created auth user: ${user.uid}`);
    } else {
      throw e;
    }
  }

  await auth.setCustomUserClaims(user.uid, { ...(user.customClaims || {}), admin: true });
  const now = Date.now();
  await db.doc(`users/${user.uid}`).set({
    name,
    email,
    role: 'admin',
    accountStatus: 'active',
    isAdmin: true,
    updatedAtMs: now,
    createdAtMs: now,
    seededBy: 'demo_seed_admin',
    seededForLocalDemoOnly: true,
  }, { merge: true });

  console.log('');
  console.log('KAAM demo admin ready (LOCAL EMULATOR ONLY)');
  console.log(`  project:  ${projectId}`);
  console.log(`  uid:      ${user.uid}`);
  console.log(`  email:    ${email}`);
  console.log(`  password: ${password}`);
  console.log(`  authEmulator: ${authHost}`);
  console.log(`  firestoreEmulator: ${firestoreHost}`);
  console.log('');
  console.log('Sign in with this account in the app while USE_FIREBASE_EMULATORS=true.');
}

main().catch((e) => {
  console.error('[demo-admin] FAILED:', e && e.message ? e.message : e);
  process.exit(1);
});
