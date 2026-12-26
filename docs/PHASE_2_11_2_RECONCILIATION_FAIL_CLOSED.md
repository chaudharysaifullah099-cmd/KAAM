# KAAM Phase 2.11.2 — Critical Reconciliation Fail-Closed Remediation

**Date:** 2026-12-26  
**Project:** `C:\flutter dev\Projects\kaam` (`kaam-efa04`)  
**Branch:** `saif-ui` (unchanged)  
**Scope:** Fix Critical Phase 2.11.1 F2 finding (`workerApprovalReconcileRequired` not enforced). No deploy. No production data changes. No migrations. No Phase 2.12/Phase 3.

## 1. Initial / final Git status and preservation

**Initial status (before Phase 2.11.2):**
```text
 M firestore.rules
 M functions/index.js
 M lib/admin/admin_service.dart
 M rules_tests/firestore.rules.test.mjs
 M rules_tests/functions.integration.test.mjs
?? docs/PHASE_2_10_TRUSTED_IDENTITY_REMEDIATION.md
?? docs/PHASE_2_11_1_INDEPENDENT_SECURITY_AUDIT.md
?? docs/PHASE_2_11_AUTHORIZATION_INTEGRITY.md
```

**Final status (after Phase 2.11.2, before this report):**
```text
 M firestore.rules
 M functions/index.js
 M lib/admin/admin_service.dart
 M rules_tests/firestore.rules.test.mjs
 M rules_tests/functions.integration.test.mjs
?? docs/PHASE_2_10_TRUSTED_IDENTITY_REMEDIATION.md
?? docs/PHASE_2_11_1_INDEPENDENT_SECURITY_AUDIT.md
?? docs/PHASE_2_11_AUTHORIZATION_INTEGRITY.md
?? rules_tests/functions.reconcile_fault_injection.test.mjs
```

All existing modified/untracked work preserved. No reset/clean/stash/branch switch/commit/push. No deploy. No production data modified.

## 2. Root cause (Phase 2.11.1 Critical)

`assertApprovedWorkerForOffer()` (`functions/index.js`) required Firestore `approved` + Auth claim `workerApproved===true`, but did **not** deny when `workerApprovalReconcileRequired===true`. `setWorkerApproval()` also did not clear `workerApprovalReconcileRequired` on normal success. Therefore a worker could be privileged when Firestore was approved, claim was true, and reconcile-required flag was still true.

## 3. Authorization invariant (before / after)

### Before
Privileged worker access required: authenticated non-admin worker + Firestore `workerApprovalStatus=='approved'` + claim `workerApproved===true`. Missing/pending/rejected/mismatch denied. **ReconcileRequired not checked.**

### After (enforced)
Privileged worker access requires ALL:
1. Authenticated non-admin worker (admin tokens denied).
2. Trusted Firestore user doc exists and role is `worker`.
3. `workerApprovalStatus === 'approved'`.
4. Auth custom claim `workerApproved === true`.
5. `workerApprovalReconcileRequired !== true` (**mandatory deny barrier**).
6. No missing/malformed/unknown/conflicting deny state.

Missing/malformed/unknown/conflicting values fail closed. Reconciliation-required workers are denied even if status and claim are approved.

**Enforcement location:** `functions/index.js` `assertApprovedWorkerForOffer()` (used by `submitOffer`). No alternate worker-privilege callable path exists; offer creation is callable-only and rules block direct offer create.

## 4. Approval/rejection/reconciliation sequence (fail-closed)

Auth and Firestore are **not atomic**. The sequence keeps the deny barrier enabled until consistency is verified.

### setWorkerApproval (approve/reject/reset)
1. Auth/admin/target validation + explicit state-machine transition check. Idempotent no-op only when same state **and** `reconcileRequired` is false.
2. Firestore transaction: write intended approval state + audit metadata + `workerApprovalReconcileRequired=true` + `workerApprovalOpId` (deny barrier established before claim change).
3. Update Auth custom claim to intended value (`workerApproved` true for approve, false for reject/reset), preserving unrelated claims.
4. Verify claim via Admin Auth read.
5. Clear `workerApprovalReconcileRequired` only in a transaction that confirms same `opId` and same intended status.
6. On any failure after Firestore commit: **do not clear barrier**; record `worker_approval_error` (best effort); reassert reconcileRequired/opId (best effort); return error. Worker remains denied.

### reconcileWorkerApproval
1. Admin-only callable. Reads trusted Firestore status/role/target.
2. Idempotent no-op only when reconcileRequired is false and claim already matches trusted Firestore status.
3. Sets Auth claim to match trusted Firestore status (source of truth = Firestore intent, not claim).
4. Verifies claim applied.
5. Clears `workerApprovalReconcileRequired` only in transaction after confirming target/status/op consistency.
6. On failure: records error (best effort), leaves barrier enabled, returns error. Safe to retry.

### requestWorkerVerification
- Sets pending (unprivileged) state only; does not grant approval. Pending state is denied by invariant.

## 5. Failure handling / concurrency protection

- **Fail closed:** reconcileRequired barrier remains true on claim update failure, post-claim verification failure, or flag-clear failure.
- **No premature clear:** flag is cleared only after claim verification and status/opId confirmation.
- **Concurrency:** state transition checks current status; clear step requires matching `workerApprovalOpId` and status; stale clear is aborted. Reconcile aborts if status/op changes during transaction.
- **Audit/recovery:** `worker_approval_error` records written best-effort with opId/status/actor; callable returns reconciliation-required error.
- **Token refresh:** required after approval/revocation/reconciliation (documented).

## 6. Tests and exact results

### Commands/results (PASS)
| Command | Result |
|---|---|
| `node --check functions/index.js` | PASS |
| `flutter analyze` | PASS (`No issues found!`) |
| `flutter test` | PASS (15 passed) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only firestore "node --test rules_tests/firestore.rules.test.mjs"` | PASS (22 passed, 0 failed) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only storage "node --test rules_tests/storage.rules.test.mjs"` | PASS (5 passed, 0 failed) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only auth,functions,firestore,storage "node --test rules_tests/functions.integration.test.mjs"` | PASS (37 passed, 0 failed) |

### Mandatory 2.11.2 cases
- **A.** Approved Firestore + true claim + reconcileRequired true => DENIED. **PASS** (real callable test).
- **B.** Approved Firestore + true claim + reconcileRequired false => ALLOWED. **PASS**.
- **C.** Approved Firestore + missing/false claim => DENIED. **PASS**.
- **D.** Pending/rejected/not_requested + true claim => DENIED. **PASS**.
- **E.** Successful approval => claim+Firestore consistent, reconcile flag clears. **PASS**.
- **F.** Successful rejection/reset => claim revoked, non-approved persisted, flag clears. **PASS**.
- **G.** Auth update failure => reconcile flag remains true and privileged operation denied. **PASS (actual fault injection)** via `KAAM_TEST_FAIL_POINT=before_claim_update` with `firebase emulators:exec --project kaam-efa04-rules-test --only auth,functions,firestore "node --test rules_tests/functions.reconcile_fault_injection.test.mjs"` (1 passed, 0 failed).
- **H.** Final Firestore flag-clear failure => worker remains denied. **PASS (actual fault injection)** via `KAAM_TEST_FAIL_POINT=after_claim_before_clear` with same command (1 passed, 0 failed).
- **I.** Reconciliation success => consistent and flag clears. **PASS**.
- **J.** Reconciliation failure/unsafe state remains denied while flag true. **PASS** (real denied-state callable test; also fault-injection paths prove barrier remains on failure).
- **K.** Concurrent approve/reject cannot leave inconsistent granted access. **PASS** (real concurrent callable test; final state checked for no reconcileRequired+granted access).

### Fault injection method
Controlled test seam in `functions/index.js` (`maybeThrowTestFailPoint`, env `KAAM_TEST_FAIL_POINT`, default off). Used only by `rules_tests/functions.reconcile_fault_injection.test.mjs`. This is an actual runtime fault injection path (not a mock of authorization logic).

## 7. Tests not executed / limitations

- No production/staging deploy verification.
- No App Check Console/device/browser verification.
- No real Firestore outage/network partition fault injection beyond controlled seams.
- No production migration/legacy account reconciliation.
- Concurrency test proves no granted inconsistent access in exercised race; it does not prove every possible interleaving.

## 8. Remaining production blockers

- App Check not production-enforced/verified.
- Legacy worker approval rollout/reconciliation for existing worker-role accounts not executed (admin-reviewed, no auto-approve).
- No server-side rate limiting/quotas for callable abuse.
- Task/job reads remain broad (`isSignedIn()`).
- Legacy chat migration not executed.
- Staging verification and token-refresh UX verification required.
- Admin UI surfacing for reconcileRequired/error states still limited.

## 9. Exact files changed (Phase 2.11.2)

- `functions/index.js`
- `rules_tests/functions.integration.test.mjs`
- `rules_tests/functions.reconcile_fault_injection.test.mjs` (new test file)
- `docs/PHASE_2_11_2_RECONCILIATION_FAIL_CLOSED.md` (this report)

## 10. Final safety decision

**CONDITIONAL GO** — Critical defect fixed (reconcileRequired is now a mandatory fail-closed authorization barrier; approval/reconcile clear only after verification; fault-injection G/H passed).

**NO-GO for production deployment** until staging + App Check + legacy-worker rollout/reconciliation + rate-limit/read-surface/chat-migration operational verification are completed.
