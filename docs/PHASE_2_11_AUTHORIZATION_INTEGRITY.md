# KAAM Phase 2.11 — Trusted Authorization Integrity Remediation

**Date:** 2026-12-26  
**Project:** `C:\flutter dev\Projects\kaam` (`kaam-efa04`)  
**Branch:** `saif-ui` (unchanged)  
**Scope:** Remediate Phase 2.10.1 audit findings F1–F7. No Phase 3. No deploy. No production data changes. No migrations.

## 1. Initial branch and Git status

- Branch: `saif-ui`
- `git status --short` (before Phase 2.11 edits):

```text
 M functions/index.js
 M lib/admin/admin_service.dart
 M rules_tests/functions.integration.test.mjs
?? docs/PHASE_2_10_TRUSTED_IDENTITY_REMEDIATION.md
```

- `git status --short` (after Phase 2.11 edits, pre-existing uncommitted changes preserved):

```text
 M firestore.rules
 M functions/index.js
 M lib/admin/admin_service.dart
 M rules_tests/firestore.rules.test.mjs
 M rules_tests/functions.integration.test.mjs
?? docs/PHASE_2_10_TRUSTED_IDENTITY_REMEDIATION.md
```

## 2. Existing uncommitted changes preserved

All existing uncommitted changes were preserved. No reset/stash/clean/discard/branch switch/commit/push. No Firebase deploy. No production data modified.

## 3. Audit findings and exact corrections

### F1 — Admin direct-write approval bypass (High) — FIXED
- **Issue:** Admin client could write `workerApprovalStatus/workerApproved/verificationStatus` directly via Firestore rules (`isAdmin() && notEscalatingToAdmin()`), bypassing callable, claim update, audit, and notification.
- **Fix (`firestore.rules`):** Added `clientCannotWriteTrustedApprovalFields()` and `clientCannotCreateTrustedApprovalFields()` blocking trusted fields for **all client writes** (owner and admin-client): `workerApprovalStatus`, `workerApproved`, `workerApprovalReviewedBy`, `workerApprovalReviewedAt`, `workerApprovalReason`, `workerApprovalRequestedAt`, `workerApprovalUpdatedAt`, `workerApprovedAt`, `workerRejectedAt`, `verificationStatus`, `verifiedAt`. Admin client updates still allowed for legitimate non-trusted fields (e.g. `accountStatus`) but cannot write trusted approval fields. Admin SDK (Cloud Functions) bypasses rules and remains the only write path.
- **Tests:** Firestore rules tests prove admin client cannot approve/reject/change approval fields directly; normal users cannot modify approval fields.

### F2 — Claim/Firestore partial failure (High) — FIXED (fail-closed + reconciliation)
- **Issue:** `setWorkerApproval` set Auth claim first, then Firestore transaction; rollback failure was swallowed. `assertApprovedWorkerForOffer` allowed stale approved claim when Firestore status was pending/missing/not_requested.
- **Fix (`functions/index.js`):**
  - `assertApprovedWorkerForOffer` now enforces invariant: **explicit Firestore `workerApprovalStatus == 'approved'` is required AND Auth custom claim `workerApproved === true` is required**. Pending/rejected/missing/not_requested/unknown Firestore state fails closed. Missing/false claim fails closed. Claim/Firestore mismatch fails closed. Claim alone never grants access.
  - `setWorkerApproval` sequence (NOT atomic, explicitly documented): **(1)** Firestore transaction writes explicit approval state + audit log (Admin SDK). **(2)** Auth custom claim is set. If claim update fails after Firestore commit, function attempts Firestore rollback to previous state (best effort) and records rollback audit; if rollback fails, it records `worker_approval_error` audit (visible to admin, requires reconciliation) and marks `workerApprovalReconcileRequired=true`, then throws. Worker access remains denied because claim was not applied / state is not consistently approved+claimed.
  - No silent swallow: rollback/error paths record server-side audit/error records where possible.
  - Added `reconcileWorkerApproval` trusted admin callable (idempotent) to reapply claim from trusted Firestore state and clear reconcile flag.
- **Tests:** stale approved claim + pending Firestore denied; stale approved claim + missing Firestore denied; rejected Firestore + approved claim denied; reconcile restores consistent state and allows approved worker after token refresh.

### F3 — Reset/revocation must remove privileges (High) — FIXED
- **Issue:** Admin reset path wrote Firestore directly (`workerApprovalStatus='not_requested'`, `workerApproved=false`) without revoking claim; stale approved claim could retain access.
- **Fix:**
  - `lib/admin/admin_service.dart` reset now calls trusted callable `setWorkerApproval` with `action='reset'` (no direct Firestore approval-field write).
  - `setWorkerApproval` supports `reset` action: validates admin claim, validates target worker, sets Firestore state to `not_requested` (non-approved), sets `workerApproved=false`, updates claim to `workerApproved=false` (preserves unrelated claims), writes audit log, sends notification, idempotent.
  - Because F2 invariant requires Firestore approved AND claim true, a stale claim cannot restore access after reset.
- **Tests:** admin approve then reset removes authorization; revoked worker cannot submit offers; repeated revocation is idempotent.

### F4 — Approval state transitions (Medium) — FIXED
- **State machine (explicit):** `not_requested`, `pending`, `approved`, `rejected`.
- **Allowed transitions (enforced):**
  - `not_requested|rejected -> pending` via `requestWorkerVerification` (worker-only; reapplication after rejection explicitly allowed; no privilege grant).
  - `pending|not_requested|rejected -> approved` via admin `setWorkerApproval approve` (admin override recorded in audit metadata/transition).
  - `pending|approved|not_requested -> rejected` via admin `setWorkerApproval reject`.
  - `approved|pending|rejected|not_requested -> not_requested` via admin `setWorkerApproval reset` (revocation/reset).
- **Idempotency:** repeated identical action returns `idempotent:true` and does not create duplicate audit records.
- **Audit:** actual transitions record action, target, actor UID, actor role, previous/new status, transition string, reason, timestamp (`createdAtMs`).
- **Concurrency:** transaction re-reads current state and aborts on concurrent state change (`aborted`, retry required).

### F5 — Verification status on user creation (Medium) — FIXED
- **Issue:** owner create allowed `verificationStatus`.
- **Fix (`firestore.rules`):** removed `verificationStatus` from owner create allowed keys and blocked trusted approval/verification fields on create for owner/admin-client.
- **Tests:** user cannot create themselves as verified or set worker approval state during registration; legitimate profile creation still succeeds.

### F6 — Admin audit log integrity (Low) — FIXED
- **Issue:** `admin_logs` allowed admin-client create.
- **Fix (`firestore.rules`):** `admin_logs` create is now denied for all clients (`allow create: if false`), read remains admin-only, update/delete remain false. Trusted Admin SDK callables write audit records.
- **App compatibility:** `AdminService._log()` made best-effort/no-op safe (catches permission denial) to avoid breaking existing admin UI actions; trusted callables record server-side audit entries.
- **Tests:** Firestore rules test proves admin-client and normal user cannot fabricate audit logs.

### F7 — Admin-positive emulator testing (Medium) — FIXED
- **Fix (`rules_tests/functions.integration.test.mjs`):** added Admin SDK (Auth emulator) test harness using `firebase-admin` from `functions/node_modules`, emulator env vars, `setCustomUserClaims`, and token refresh via password sign-in to obtain refreshed claims in callable requests.
- **Added tests:** valid admin approve + worker can submit after token refresh; valid admin reject + rejected cannot submit; admin cannot approve self/invalid/non-worker target; revoked worker cannot submit; stale approved claim with pending/missing Firestore fails closed; rejected Firestore with approved claim fails closed; repeated approval/revocation idempotent; server-generated audit has actual admin UID; reconcile restores consistent claim/state and approved worker can submit after reconciliation.

## 4. Authorization state machine

| Current | Action | Actor | Result |
|---|---|---|---|
| not_requested | request verification | worker | pending |
| rejected | request verification (reapply) | worker | pending |
| pending | request verification | worker | pending (idempotent no-op) |
| approved | request verification | worker | approved (no-op) |
| pending/not_requested/rejected | approve | admin callable | approved (idempotent if already approved) |
| pending/approved/not_requested | reject | admin callable | rejected (idempotent if already rejected) |
| approved/pending/rejected/not_requested | reset | admin callable | not_requested (idempotent if already not_requested) |

No self-approval. No non-admin approval. No client-side Firestore approval writes. No direct client audit-log writes.

## 5. Claim/Firestore consistency model

- **Source of truth for privilege:** explicit Firestore `workerApprovalStatus == 'approved'` **AND** Auth custom claim `workerApproved === true`.
- **Fail closed:** missing/pending/rejected/not_requested/unknown Firestore status => denied. Missing/false claim => denied. Any mismatch => denied.
- **Atomicity:** Auth custom claims and Firestore are **not atomic**. The code does not claim atomicity.
- **Selected sequence:** Firestore approval state+audit transaction first, then Auth claim update. If claim update fails, revert Firestore to previous state (best effort); if revert fails, record `worker_approval_error`, mark reconcile required, and keep access denied.
- **Recovery:** `reconcileWorkerApproval` (admin callable) reapplies claim to match trusted Firestore status and clears reconcile flag. Idempotent/safe to retry.

## 6. Recovery procedure (admin-visible)

1. If `setWorkerApproval` returns error indicating reconciliation required, do **not** assume worker has access.
2. Admin inspects `admin_logs` for `worker_approval_error` / `worker_approval_rollback` and user `workerApprovalReconcileRequired`.
3. Admin calls `reconcileWorkerApproval` for target user (or repeats intended `setWorkerApproval` action after confirming state).
4. User signs out/in or refreshes ID token.
5. Verify `users/{uid}.workerApprovalStatus` matches intended state and custom claim `workerApproved` matches (`approved` only).

## 7. Admin revocation workflow

- Admin UI Verify/Reject/Reset uses `AdminService.setVerificationStatus()` -> `setWorkerApproval` callable (`approve|reject|reset`).
- Reset/reject revokes worker privilege: Firestore non-approved + claim `workerApproved=false` + audit + notification.
- Stale old token cannot grant access because callable/submitOffer requires explicit Firestore approved state and matching claim.

## 8. Legacy worker rollout safety (no migration executed)

**Not executed. No production data modified.**

Recommended review query/report (staging first, admin SDK/read-only export): users where `role == 'worker'` and (`workerApprovalStatus` missing OR not in `approved/rejected/pending/not_requested` OR `workerApproved` field inconsistent).

Expected impact after deploy:
- **Blocked until review:** worker-role accounts with no trusted approval record/claim (fail closed).
- **Conflicting states requiring reconciliation:** Firestore approved but claim missing/false; claim true but Firestore not approved (both denied by invariant).
- **Safe reapplication/review flow:** worker uses `requestWorkerVerification` (becomes pending, no privilege), admin reviews and approves/rejects/resets via `setWorkerApproval`.
- **Token refresh required:** after approval/revocation/reconciliation, user must sign out/in or force ID token refresh.

No auto-approval.

## 9. Tests and exact results

### Executed (PASS)

| Command | Result |
|---|---|
| `node --check functions/index.js` | PASS |
| `flutter analyze` | PASS (`No issues found!`) |
| `flutter test` | PASS (`All tests passed!`, 15 tests) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only firestore "node --test rules_tests/firestore.rules.test.mjs"` | PASS (22 passed, 0 failed) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only storage "node --test rules_tests/storage.rules.test.mjs"` | PASS (5 passed, 0 failed) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only auth,functions,firestore,storage "node --test rules_tests/functions.integration.test.mjs"` | PASS (28 passed, 0 failed; loaded `acceptOffer, submitOffer, requestWorkerVerification, setWorkerApproval, reconcileWorkerApproval, submitReview`) |

### Not run / limitations

- **NOT RUN in this turn:** none of the required command categories; all required commands above were run.
- **MANUAL VERIFICATION REQUIRED:** Firebase Console/App Check setup and enforcement verification; real device/browser token-refresh UX; staging project verification; production-like reconciliation drill.
- **Test limitation (partial failure injection):** The suite proves fail-closed outcomes for stale/missing/rejected/conflicting states and reconciliation success. It does **not** force real mid-flight Auth/Firestore boundary failures (e.g. claim update throws after Firestore commit, or rollback exception after claim failure) because that requires fault injection hooks in Functions. Recovery paths are implemented and logged but fault-injection execution is manual/staging-only.

## 10. Manual actions still required

- Register/configure App Check in Firebase Console (Play Integrity/App Attest/reCAPTCHA), debug tokens, monitoring, staged enforcement.
- Create separate staging Firebase project for deploy verification.
- Run legacy worker review/reconciliation in staging first; admin approves legitimate workers via callable; no auto-approval.
- Ensure affected users refresh ID token/sign in after approval/revocation/reconciliation.
- Review `admin_logs` for `worker_approval_error` / `workerApprovalReconcileRequired` after any failed admin action.
- Deploy rules/functions/indexes only after explicit approval.

## 11. Remaining risks

- **High:** Legacy worker-role accounts without trusted approval will be blocked from `submitOffer` until admin review (intended fail-closed; rollout coordination required).
- **High:** App Check not production-enforced/verified.
- **High:** Legacy chat migration not executed (legacy chats denied by rules; usability impact remains).
- **Medium:** Partial-failure fault-injection not executed in emulator tests; rollback/error logging paths exist but need staging drill.
- **Medium:** No server-side rate limiting/quotas on callable abuse.
- **Medium:** Tasks remain readable by any signed-in user (broad read surface).
- **Medium:** Admin operational UI does not yet surface `workerApprovalReconcileRequired` errors/logs specially (error is returned; logs are server-controlled).
- **Low:** User must refresh token after approval/revocation/reconciliation.

## 12. Deployment status

- Firestore rules: **NOT deployed**
- Storage rules: **NOT deployed**
- Cloud Functions: **NOT deployed** (new `reconcileWorkerApproval` callable added locally)
- Indexes: **NOT deployed**
- Production data: **NOT modified**
- Legacy migrations: **NOT executed**
- Phase 3: **NOT started**

## 13. Final readiness decision

**CONDITIONAL GO** for Phase 2.11 authorization-integrity remediation acceptance (code/tests).

**NO-GO** for production deployment until manual/staging actions are completed: App Check enforcement/verification, staging deploy+fault/reconciliation drill, legacy worker review plan execution (admin-reviewed, no auto-approve), token-refresh UX verification, and legacy chat/rate-limit/task-read follow-ups.

All requested F1–F7 remediations are implemented with passing local/emulator tests; no High/Critical finding remains open in the F1–F7 code paths covered by tests, but production rollout remains blocked by operational verification and non-F1-F7 residual risks.
