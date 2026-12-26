# KAAM Phase 2.2 — Critical Production Security Remediation

**Date:** 2026-12-26  
**Status:** Incremental remediation applied (NOT production-ready). **NO-GO.**  
**Scope:** Phase 2.2 only. No deployment performed. No Phase 3 started.

## 1. Issues fixed (this phase)

### Legacy chat security (CRITICAL) — partially remediated
- Removed insecure Firestore rules fallback that allowed signed-in users to access chats without `participants`.
- Chat reads/creates/updates now require explicit participant membership (`participants` list containing auth UID).
- Chat create requires valid participants (>=2, includes auth UID). Participant membership cannot be changed by members (`participantsUnchanged`).
- Message create requires participant membership and `senderId == auth.uid`.
- Flutter chat service now writes `senderId` and sets `participants` when known participant IDs are provided.
- Flutter `ChatScreen` accepts optional `otherUserId` and passes it to service.

**Not fully fixed:** existing chat UI/callers still mostly do not provide the other participant UID; legacy chats without participants become inaccessible until migrated (intentional secure behavior, but migration required).

### Server-authoritative offer acceptance (CRITICAL) — code implemented, not deployed/tested in Functions emulator
- Added callable Cloud Function `acceptOffer` (`functions/index.js`) with auth check, ownership/status validation, transaction, deterministic job ID (`job_{taskId}`), competing-offer rejection, task status update, and deterministic notification ID.
- Flutter client now calls `acceptOffer` callable (`cloud_functions` added) instead of direct client transaction.
- Firestore rules now block direct client offer acceptance/rejection status changes and block direct client job create/update/delete.

**Residual risk:** function not emulator-tested/deployed; rules still allow broad task updates by owner (task-state bypass not fully closed at rule field level); competing-offer query is pre-transaction (re-reads refs in tx).

### Trusted notifications (HIGH) — partially remediated
- `acceptOffer` function writes notification server-side with `eventType`/`eventKey`.
- Rules still allow client-created notifications when sender/recipient match auth UID (business-event fabrication still possible for non-function events).

### Review integrity (HIGH) — partially remediated
- Added callable Cloud Function `submitReview` with auth/job completion/ownership checks and deterministic review ID (`review_{jobId}_{uid}`).
- Flutter client now calls `submitReview` callable.
- Firestore rules now block direct client review creation.

**Residual risk:** function not emulator-tested/deployed; no review aggregate update; legacy jobs missing required linkage may fail.

### Storage security verification — partially verified
- Existing storage emulator tests still pass (2/2). No new negative cases added in this phase.

## 2. Functions implemented (code only)

- `functions/index.js`
  - `acceptOffer` (callable): auth + task/offer validation + transaction + deterministic job/notification IDs.
  - `submitReview` (callable): auth + job completion/ownership validation + deterministic review ID.
- **Not deployed. Not Functions-emulator tested.**

## 3. Firestore and Storage rule changes

### Firestore (`firestore.rules`)
- Removed legacy chat no-participants access fallback; participant-only chat read/create/update/message access.
- Disallowed participant membership changes by chat members.
- Blocked direct client offer acceptance/rejection status updates (worker may still edit own offer fields but cannot change status).
- Blocked direct client job create/update/delete (admin only; Functions bypass rules).
- Blocked direct client review creation (admin/Function path required).

### Storage (`storage.rules`)
- No changes this phase (existing rules remain).

## 4. Client changes

- `pubspec.yaml` / `pubspec.lock`: added `cloud_functions`.
- `lib/database/firestore_database_service.dart`: `acceptOfferTransaction` and `addReview` now call Cloud Functions; added `cloud_functions` import.
- `lib/client_screens/chat_screen.dart`: accepts optional `otherUserId` and passes participant ID when available.
- Existing task-offer/review UI continues to use updated service methods.

## 5. Migration strategy (required before enabling chat access)

**Do not auto-migrate ambiguous chats. Do not delete messages.**

1. Export/report legacy chats where `participants` is missing.
2. For each chat, attempt deterministic participant recovery only from trustworthy references (existing job/offer/task docs containing both UIDs). If not deterministically recoverable, flag for authorized Admin review.
3. Create admin-only migration script (dry-run first) that writes `participants` and `migrationStatus` metadata; never guesses.
4. Validate with emulator tests and sampled manual checks.
5. Keep audit report of migrated vs flagged chats.
6. Only after migration, keep strict participant-only rules (already applied in rules source).

**Rollback:** restore previous ruleset from version control / Firebase console rules history (after review) if migration causes access issues; do not delete chat data.

## 6. Test results

### Local (executed)
- `flutter pub get` — PASS
- `flutter analyze` — PASS
- `flutter test` — PASS (14/14)

### Firestore emulator (executed)
- `firebase emulators:exec --project kaam-efa04-rules-test --only firestore "node --test rules_tests/firestore.rules.test.mjs"` — **PASS (11/11)**
  - includes new checks: legacy chat without participants denied; direct job creation blocked; direct client review creation blocked; direct client offer accept/reject blocked.

### Storage emulator (executed previously in Phase 2, rules unchanged)
- **PASS (2/2)** (no new storage tests added this phase)

### Not executed
- Cloud Functions emulator tests (not run)
- Concurrency tests for `acceptOffer` (not run)
- Duplicate review direct-write race test against Functions (not run)
- Extended storage negative tests (MIME/size/overwrite/delete/unauth) (not added)
- Live Firebase end-to-end tests

## 7. Remaining security risks

- Chat migration not performed; legacy chats will be denied by strict rules until migrated.
- Chat callers still do not consistently provide participant UIDs.
- Cloud Functions not deployed/emulator-tested.
- Task owner can still perform some direct task updates (full field-level state-machine restriction not implemented).
- Notification fabrication still possible for non-function client-created notifications (sender/recipient check only).
- No FCM server sender integration.
- No App Check enforcement.
- Concurrency/race behavior not verified.

## 8. Required Firebase Console configuration

- Enable Cloud Functions (Blaze plan may be required for deployment) and deploy reviewed functions.
- Deploy updated Firestore rules after migration plan is approved.
- Ensure Firebase Auth providers/domains configured (existing).
- Configure App Check (Android Play Integrity / debug provider; Web reCAPTCHA) before enforcement.

## 9. Exact deployment commands (NOT executed)

```bash
firebase use kaam-efa04

# Deploy Firestore rules (after migration readiness review)
firebase deploy --only firestore:rules --project kaam-efa04

# Deploy functions (after review/testing)
firebase deploy --only functions --project kaam-efa04

# Deploy storage rules if needed
firebase deploy --only storage --project kaam-efa04
```

## 10. Explicit GO / NO-GO decision

**NO-GO.**

Reason: critical remediation code/rules were added, but Cloud Functions are not emulator-tested/deployed, chat migration is not completed, notification fabrication is still partially possible, and required concurrency/storage-negative tests are missing. Do not claim production readiness.