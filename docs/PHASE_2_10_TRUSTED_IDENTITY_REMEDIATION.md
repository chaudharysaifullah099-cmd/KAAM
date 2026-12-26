# KAAM Phase 2.10 — Trusted Identity & Security Remediation

**Date:** 2026-12-26  
**Project:** `C:\flutter dev\Projects\kaam` (`kaam-efa04`)  
**Branch:** `saif-ui` (unchanged)  
**Scope:** Trusted worker authorization + targeted security remediation. No Phase 3. No deploy. No production data changes.

## 1. Initial branch and Git status

- Branch: `saif-ui`
- `git status --short` (before Phase 2.10 edits):

```text
 M docs/PRODUCTION_BACKEND_AUDIT.md
 M firestore.rules
 M functions/index.js
 M lib/database/database_service.dart
 M lib/database/firestore_database_service.dart
 M lib/main.dart
 M lib/worker_screens/task_detail_screen.dart
 M macos/Flutter/GeneratedPluginRegistrant.swift
 M pubspec.lock
 M pubspec.yaml
 M rules_tests/firestore.rules.test.mjs
 M rules_tests/functions.integration.test.mjs
 M windows/flutter/generated_plugin_registrant.cc
 M windows/flutter/generated_plugins.cmake
?? docs/PHASE_2_6_INDEPENDENT_SECURITY_AUDIT.md
?? docs/PHASE_2_7_SECURITY_REMEDIATION.md
?? docs/PHASE_2_8_MARKETPLACE_SECURITY.md
?? docs/PHASE_2_9_SECURITY_INTEGRATION.md
```

## 2. Existing uncommitted changes preserved

All existing uncommitted changes were preserved. No reset/stash/clean/discard/branch switch/commit/push.

## 3. Security issues identified

- **Critical (Phase 2.9 residual):** worker role was self-selected (one-time) and `submitOffer` accepted any explicit `role==worker` without admin approval.
- Admin portal worker verification used direct Firestore writes (`verificationStatus`) and did not set trusted approval claim/state.
- No trusted worker approval callable/audit/claim workflow existed.
- Existing workers may have `role==worker` without trusted approval (legacy reconciliation needed).
- App Check still not production-enforced/verified (Console/device/manual).
- No server-side rate limiting/quotas for callable/write abuse.
- Legacy chat migration still not executed.
- Task reads remain broad (`isSignedIn()`).

## 4. Final Worker authorization architecture

### States
- **Registered user:** Firebase Auth user + user doc.
- **Worker applicant (self-selected role):** `role=='worker'` but no trusted approval. **No privileged worker access.**
- **Approved Worker:** `role=='worker'` AND trusted admin approval (`workerApprovalStatus=='approved'` and/or custom claim `workerApproved==true`, set by trusted admin callable). Privileged worker actions allowed.
- **Rejected Worker:** `role=='worker'` with `workerApprovalStatus=='rejected'` (and claim false). No privileged worker access.
- **Pending:** `workerApprovalStatus=='pending'` via `requestWorkerVerification`. No privileged worker access.

### Enforcement
- `submitOffer` now requires: authenticated caller, non-admin token, `role=='worker'`, user profile exists, and trusted approval (`workerApprovalStatus=='approved'` or `workerApproved==true` claim). Pending/rejected/missing/false/conflicting states fail closed.
- Conflicting state (`workerApproved` claim true but Firestore status explicitly `rejected`) fails closed.
- A user with only `role:'worker'` in Firestore is **not** considered approved.

## 5. Application and approval workflow

- Worker selects role in existing UI (one-time; rules prevent later role change). This creates applicant state only.
- `requestWorkerVerification` callable (authenticated worker only) sets `workerApprovalStatus='pending'` and writes audit log. It grants no privileges.
- Admin reviews in existing Admin Portal Users tab.
- Admin approval/rejection goes through trusted callable `setWorkerApproval` (admin claim required). Admin UI `AdminService.setVerificationStatus` now calls this callable for approve/reject.
- Rejection sets rejected status + claim false + audit + notification.
- Approval sets approved status + claim true + audit + notification.
- Self-approval blocked (`targetUserId == adminUid` rejected). Non-admin rejected. Unauthenticated rejected. Non-worker target rejected.

## 6. Custom-claim design and token-refresh behavior

- Claim used: `workerApproved: true|false` (custom claim on Firebase Auth user).
- Existing claims are preserved when updating (`admin` preserved; admin claim is never granted by this flow).
- `setWorkerApproval` reads existing claims, merges `workerApproved`, and writes claims via Admin SDK.
- Firestore approval fields are also written in a transaction after claim update; on Firestore failure, function attempts claim rollback to previous value (best effort).
- **Token refresh:** client ID token may be stale after approval/rejection. User must sign out/in or force token refresh (`getIdToken(true)`) before claim-based checks reflect changes. Server-side `submitOffer` also checks trusted Firestore `workerApprovalStatus` (admin-set via callable) to reduce stale-token lockout while remaining trusted.

## 7. Admin approval security

- Admin-only callable (`request.auth.token.admin == true`).
- Target must exist and be a worker account.
- Admin cannot review own account.
- Admin account cannot be modified as worker applicant.
- Audit log written (`worker_approved` / `worker_rejected`) with actor UID, target UID, previous/new status, reason, timestamp.
- Trusted notification sent to target user.
- Admin UI approve/reject now uses callable; reset uses direct admin write but does not grant approval.

## 8. Legacy Worker reconciliation plan (NOT executed)

1. Export users where `role=='worker'` and `workerApprovalStatus` is missing/not approved.
2. Export conflicts: claim approved but status missing/rejected, status approved but claim missing, role not worker but approval fields present.
3. Classify: verified/active workers (admin-reviewed evidence) vs unverified/pending vs rejected.
4. Admin reviews and approves legitimate workers via `setWorkerApproval` callable (staging first).
5. Do not auto-approve. Do not modify production records.
6. After approval, users refresh token/sign in again.

## 9. App Check status

- Debug providers debug-only; release providers configured in code for Android/iOS/Web (Phase 2.9).
- Web release requires `APP_CHECK_WEB_SITE_KEY` dart-define.
- No production enforcement enabled. No Console changes made.
- **Manual required:** Firebase Console provider registration (Play Integrity/App Attest/reCAPTCHA), debug token registration, monitor mode, staged enforcement, physical device/browser verification.

## 10. Rate-limiting findings

- Existing duplicate protections: deterministic offer ID (`offer_{taskId}_{workerId}`) + transaction duplicate-active rejection; deterministic review ID; deterministic job/notification IDs.
- `requestWorkerVerification` is idempotent for pending/approved states.
- **No server-side rate/quota limiting implemented** for callable frequency (offers/messages/requests). Requires trusted counters/App Check enforcement/backend quota. Not claimed.

## 11. Task read-access findings

- Tasks remain readable by signed-in users (`isSignedIn()`) for marketplace browsing compatibility.
- Task writes constrained by strict allowlists; privileged transitions remain server-side.
- No change made to broaden/narrow reads without full workflow migration; residual least-privilege gap documented.

## 12. Chat security findings

- Strict two-participant deterministic UID chat remains; fail-closed on missing/invalid UID.
- Legacy chats remain denied by rules (no permissive fallback).
- No migration executed. Navigation entry points still fail closed when trusted UID unavailable.

## 13. Notification and audit integrity

- Cross-user client notification creation remains blocked.
- Owner read-state updates only.
- Approval/rejection notifications are server-generated in `setWorkerApproval`.
- Audit logs are admin-create, immutable in rules; approval callable writes audit records via Admin SDK.
- Deterministic notification IDs used for approval status notifications.

## 14. Exact files changed (Phase 2.10)

- `functions/index.js` — added `requestWorkerVerification` and `setWorkerApproval` trusted callables; added trusted worker-approval check to `submitOffer`; claim preservation/rollback handling.
- `lib/admin/admin_service.dart` — admin approve/reject now calls `setWorkerApproval` callable.
- `rules_tests/functions.integration.test.mjs` — updated worker fixtures to approved state; added pending/rejected worker blocked, request verification, and setWorkerApproval unauth/non-admin tests.
- `docs/PHASE_2_10_TRUSTED_IDENTITY_REMEDIATION.md` — this report.

Pre-existing uncommitted changes preserved.

## 15. Test results

| Command | Result |
|---|---|
| `node --check functions/index.js` | PASS |
| `flutter analyze` | PASS (`No issues found!`) |
| `flutter test` | PASS (`All tests passed!`, 15 tests) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only firestore "node --test rules_tests/firestore.rules.test.mjs"` | PASS (20 passed, 0 failed) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only storage "node --test rules_tests/storage.rules.test.mjs"` | PASS (5 passed, 0 failed) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only auth,functions,firestore,storage "node --test rules_tests/functions.integration.test.mjs"` | PASS (18 passed, 0 failed; loaded `acceptOffer, submitOffer, requestWorkerVerification, setWorkerApproval, submitReview`) |

**Not run / manual:** admin-claim-positive `setWorkerApproval` emulator test (test harness lacks custom-claim token minting helper), real device/browser App Check, staging/production verification.

## 16. Manual Firebase Console actions

- Register/configure App Check providers and debug tokens; monitor then enforce.
- Create separate staging project.
- Run admin-reviewed legacy worker reconciliation (approve legitimate workers via callable) in staging/prod only with approval.
- Ensure approved workers refresh ID token/sign in after approval.
- Deploy functions/rules/indexes only after explicit approval.

## 17. Remaining risks

- **High:** Existing legacy workers (role=worker, no trusted approval) will be blocked from submitOffer until admin approval/migration.
- **High:** App Check not production-enforced/verified.
- **High:** Legacy chat migration not executed.
- **Medium:** `setWorkerApproval` admin-claim-positive path not covered by emulator integration test (code path implemented; non-admin/unauth covered).
- **Medium:** user create rules still allow client to set `verificationStatus` on create (does not grant privileged submitOffer access because submitOffer requires trusted approval status/claim; but field is noisy).
- **Medium:** admin direct Firestore user update can still write approval-like fields except as constrained by business process; callable path is used by UI. (Admin SDK bypasses rules anyway; admin is trusted.)
- **Medium:** no server-side rate limiting.
- **Medium:** task reads broad.
- **Low:** token refresh required after approval for claim-based checks.

## 18. Deployment status

- Firestore rules: **NOT deployed**
- Storage rules: **NOT deployed**
- Cloud Functions: **NOT deployed**
- Indexes: **NOT deployed**
- Production data: **NOT modified**

## 19. Final readiness decision

**NO-GO** (for production).

Critical criterion status: **addressed in code/tests** — a user cannot obtain privileged worker access by selecting Worker during registration or editing their Firestore profile; `submitOffer` fails closed unless trusted admin approval state/claim is present. Approval is performed by trusted admin callable with audit/notification.

Overall production remains NO-GO due to remaining high-risk operational/security gaps: App Check not enforced/verified, legacy worker reconciliation/migration not executed, legacy chat migration unresolved, no rate limiting, staging/live verification not completed. No Phase 3 started.
