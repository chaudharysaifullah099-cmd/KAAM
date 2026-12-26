# KAAM Phase 2.4 — Critical Backend Workflow Fixes

**Date:** 2026-12-26  
**Status:** Remediation applied and emulator-verified for targeted workflows. **Conditional NO-GO** (remaining gaps listed).  
**Scope:** Phase 2.4 only. No Firebase deploy. No Phase 3. No app/rules weakening.

## 1. Root causes

1. **`acceptOffer` transaction bug (CRITICAL):** `functions/index.js` performed `tx.get(...)` after `tx.update(...)` inside Firestore transaction, causing `FAILED_PRECONDITION`/`INTERNAL` (`Firestore transactions require all reads to be executed before all writes`) on valid acceptance path. Also used non-transactional discovery reads without full tx revalidation ordering.
2. **Chat integration mismatch (CRITICAL):** strict participant-only rules were in place, but Flutter chat UI/call sites did not pass the other participant UID and `addChatMessage` omitted `participants` when unknown. Chat IDs were name/subtitle based.
3. **Cross-user notification fabrication (HIGH):** Firestore rules allowed any signed-in user to create a notification for another user when `senderId==auth.uid` and `recipientId==target`.
4. **submitReview self-review gap (HIGH):** callable did not explicitly reject `clientId==workerId==uid` malformed self-review case.
5. **Storage negative test coverage gap:** only 2 basic storage tests existed.

## 2. Files changed

- `functions/index.js` — fixed `acceptOffer` transaction read/write ordering; tightened `submitReview` validation.
- `lib/client_screens/chat_screen.dart` — requires `otherUserId` before sending; passes participant ID.
- `lib/client_screens/task_card.dart` — passes worker ID to chat.
- `lib/client_screens/worker_profile_screen.dart` — passes worker ID to chat.
- `lib/client_screens/notification_screen.dart` — passes sender/other user ID when present.
- `lib/worker_screens/task_detail_screen.dart` — passes client/owner ID to chat.
- `lib/worker_screens/my_job_screen.dart` — passes client/owner ID to chat.
- `lib/worker_screens/worker_notification_screen.dart` — passes sender/other user ID when present.
- `lib/database/firestore_database_service.dart` — blocks chat writes without explicit participant IDs; always writes `participants`.
- `firestore.rules` — blocked client cross-user notification fabrication (self-notifications only; trusted backend for cross-user business events).
- `rules_tests/firestore.rules.test.mjs` — updated notification test to assert cross-user fabrication denied.
- `rules_tests/storage.rules.test.mjs` — added negative tests (unauth, invalid MIME, oversized, unauthorized overwrite/delete, admin access).
- `docs/PHASE_2_4_REMEDIATION.md` — this report.

## 3. Functions changes

### `acceptOffer` (`functions/index.js`)
- Preserved auth, ownership, status, and deterministic ID behavior.
- Added pre-read discovery (non-transactional) for related task/offer refs only for locating refs.
- **Inside transaction:** performs all `tx.get()` reads first (offer, task refs, existing job, competing offers), validates ownership/status/pending/job-not-exists, then performs all writes.
- Revalidates selected offer + task state from transactional reads before writes.
- Rejects competing pending offers for the same task owner/task relation (re-read in tx).
- Deterministic IDs preserved: `job_{resolvedTaskId}`, notification `offer_accept_{offerId}_{workerId}`.
- Prevents duplicate job creation by checking deterministic job doc in tx.
- Prevents partial updates (transaction atomicity).
- Does not mutate unrelated owner task docs.

### `submitReview` (`functions/index.js`)
- Preserved auth/ownership/completed-job checks and deterministic review ID `review_{jobId}_{uid}`.
- Added explicit self-review rejection (`workerId === uid`).
- Added review text max length validation (1000 chars).
- Keeps transaction read-before-write ordering and duplicate check.

## 4. Chat integration changes

- `ChatScreen` now requires `otherUserId` before sending; shows safe error when missing (no guessed IDs).
- All known chat navigation call sites now pass best-available UID fields:
  - worker task detail -> `task.ownerId/clientId`
  - worker my jobs -> `job.clientId/ownerId`
  - client worker profile -> `worker.id/workerId/uid`
  - client task card -> `task.workerId/acceptedWorkerId`
  - notification screens -> `item.senderId/otherUserId/userId` when present
- `FirestoreDatabaseService.addChatMessage` now refuses writes when fewer than 2 participant UIDs are known and always writes `participants`.
- Rules remain participant-only; no insecure legacy fallback restored.

**Legacy migration (no guessing):** legacy chats without `participants` or with name/subtitle IDs remain inaccessible under strict rules. Admin-assisted migration must map participant UIDs only from trustworthy confirmed relationships (job/offer/task records with both IDs). Ambiguous chats must be flagged for manual review; do not delete messages.

## 5. Notification security changes

- Firestore rules now block cross-user client notification item creation. Clients may only create notifications for themselves (and only with matching sender/recipient where present).
- Recipient can still read/update/delete own notifications (read-state management preserved).
- `acceptOffer` Cloud Function continues to create the offer-accepted notification server-side with deterministic event key.
- `addNotificationForUser` remains in code but is no longer usable by unprivileged clients for cross-user writes under rules (no current call sites found).

**Not fully completed:** job lifecycle/payment/verification/payout trusted notification functions were not implemented (no payment workflow exists). Do not claim those events are secured end-to-end.

## 6. Review validation changes

- Callable enforces: auth, jobId required, rating int 1–5, text <= 1000 chars, job exists, reviewer is job client/owner, worker exists, worker != reviewer, job Completed.
- Deterministic review doc ID: `review_{jobId}_{uid}`; transaction rejects existing review.
- Direct client Firestore review creation remains blocked by rules.

## 7. Emulator test results

### Flutter (local)
- `flutter pub get` — PASS
- `flutter analyze` — PASS (No issues found)
- `flutter test` — PASS (14/14)

### Functions package
- `npm install` in `functions/` — completed
- `npm test` in `functions/` — script placeholder (`No function tests configured`)

### Firestore rules (Firebase Emulator Suite, local)
- Command: `firebase emulators:exec --project kaam-efa04-rules-test --only firestore "node --test rules_tests/firestore.rules.test.mjs"`
- Result: **PASS** (script exited successfully)

### Storage rules (Firebase Emulator Suite, local)
- Command: `firebase emulators:exec --project kaam-efa04-rules-test --only storage "node --test rules_tests/storage.rules.test.mjs"`
- Result: **PASS** (script exited successfully)
- Added coverage: unauthenticated access denied, invalid MIME denied, oversized upload denied, unauthorized overwrite/delete denied, admin access allowed.

### Functions + Auth + Firestore + Storage emulator integration (local)
- Command: `firebase emulators:exec --project kaam-efa04-rules-test --only auth,functions,firestore,storage "node --test rules_tests/_phase24_fn_test.mjs"` (temporary script; deleted after run)
- Result: **PASS (17/17 assertions)**

Evidence (passed assertions):
- `acceptOffer happy path succeeds`
- selected offer accepted; other pending offer rejected; task moved to In Progress
- exactly one job created; correct client/worker refs
- deterministic notification created (`eventType=offer.accepted`)
- repeated acceptance rejected (`FAILED_PRECONDITION`)
- concurrent acceptance: exactly one success, exactly one job, one accepted/one rejected
- `submitReview` valid submission succeeds
- duplicate review rejected (`ALREADY_EXISTS`)
- invalid rating rejected
- self-review rejected
- concurrent review submissions: exactly one success, exactly one review

### Not executed / not fully provable
- Real Flutter end-to-end chat send against emulators (UI path not run in device/emulator integration test). Code-path inspection confirms participant ID guard + Firestore participant write.
- Live Firebase/Auth/FCM/App Check/Functions deploy verification.
- Full job lifecycle notification Cloud Functions (not implemented).

## 8. Remaining risks

- **Chat IDs are still name/subtitle based** (collision/PII risk) even though participant UIDs are now required; stable UID-pair chat IDs are recommended.
- Some chat entry points may still have missing participant IDs at runtime (notifications/legacy records); send is safely blocked, but UX needs follow-up.
- Legacy chat migration not performed; old conversations remain inaccessible until admin-reviewed migration.
- Cross-user business notifications are blocked from clients, but trusted server-side functions for job completion/payment/verification/payout are not implemented.
- `acceptOffer` still discovers candidate docs via non-transactional queries before tx (revalidated in tx) — residual TOCTOU window for newly created competing offers not returned by pre-query.
- Task document direct owner updates remain broad in rules (full state-machine field restriction not implemented).
- No App Check / no deployed rules/functions / no production monitoring.

## 9. Deployment instructions (DO NOT EXECUTE now)

```bash
# Review changes, then deploy only after migration/testing approval
firebase use kaam-efa04

# Deploy Firestore rules
firebase deploy --only firestore:rules --project kaam-efa04

# Deploy Storage rules
firebase deploy --only storage --project kaam-efa04

# Deploy Cloud Functions
cd functions && npm ci && cd ..
firebase deploy --only functions --project kaam-efa04
```

Pre-deploy requirements:
- Run Firestore/Storage/Functions emulator tests.
- Complete/approve legacy chat migration plan (no guessing IDs).
- Confirm client app version handles chat-unavailable cases gracefully.
- Do not deploy secrets.

## 10. Explicit GO / NO-GO decision

**NO-GO for production (conditional).**

Core Phase 2.3 blocker (`acceptOffer` transaction bug) is fixed and emulator-verified (happy path, repeat, concurrency, one-job invariants). Review self-review/duplicate/concurrency checks also pass in emulator. Notification fabrication by clients is blocked by rules.  
However, production still requires: chat migration + stable chat IDs/participant propagation audit, trusted functions for remaining business notifications/lifecycle events, task-state rule tightening, and live staged deployment validation. No Phase 3 started.