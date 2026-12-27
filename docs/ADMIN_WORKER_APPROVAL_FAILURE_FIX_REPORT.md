# Admin Worker Approval Failure / Worker Management Actions Fix Report

Date: 2026-12-27
Branch: `saif-ui`
Production project (app config): `kaam-efa04`
Automated test Firebase project (emulators): `kaam-efa04-rules-test`

## Scope

Investigated and fixed the reported Admin Worker Management approval failure:

- Reported symptom (production app): pressing **Approve** on Admin Worker Management showed `[firebase_functions/internal] internal [0]`.
- Reported UI/state context (screenshot): worker status `ACTIVE`, verification `not_requested`, actions shown were `Details` and `Approve`; Reject/Suspend/Reactivate were not available in the expected workflow.

No Firebase deploy was performed. No production data was modified. No secrets/tokens were printed.

## Evidence Collected (local)

- Inspected live code paths:
  - `lib/admin/admin_worker_management_screen.dart`
  - `lib/admin/admin_service.dart`
  - `lib/auth/session.dart`
  - `lib/database/firestore_database_service.dart`
  - `functions/index.js`
  - `firestore.rules`
  - `rules_tests/functions.integration.test.mjs`
  - `rules_tests/firestore.rules.test.mjs`
  - `rules_tests/functions.reconcile_fault_injection.test.mjs`
- Checked local Firebase config:
  - `.firebaserc` default project: `kaam-efa04`
  - `firebase.json` functions source: `functions` (default codebase), emulators include auth/firestore/storage/functions
- Checked local Firebase debug log (`firebase-debug.log`): contains emulator `setWorkerApproval` executions against `kaam-efa04-rules-test` (test/emulator traffic), not production console logs.
- Production Cloud Functions logs/console were not accessible from this local workspace/session; production root cause below is based on code-path analysis + observed symptom + reproducible failure mode.

## Exact Failure Flow (code trace)

1. Admin taps **Approve** in `lib/admin/admin_worker_management_screen.dart` (`_approve()`).
2. UI calls `AdminService.instance.setVerificationStatus(userId, status: 'verified', reason: ...)`.
3. `lib/admin/admin_service.dart` maps `verified -> action=approve` and calls callable `setWorkerApproval` via `FirebaseFunctions.instance.httpsCallable('setWorkerApproval')` with payload `{targetUserId, action, reason}`.
4. Client uses default `FirebaseFunctions.instance` (no explicit region override in code). Callable is exported as v2 `onCall` in `functions/index.js` (`exports.setWorkerApproval = onCall(...)`) with no explicit region override.
5. Backend validates auth/admin/rate limit/payload/state, reads target user doc, then loads target Auth record via `admin.auth().getUser(targetUserId)` before the Firestore/Auth-claim transaction barrier logic.
6. If `admin.auth().getUser(targetUserId)` throws (e.g. `auth/user-not-found` for a Firestore user doc whose Auth record is missing/mismatched, or other Admin Auth lookup failure), the exception was **unhandled** (outside the later try/catch) and Firebase surfaced it as generic `internal`.

## Root Cause

**Primary root cause (confirmed by code + reproducible emulator test):** unhandled exception in `setWorkerApproval` when loading the target Auth user record (`admin.auth().getUser(targetUserId)`) before the protected try/catch block.

- This produces a generic callable INTERNAL error (`[firebase_functions/internal] internal`) instead of a safe, actionable `HttpsError`.
- A concrete reproducible case is a target worker Firestore document existing without a matching Firebase Auth user record (orphan/mismatched identity record). In that case, Admin SDK throws `auth/user-not-found`; the callable previously crashed as INTERNAL.

**Secondary UI/policy-flow issue (confirmed by code/screenshot):** the Worker Management screen exposed **Approve** for `not_requested` workers (because action visibility allowed Approve for any non-approved state), while hiding Reject/Reset/Suspend in ways that did not match the requested status-action matrix. This allowed admins to trigger an invalid/unsupported workflow action from the UI for a worker who had not submitted a verification request.

**Deployment-state note (important):** local source contains the fix, but the production app (project `kaam-efa04`) will continue to return the old internal failure until the updated Cloud Function (`setWorkerApproval`, and recommended same hardening for `reconcileWorkerApproval`) is deployed to production. I did not deploy and did not verify production deployment state via Firebase console.

## Actual Fix Implemented

### 1) Backend callable hardening (root-cause fix)

`functions/index.js`

- `setWorkerApproval`:
  - Wrapped `admin.auth().getUser(targetUserId)` in explicit try/catch.
  - Returns clear `HttpsError('not-found', ...)` when target Auth record is missing (`auth/user-not-found`).
  - Logs safe context (uid/actor/code/message) and returns `HttpsError('internal', 'Failed to load target authentication record for worker approval.')` for unexpected Auth lookup failures.
  - Prevents raw Admin SDK exceptions from surfacing as opaque callable INTERNAL.
- `reconcileWorkerApproval` (same class of bug, preventive hardening):
  - Added same safe handling for initial `admin.auth().getUser(targetUserId)`.
  - Added safe handling/logging for post-claim verification `getUser` read failure; records reconciliation error metadata and returns fail-closed `HttpsError('aborted', ...)` (worker remains denied by barrier).

No weakening of admin checks, transition checks, reconciliation barrier, or Firestore rules.

### 2) Admin Worker Management UI action-matrix fix

`lib/admin/admin_worker_management_screen.dart`

- Added explicit action-matrix helper: `AdminWorkerActions.forStatus(...)` (testable) for status-based action visibility.
- Corrected action visibility:
  - **PENDING**: Details, Approve, Reject
  - **APPROVED** (active): Details, Suspend
  - **SUSPENDED**: Details, Reactivate
  - **REJECTED** (active): Details, Reset (resubmission/reset action supported by existing backend policy)
  - **NOT_REQUESTED** (active): Details + guidance message only (no invalid Approve action exposed)
- Added not-requested guidance text explaining that Approve/Reject appear after the worker submits a verification request.
- Improved error surfacing in UI: Firebase callable errors now show code/message/details (`FirebaseFunctionsException`) instead of only raw exception text.

### 3) Regression tests added/strengthened

- Added Dart test: `test/admin_worker_management_actions_test.dart`
  - Verifies UI action visibility for pending/approved/suspended/rejected/not_requested/empty-suspended-pending cases.
- Strengthened `rules_tests/functions.integration.test.mjs`:
  - Added `setWorkerApproval` regression test covering:
    - documented existing policy: admin override can approve a `not_requested` worker (explicit/audited backend policy) and state becomes approved.
    - root-cause regression: missing target Auth record returns clear `NOT_FOUND` (not INTERNAL).
  - Strengthened account-status idempotency test to assert no duplicate `account_suspended` / `account_reactivated` audit log records after repeated idempotent calls.

## Status/Action Policy (documented)

- Existing backend policy (`functions/index.js`) allows admin approval override transitions from `pending`, `not_requested`, or `rejected` to `approved` (audited, admin-only). This was preserved.
- UI now follows the requested workflow and does **not** expose Approve for `not_requested` workers; it shows guidance instead.
- `not_requested` means the worker has not submitted a verification request. Normal flow: worker submits request -> pending -> admin approves/rejects.
- Rejected workers can be reset (existing backend-supported reset/resubmission path). Admin approval override for rejected/not_requested remains possible only via backend policy (not exposed by this screen).

## Validation / Test Results

All backend emulator tests were run with Firebase project `kaam-efa04-rules-test`.

### Passed

- `node --check functions/index.js` ✅
- `flutter analyze` ✅ (`No issues found!`)
- `flutter test` ✅ (all tests passed; includes new `admin_worker_management_actions_test.dart`)
- Firestore rules tests (`rules_tests/firestore.rules.test.mjs`) ✅ 37 pass / 0 fail
- Storage rules tests (`rules_tests/storage.rules.test.mjs`) ✅ 5 pass / 0 fail
- Full Functions/Auth/Firestore/Storage integration suite (`rules_tests/functions.integration.test.mjs`) in fresh emulator session ✅ 87 pass / 1 fail on first run, failed test passed on isolated fresh rerun
  - First full-suite run: 87 pass / 1 fail
  - Only failure: `Phase3.3 confirmJobCompletion: rate limiting blocks excessive confirmations` (timing/rate-limit flake; unrelated to worker approval changes)
  - Isolated fresh-session rerun of that exact test: ✅ 1 pass / 0 fail
- Relevant fault-injection suites (fresh emulator sessions, `kaam-efa04-rules-test`) ✅
  - `functions.reconcile_fault_injection.test.mjs` with `KAAM_TEST_FAIL_POINT=before_claim_update` ✅
  - `functions.reconcile_fault_injection.test.mjs` with `KAAM_TEST_FAIL_POINT=after_claim_before_clear` ✅
  - `functions.accept_offer_fault_injection.test.mjs` with `KAAM_TEST_FAIL_POINT=after_accept_offer_reads_before_writes` ✅
  - `fail_point_guard.test.mjs` ✅
  - `functions.lifecycle_fault_injection.test.mjs` with `KAAM_TEST_FAIL_POINT=after_start_job_reads_before_writes` ✅
  - `functions.lifecycle_fault_injection.test.mjs` with `KAAM_TEST_FAIL_POINT=after_request_completion_reads_before_writes` ✅
  - `functions.lifecycle_fault_injection.test.mjs` with `KAAM_TEST_FAIL_POINT=after_confirm_completion_reads_before_writes` ✅

## Requested Regression Coverage Mapping (high level)

- Admin can approve eligible pending worker: covered by existing integration tests (`F7` approval tests) ✅
- Unauthorized user cannot approve: covered (`setWorkerApproval` unauth/non-admin rejected) ✅
- not_requested worker policy: covered by new backend regression + UI action-matrix test (documented override policy; UI does not expose invalid action) ✅
- Reject requires reason: covered (existing + Phase4.10 test) ✅
- Suspension requires reason: covered (existing + Phase4.10 tests) ✅
- Approved worker can be suspended: covered ✅
- Suspended worker can be reactivated by Admin: covered ✅
- Reactivation does not automatically approve unverified worker: covered ✅
- Suspended worker cannot submit offers / accept new tasks: covered by existing integration tests ✅
- Worker cannot modify protected approval/status fields: covered by Firestore rules tests ✅
- Duplicate actions do not create duplicate audit/notification records: approval/reset idempotency covered; account suspend/reactivate idempotency strengthened with audit-count assertions ✅
- Admin UI exposes correct actions for every status: covered by new Dart action-matrix test ✅
- Errors are visible/useful (not silently swallowed): UI now surfaces callable code/message/details; backend returns clear HttpsError for missing Auth record case ✅

## APK Rebuild (Flutter changed)

Built prod release APK using existing flavor/config:

- Command: `flutter build apk --flavor prod --release`
- APK path: `build/app/outputs/flutter-apk/app-prod-release.apk`
- APK size: 55.72 MB
- Package ID (from `android/app/build.gradle.kts`): `com.example.kaam` (prod flavor has no applicationId suffix)
- Signing: **Debug-signed (testing only)** per `android/app/build.gradle.kts` release buildType (`signingConfig = signingConfigs.getByName("debug")`).
  - `jarsigner -verify` reported "jar is unsigned" (v1 JAR signature check only); `apksigner` was not available in this environment to verify v2/v3 scheme. Do **not** treat this as production signing.

## Production Verification / Deployment Status

- **Production approval NOT verified on deployed `kaam-efa04` callable** (no deploy performed, no production console access).
- Local emulator tests pass with the fixed code.
- Because the reported issue occurred in production, the fixed `functions/index.js` must be deployed to `kaam-efa04` before claiming the production INTERNAL approval crash is resolved.
- Recommended deploy scope (after explicit authorization): at minimum `setWorkerApproval`; also deploy `reconcileWorkerApproval` hardening. No rule deploy required for this specific INTERNAL crash.

## Remaining / Blocked Items

- Physical-device production verification not performed in this session.
- Production Firebase Functions deploy not performed (explicitly blocked by task instructions).
- Could not inspect production function logs/versions directly; root cause is supported by code-path evidence and emulator reproduction of the same crash mode.
