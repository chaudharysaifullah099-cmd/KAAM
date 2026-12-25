# KAAM Admin Backend (Trusted)

This folder contains **trusted** Admin SDK tooling. It is NOT part of the Flutter client and must never be exposed to end users.

## Single Admin provisioning

KAAM allows **only one** Admin.

1. In Firebase Console, create the Admin user in Firebase Authentication (Email/Password or Google) or use an existing UID.
2. Create a Firebase service account key (Project Settings > Service Accounts) and download JSON.
3. Run:

```bash
cd backend
npm install
set GOOGLE_APPLICATION_CREDENTIALS=C:\path\to\service-account.json
node provision_admin.js --uid <ADMIN_FIREBASE_UID>
# or
node provision_admin.js --email <ADMIN_EMAIL>
```

The script:
- refuses if another user already has `admin=true` custom claim
- sets custom claim `{ admin: true, role: "admin" }` for the target user
- writes `users/{uid}` admin marker doc (display only)
- writes `platform_config/admin_lock`

After provisioning, the admin must sign out/in to refresh the token.

## Suspension enforcement (recommended)

The Flutter admin panel sets `users/{uid}.accountStatus` to `suspended/active` (real Firestore data). For strong enforcement, also disable the Firebase Auth user via Admin SDK/Cloud Function:

```js
await admin.auth().updateUser(uid, { disabled: true });  // suspend
await admin.auth().updateUser(uid, { disabled: false }); // reactivate
```

This requires a trusted backend (Cloud Function or admin script). Do not do it from the client.

## Firebase Console / project config required

- Firebase Authentication enabled (Email/Password + Google as already used).
- Firestore rules deployed from `firestore.rules`.
- Service account for Admin SDK provisioning.
- (Optional but recommended) Deploy Cloud Functions that enforce single-admin and Auth-user disable/enable.

## Security note

Client-side checks are UX only. Real authorization is enforced by:
- Firebase Auth custom claim `admin=true` (set by Admin SDK)
- Firestore security rules in `firestore.rules`
- Trusted backend scripts/functions in this folder
