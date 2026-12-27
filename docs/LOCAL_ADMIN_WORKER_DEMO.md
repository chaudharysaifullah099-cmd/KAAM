# KAAM — Local Admin/Worker Verification Demo (Firebase Emulators, No Blaze)

This demo runs the Admin Worker approval workflow **locally** using Firebase Emulator Suite.
It does **not** deploy Cloud Functions, does **not** require Blaze, and does **not** use production Firebase data.

## Safety / scope

- Local demo/testing only.
- Uses Firebase emulators: **Auth + Firestore + Functions**.
- Flutter app connects to emulators only when explicitly started with USE_FIREBASE_EMULATORS=true.
- Emulator wiring is blocked in release builds (kReleaseMode guard).
- Production Firebase config remains unchanged (kaam-efa04).
- Demo/test emulator project ID: kaam-efa04-rules-test.
- No production deploy, no production data changes.

## Prerequisites

- Flutter SDK installed.
- Node.js installed.
- Firebase CLI installed (irebase --version).
- Functions dependencies installed:

`powershell
cd functions
npm install
cd ..
`

## 1) Start Firebase emulators (local only)

From repo root:

`powershell
firebase emulators:start --only auth,firestore,functions --project kaam-efa04-rules-test
`

Emulator ports (from irebase.json):

- Auth: 127.0.0.1:9099
- Firestore: 127.0.0.1:8080
- Functions: 127.0.0.1:5001
- Emulator UI: http://127.0.0.1:4000

## 2) Create/seed a local demo Admin account (emulator only)

In a new terminal (while emulators are running), from repo root:

`powershell
node functions/scripts/demo_seed_admin.cjs --demo
`

Default demo admin credentials (local emulator only):

- Email: dmin.demo@kaam.local
- Password: AdminDemo#12345

Optional custom credentials:

`powershell
="myadmin.demo@kaam.local"
="MyStrongDemoPass#123"
="My Demo Admin"
node functions/scripts/demo_seed_admin.cjs --demo
`

The script refuses to run without --demo and targets emulators only.

## 3) Run the Flutter app in demo mode (emulators)

### Windows desktop (recommended for local demo)

`powershell
flutter run -d windows --dart-define=USE_FIREBASE_EMULATORS=true --dart-define=FIREBASE_EMULATOR_HOST=localhost
`

### Android emulator

`powershell
flutter run -d emulator-5554 --dart-define=USE_FIREBASE_EMULATORS=true --dart-define=FIREBASE_EMULATOR_HOST=10.0.2.2
`

### Chrome/web (if needed)

`powershell
flutter run -d chrome --dart-define=USE_FIREBASE_EMULATORS=true --dart-define=FIREBASE_EMULATOR_HOST=localhost
`

Notes:

- The app uses the local demo Firebase project ID kaam-efa04-rules-test when emulator mode is enabled.
- Do **not** use USE_FIREBASE_EMULATORS=true for production builds.
- Release builds fail closed if emulator mode is enabled.

## 4) End-to-end manual demo workflow

### A. Worker (emulator Auth)

1. Start the app in demo mode.
2. Register a new worker account (email/password) from the app.
3. Complete worker profile (required profile details/skills as prompted).
4. Submit verification request from the Worker verification screen.
5. Confirm status becomes **Pending** and Worker Portal remains blocked.

### B. Admin (emulator Admin)

1. Sign out worker.
2. Sign in as demo admin:
   - dmin.demo@kaam.local
   - AdminDemo#12345
3. Open **Admin Panel -> Worker Management**.
4. Confirm pending worker is visible.
5. Open worker details.
6. Approve or reject (reason required).
7. For an approved worker, suspend (reason required).
8. For a suspended worker, reactivate.

### C. Verify access behavior

- Approved worker: can access Worker Portal.
- Pending/rejected worker: blocked from Worker Portal.
- Suspended worker: loses Worker Portal access.
- Reactivated but unapproved worker: remains blocked until approved.
- Approval state is server-authoritative (Cloud Function callables + Firestore/Auth claim checks).

## 5) Automated tests (local emulators)

Run from repo root:

`powershell
node --check functions/index.js
flutter analyze
flutter test
`

Run rules/Functions integration tests (uses emulators, project kaam-efa04-rules-test):

`powershell
cd rules_tests
npm install
npm run test:firestore
npm run test:storage
npm run test:functions
cd ..
`

The Functions integration suite includes admin worker approval/rejection/suspension/reactivation checks.

## Troubleshooting

- If the app shows Firebase/network errors, confirm emulators are running and you passed USE_FIREBASE_EMULATORS=true.
- If Android emulator cannot connect, use FIREBASE_EMULATOR_HOST=10.0.2.2.
- If admin login works but admin actions fail, re-run the demo admin seed script after emulator restart (emulator data is in-memory unless exported/imported).
- If functions emulator fails to start, run 
pm install inside unctions/.
