# KAAM Phase 2.11.1 — Independent Read-Only Security Audit

**Date:** 2026-12-26  
**Project:** `C:\flutter dev\Projects\kaam` (`kaam-efa04`)  
**Branch:** `saif-ui` (required/actual)  
**Mode:** Audit-only. No source/rules/tests/config/docs modified except this report. No deploy. No production data changes. No migrations. No Phase 2.12/Phase 3.

## 1. Initial and final Git status

**Initial (before audit):**
```text
 M firestore.rules
 M functions/index.js
 M lib/admin/admin_service.dart
 M rules_tests/firestore.rules.test.mjs
 M rules_tests/functions.integration.test.mjs
?? docs/PHASE_2_10_TRUSTED_IDENTITY_REMEDIATION.md
?? docs/PHASE_2_11_AUTHORIZATION_INTEGRITY.md
```

**Final (after audit, before creating this report):** identical to initial.

**After report creation:** only `?? docs/PHASE_2_11_1_INDEPENDENT_SECURITY_AUDIT.md` added (this permitted file).

## 2. Branch / modification confirmation

- Branch remained `saif-ui`.
- No existing modified/untracked files were changed by this audit.
- No source code, rules, tests, configuration, or existing documentation was modified.
- No deployment or production-data changes occurred.

## 3. F1–F7 audit findings

### F1 — Admin direct-write bypass
- **Result:** PASS (with residual note).
- **Evidence:** `firestore.rules` users create/update (`match /users/{userId}`) requires `clientCannotCreateTrustedApprovalFields()` / `clientCannotWriteTrustedApprovalFields()` for both owner and admin-client paths. Trusted fields blocked include `workerApprovalStatus`, `workerApproved`, `workerApprovalReviewedBy/At/Reason/RequestedAt/UpdatedAt/ApprovedAt/RejectedAt`, `verificationStatus`, `verifiedAt`.
- Admin-client update still allows legitimate non-trusted fields because admin branch is `isAdmin() && notEscalatingToAdmin() && clientCannotWriteTrustedApprovalFields()` (no `userProtectedFieldsUnchanged()`/`ownerAllowedUserKeys()` restriction). This preserves account management (e.g. `accountStatus`).
- Owner cannot write trusted approval fields (blocked by allowed-key list + explicit guard).
- Only Admin SDK callables can write these fields (rules block clients; Admin SDK bypasses rules).
- Callable authorization enforced in `functions/index.js`: `setWorkerApproval`/`reconcileWorkerApproval` require auth + `token.admin==true`; `submitOffer` requires auth + approved worker invariant.
- **Tests:** Firestore rules suite includes admin direct-write denial and normal user denial (PASS).

### F2 — Auth/Firestore consistency
- **Result:** FAIL (Critical) because `workerApprovalReconcileRequired` is not enforced.
- **Evidence:** `functions/index.js` `assertApprovedWorkerForOffer()` (lines ~359-393) checks: admin token denied; role must be worker; profile exists; Firestore `workerApprovalStatus` must be exactly `approved`; claim `workerApproved===true` required. Pending/rejected/not_requested/missing/unknown/claim-missing/mismatch states fail closed.
- **CRITICAL GAP:** `assertApprovedWorkerForOffer()` does **not** check `workerApprovalReconcileRequired`. A worker with `workerApprovalReconcileRequired == true` can still be granted privileged operation access if Firestore status is `approved` and Auth claim is `true`.
- `setWorkerApproval()` normal success path (lines ~560-617) writes approval fields but **never clears `workerApprovalReconcileRequired`**. Therefore a previously flagged account can later become approved+claimed while the reconcile flag remains true.
- `reconcileWorkerApproval()` clears `workerApprovalReconcileRequired:false` (line ~734) but is not required by the enforcement path.
- **Other approval-related callables:** `requestWorkerVerification` does not grant privilege (sets pending only). `reconcileWorkerApproval` and `setWorkerApproval` are admin-only maintenance callables, not worker-privilege-granting operations. `submitOffer` is the privileged worker operation and uses `assertApprovedWorkerForOffer`.
- **Conclusion:** The requested reconcile-required fail-closed invariant is **not implemented**.

### F3 — Reset/revoke
- **Result:** PASS (code path) / operational caveat.
- **Evidence:** `lib/admin/admin_service.dart` `setVerificationStatus()` routes all actions (`verified/rejected/reset`) to callable `setWorkerApproval`; no direct Firestore approval-field reset remains. `reconcileWorkerApproval()` wrapper exists.
- `setWorkerApproval` reset action sets `workerApprovalStatus='not_requested'`, `workerApproved=false`, updates Auth claim to `workerApproved=false` (preserves existing claims), writes audit, sends notification, idempotent.
- Existing token refresh requirement is documented in `docs/PHASE_2_11_AUTHORIZATION_INTEGRITY.md`; stale token alone cannot bypass invariant because Firestore status is also required to be approved.
- **Caveat:** Admin client can no longer write audit logs due to F6 rule (good); `_log()` is best-effort swallow.

### F4 — State machine and idempotency
- **Result:** MOSTLY PASS with one gap.
- **Evidence (`functions/index.js`):** `approvalActionToStatus` supports approve/reject/reset. `isIdempotentApprovalNoop` returns true for same-state approve/reject/reset and returns `idempotent:true` with no audit write.
- Allowed transitions enforced: approve from `pending/not_requested/rejected`; reject from `pending/approved/not_requested`; reset from `approved/pending/rejected/not_requested`. Concurrent state change aborts.
- `requestWorkerVerification` allows `not_requested/rejected -> pending` reapplication, returns no-op for pending/approved.
- `approved -> approved` is idempotent no-op (no duplicate audit). Repeated reject/reset also no-op.
- **Gap:** normal successful transitions do not clear `workerApprovalReconcileRequired` (see F2). Also no explicit `approved -> rejected/reset` named state machine beyond allowed list (it is allowed, which is acceptable); `rejected -> approved` is allowed as admin override (explicitly documented in code comment/audit trail) — policy choice, not a bypass.

### F5 — Trusted verification fields
- **Result:** PASS.
- **Evidence:** `firestore.rules` owner create allowlist no longer includes `verificationStatus`; `clientCannotCreateTrustedApprovalFields()` blocks trusted fields on create. Update path blocks same fields via `clientCannotWriteTrustedApprovalFields()`.
- Rules tests verify owner cannot create/update trusted verification/approval fields.

### F6 — Admin audit logs
- **Result:** PASS.
- **Evidence:** `firestore.rules` `match /admin_logs/{logId}`: `allow read: if isAdmin(); allow create: if false; allow update, delete: if false;`.
- Trusted Admin SDK callables still write audit logs (`recordApprovalError`, approval transaction logs, reconciliation logs) because Admin SDK bypasses rules.
- Rules test confirms admin-client and normal user cannot fabricate audit logs.

### F7 — Test quality
- **Result:** PARTIAL / insufficient for critical reconcileRequired invariant.
- **Real boundary tests present (PASS):** valid admin approve/reject via callable; non-admin/unauth rejected; self-approval rejected; invalid target rejected; approved worker can submit after token refresh; pending/rejected/revoked workers cannot submit; stale approved claim + pending/missing Firestore denied; rejected Firestore + approved claim denied; repeated approval/revocation idempotent; server-generated audit has actual admin UID; reconcile restores missing-claim case.
- **Missing/weak:**
  - No test for `workerApprovalReconcileRequired == true` with approved Firestore + approved claim (critical missing case).
  - No fault-injection tests for Firestore-commit-then-claim-fail, rollback-fail, reconciliation-after-partial-failure. The suite proves fail-closed *states* but not actual boundary failure execution.
  - "Reconciliation restores consistent authorization" test covers missing-claim -> reconcile -> submit succeeds; it does not cover reconcileRequired flag being enforced/cleared in authorization path.
  - No test that a normal successful approval clears reconcileRequired.
  - No storage/rules test changes needed; existing suites still pass.

## 4. Reconciliation-required invariant assessment

- **Required invariant:** worker with `workerApprovalReconcileRequired` set must be denied privileged operations even if Firestore status and Auth claim both say approved.
- **Actual implementation:** **NOT ENFORCED** in `assertApprovedWorkerForOffer()` or any other privileged worker callable. Only `reconcileWorkerApproval()` touches the flag.
- **Are reconciliation-required workers definitely denied?** **NO.** They are denied only when the existing status/claim mismatch denies them; they are **not** denied when status is approved and claim is true but reconcileRequired is true.

## 5. Failure-scenario analysis (code trace)

### A. Firestore transaction fails before commit
- **Actual Firestore state:** unchanged (transaction not committed). `firestoreCommitted` remains false.
- **Actual Auth claim state:** unchanged (claim update not reached).
- **Privileged worker operations denied?** Yes, existing state remains in effect; no partial approval grant.
- **Reconcile flag:** unchanged.
- **Admin recovery:** error returned; can retry callable.

### B. Firestore commits, but Auth claim update fails
- **Code path:** enters `if (firestoreCommitted)` catch branch.
- **Actual Firestore state:** initially intended new status (e.g. approved/reset/rejected) committed; rollback attempted.
- **Actual Auth claim state:** unchanged (setCustomUserClaims failed).
- **Privileged worker operations denied?** Depends on rollback result (see C/D). If rollback succeeds, Firestore reverts to previous non-approved/previous state and claim is unchanged; usually denied by invariant. If rollback fails and intended status was `approved` but claim missing, denied by invariant (missing claim). If intended status was `reset/rejected`, denied (non-approved status).
- **Admin visibility:** rollback audit or error audit attempted.

### C. Auth claim update fails and Firestore rollback succeeds
- **Actual Firestore state:** reverted to previous status; `workerApprovalReconcileRequired=true` set by rollback transaction.
- **Actual Auth claim state:** unchanged (claim update failed).
- **Privileged worker operations denied?** Yes. Previous status/claim combination is preserved; reconcileRequired is set but not needed for denial in this case. If previous state was already inconsistent, invariant still fail-closes.
- **Reconcile flag:** set true.
- **Admin recovery:** callable returns "Approval claim update failed; state was reverted. Please retry."; rollback audit written. Admin can retry or reconcile.

### D. Auth claim update fails and Firestore rollback also fails
- **Actual Firestore state:** may remain at intended committed new status (rollback did not apply). Code attempts best-effort `set({workerApprovalReconcileRequired:true,...})` outside transaction.
- **Actual Auth claim state:** unchanged (claim update failed).
- **Privileged worker operations denied?** **Usually yes by current invariant, but not by reconcileRequired flag.** Examples: intended `approved` committed but claim not updated => denied because claim missing. Intended `reset/not_requested` or `rejected` committed => denied because Firestore not approved. **However, the reconcileRequired flag is not enforced**, so any future state where Firestore becomes approved and claim becomes true while flag remains true would be allowed.
- **Reconcile flag:** attempted set true (best effort; may also fail).
- **Admin recovery:** `worker_approval_error` audit attempted; callable throws reconciliation-required error. If audit/flag writes also fail, visibility is reduced to thrown error/client response only.

### E. Reconciliation attempted after D
- **Code path:** `reconcileWorkerApproval` reads Firestore status, sets claim to match status (`approved => true`, else false), then transaction sets `workerApproved` to match, clears `workerApprovalReconcileRequired`, writes reconciliation audit.
- **Actual Firestore state:** status remains as stored; reconcile flag cleared; workerApproved field aligned.
- **Actual Auth claim state:** aligned to Firestore status.
- **Privileged worker operations denied?** If reconciled to approved + claim true (and no other inconsistency), submitOffer would be allowed (after token refresh). If reconciled to non-approved, denied.
- **Admin recovery:** callable returns success; admin should ensure user token refresh.

### F. Reconciliation itself fails
- **Code path:** no special rollback/error-record wrapper beyond thrown HttpsError/exception; claim may be set before Firestore transaction clears flag.
- **Actual Firestore/claim state:** potentially inconsistent depending on failure point (claim set then Firestore reconcile transaction fails => claim aligned but reconcileRequired may remain true).
- **Privileged worker operations denied?** If claim aligned to approved and Firestore already approved, invariant would allow despite reconcileRequired still true (critical gap). If mismatch remains, denied.
- **Admin recovery:** callable error returned; admin can retry reconciliation (idempotent in effect).

**Atomicity note:** Auth custom claims and Firestore are not atomic. No fault-injection tests were executed.

## 6. Test results and exact commands

| Command | Result |
|---|---|
| `git status --short; Write-Output "==="; git branch --show-current` | PASS (evidence captured; `saif-ui`) |
| `node --check functions/index.js` | PASS |
| `flutter analyze` | PASS (`No issues found!`) |
| `flutter test` | PASS (`All tests passed!`, 15 tests) |
| `$env:JAVA_HOME="C:\Program Files\Eclipse Adoptium\jdk-25.0.2.10-hotspot"; $env:PATH="$env:JAVA_HOME\bin;$env:PATH"; firebase emulators:exec --project kaam-efa04-rules-test --only firestore "node --test rules_tests/firestore.rules.test.mjs"` | PASS (22 passed, 0 failed) |
| `$env:JAVA_HOME="C:\Program Files\Eclipse Adoptium\jdk-25.0.2.10-hotspot"; $env:PATH="$env:JAVA_HOME\bin;$env:PATH"; firebase emulators:exec --project kaam-efa04-rules-test --only storage "node --test rules_tests/storage.rules.test.mjs"` | PASS (5 passed, 0 failed) |
| `$env:JAVA_HOME="C:\Program Files\Eclipse Adoptium\jdk-25.0.2.10-hotspot"; $env:PATH="$env:JAVA_HOME\bin;$env:PATH"; firebase emulators:exec --project kaam-efa04-rules-test --only auth,functions,firestore,storage "node --test rules_tests/functions.integration.test.mjs"` | PASS (28 passed, 0 failed; loaded `acceptOffer, submitOffer, requestWorkerVerification, setWorkerApproval, reconcileWorkerApproval, submitReview`) |
| `git status --short; Write-Output "==="; git branch --show-current` (final) | Unchanged from initial |

## 7. Tests not executed and why

- **Fault-injection partial-failure tests (A-D/F boundary execution):** not executed; no fault-injection hooks/mocks in code and audit mode forbade source/test changes.
- **App Check/device/browser/staging verification:** not executed; requires Firebase Console / real devices / staging project / possible external state.
- **Production rules/functions deployment checks:** not executed; forbidden.
- **Migration/legacy data inspection on production:** not executed; forbidden.

## 8. Remaining security risks

| Severity | Finding |
|---|---|
| **Critical** | `workerApprovalReconcileRequired` is not enforced by `assertApprovedWorkerForOffer()` (`functions/index.js`), and `setWorkerApproval()` does not clear it on normal success. Reconcile-required workers are **not definitely denied** when Firestore is approved and claim is true. |
| **High** | Reconciliation/failure paths are not fault-injection tested; rollback/audit writes are best-effort and can lose visibility if logging also fails. |
| **High** | Legacy worker rollout lockout/conflict handling remains operationally unresolved (no migration executed; fail-closed will block unapproved worker-role users). |
| **High** | App Check not production-enforced/verified. |
| **High** | No server-side rate limiting/quotas on callable abuse. |
| **Medium** | `reconcileWorkerApproval` sets claim before Firestore transaction; if its Firestore transaction fails, claim/status may be aligned but reconcileRequired may remain uncleared or transient inconsistency may exist (not audited by tests). |
| **Medium** | Task/job read surface remains broad (`isSignedIn()` read). |
| **Medium** | Legacy chat migration not executed (legacy chats denied by rules; availability risk). |
| **Low** | Token refresh required after approval/revocation/reconciliation. |
| **Low** | Admin UI does not surface reconcileRequired/error-log states.

## 9. Final recommendation

**NO-GO**

Critical unresolved issue: reconcile-required invariant is not enforced in worker-privilege authorization (`assertApprovedWorkerForOffer`) and normal approval does not clear reconcileRequired. Production deployment must remain NO-GO. Do not start Phase 2.12 or Phase 3.