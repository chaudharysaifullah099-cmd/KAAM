# KAAM Phase 2.5 — Final Security Closure

**Date:** 2026-12-26  
**Project:** `C:\flutter dev\Projects\kaam` (`kaam-efa04`, Android `com.example.kaam`)  
**Branch:** `saif-ui` (not changed)  
**Scope:** Targeted security closure only. No Phase 3. No Firebase deploy. No production data changes.

## 1. Executive summary

Phase 2.5 revalidated Phase 2.4 findings against current code, applied targeted fixes for remaining chat/notification/test-suite gaps, and added a permanent emulator-backed integration test suite. The critical `acceptOffer` transaction bug fixed in Phase 2.4 remains fixed and is now covered by a permanent Functions integration test. Chat creation now uses deterministic UID-pair chat IDs and requires explicit participant UIDs. Client cross-user notification fabrication remains blocked by rules, and owner notification updates are now restricted to read-state fields.

**Decision: NO-GO for production.** Core Phase 2 blockers are materially reduced and emulator-verified, but production still requires migration of legacy chats, staged deployment/configuration, App Check rollout, and server-side coverage for remaining business events not yet implemented.

## 2. Phase 2.4 findings revalidated (against current code)

| Phase 2.4 finding | Revalidation | Status |
|---|---|---|
| `acceptOffer` read-after-write transaction bug | `functions/index.js` now performs pre-read discovery, then transaction reads (`offer`, task docs, existing job, competing offers) before any writes. | Fixed / verified in emulator |
| `submitReview` missing self-review guard | `functions/index.js` rejects `workerId === uid`; validates rating 1-5 int and text length <= 1000. | Fixed / verified in emulator |
| Chat call sites missing participant UID | All known `ChatScreen` call sites pass best-available UID fields; `ChatScreen` blocks send when `otherUserId` missing. | Partially fixed (safe fail-closed) |
| Chat write path allowed missing participants | `FirestoreDatabaseService.addChatMessage` now requires exactly 2 valid participant UIDs and writes deterministic UID chat ID. | Fixed for new writes / legacy migration pending |
| Cross-user notification fabrication allowed by rules | `firestore.rules` now denies cross-user client creates; owner-only self create allowed. | Fixed |
| Temporary integration test script deleted | Permanent `rules_tests/functions.integration.test.mjs` added with npm script. | Fixed |

## 3. Root causes of remaining vulnerabilities

- **Legacy chat data model:** existing chats/messages may have no `participants` and/or name-based IDs; safe UID mapping is not always knowable from stored data.
- **Client-driven task/job lifecycle:** only offer acceptance and review submission are server-authoritative; other lifecycle transitions remain client/rule driven.
- **Notification trust boundary incomplete:** rules block client cross-user fabrication, but not all business events have trusted Cloud Functions (payment/payout/verification/job lifecycle events beyond offer acceptance are not implemented as trusted workflows).
- **App Check not enforced:** callable functions accept authenticated requests but do not enforce App Check; enabling blindly could break existing clients.
- **Broad task read/update model:** tasks remain readable by signed-in users and owner updates are broader than a strict field-level state machine.

## 4. Files changed (Phase 2.5)

- `lib/database/firestore_database_service.dart` — deterministic UID-pair chat ID (`chat_<uidA>_<uidB>`), strict participant validation, no chat write without 2 participants.
- `lib/client_screens/chat_screen.dart` — fail-closed message send when other participant UID is missing.
- `lib/client_screens/task_card.dart` — pass worker UID to chat.
- `lib/client_screens/worker_profile_screen.dart` — pass worker UID to chat.
- `lib/client_screens/notification_screen.dart` — pass sender/other UID when present.
- `lib/worker_screens/task_detail_screen.dart` — pass client/owner UID to chat.
- `lib/worker_screens/my_job_screen.dart` — pass client/owner UID to chat.
- `lib/worker_screens/worker_notification_screen.dart` — pass sender/other UID when present.
- `firestore.rules` — chat participants tightened to exactly 2 distinct UIDs including auth user; notification updates restricted to read-state fields; cross-user notification create blocked.
- `functions/index.js` — `acceptOffer` transaction ordering fix (from Phase 2.4, retained) and `submitReview` self-review/text-length validation.
- `rules_tests/firestore.rules.test.mjs` — added invalid/missing chat participant rule test; updated notification fabrication denial expectation.
- `rules_tests/storage.rules.test.mjs` — added unauth/MIME/oversize/overwrite/delete/admin-access negative tests.
- `rules_tests/functions.integration.test.mjs` — **new permanent** Functions emulator integration suite.
- `rules_tests/package.json` — added permanent test scripts.
- `test/chat_identity_test.dart` — deterministic chat ID unit test.
- `docs/PHASE_2_5_SECURITY_CLOSURE.md` — this report.

## 5. Chat security and migration status

### Implemented
- Deterministic direct-chat ID from authenticated UIDs: sorted pair -> `chat_uidA_uidB`.
- Same two users resolve to same chat ID regardless of initiator (unit-tested).
- New chat writes require exactly 2 non-empty unique UIDs including current user; missing/invalid participant throws safe error.
- Messages include `senderId == current auth uid`.
- Firestore rules require participant membership for chat read/create/update/message create; participants must be exactly 2 distinct strings and include auth UID.
- Participant mutation by ordinary clients blocked (`participantsUnchanged`).
- No identity derived from display names/task titles for participant IDs.

### Migration status (legacy chats)
- **Not migrated (no live data changes).**
- Legacy chats without valid `participants` remain denied by rules (intentional fail-closed).
- Safe migration candidates: only chats that can be deterministically mapped to two UIDs from trusted records (confirmed job/offer/task linkage containing both IDs).
- **Cannot auto-migrate safely:** chats with only display-name/subtitle identity, ambiguous/multiple candidate users, or missing trustworthy linkage.
- **Plan (non-destructive):** export inventory of chats missing valid participants; generate dry-run mapping report; admin-review ambiguous cases; apply admin-scripted participant backfill only for deterministic matches; mark migrated records with audit metadata; keep originals/messages untouched; re-run emulator/rule tests before any deploy.

## 6. Notification integrity status

### Implemented
- Client cross-user notification creation blocked in Firestore rules.
- Owner can create own notification only (sender/recipient must match self when present).
- Owner notification updates restricted to `read`, `readAt`, `updatedAt`; protected fields (`senderId`, `recipientId`, `eventType`, `eventKey`) cannot be changed.
- Owner/admin can delete own/admin-manage notifications as before.
- `acceptOffer` Cloud Function creates deterministic server-side notification (`eventKey=offer_accept_{offerId}_{workerId}`, includes `eventType`, `recipientId`, `senderId`).

### Remaining
- No trusted Cloud Functions for job completion, payment, payout, refund, or verification business notifications (and no real payment workflow exists). These must not be claimed secure.
- Client self-notifications still exist for local UX; they are self-addressed only.

## 7. Cloud Functions security status

### `acceptOffer`
- Auth required (`UNAUTHENTICATED` when missing).
- Ownership check: task owner must match caller.
- Input validation: offerId required.
- Transaction-safe: all tx reads before writes.
- Deterministic IDs: `job_{taskId}`, `offer_accept_{offerId}_{workerId}`.
- Idempotency/retry safety: repeated acceptance rejected; deterministic job doc prevents duplicate job.
- Concurrency: emulator test shows exactly one success / one job / one accepted+one rejected.
- Errors: uses `HttpsError` codes; no secrets returned.

### `submitReview`
- Auth required.
- Ownership/eligibility checks: caller must be job client/owner; worker must exist; worker cannot be reviewer; job must be Completed.
- Input validation: jobId required, rating integer 1-5, text <= 1000 chars.
- Deterministic ID: `review_{jobId}_{uid}`.
- Duplicate/concurrency safe: tx checks existing review before set; emulator concurrent test yields one success/one review.
- Direct client Firestore review create blocked by rules.

### App Check
- **Not enforced** in Functions or client config (current status).
- Risk: authenticated-but-abusive automated traffic is not App Check-gated.
- Safe staged plan: enable App Check in Firebase Console (monitor mode first), add debug tokens for dev/test, instrument Flutter clients, observe metrics, then enforce for Functions/Firestore/Storage only after production clients verified.

## 8. Permanent automated test suite structure

- `rules_tests/firestore.rules.test.mjs` — Firestore rules regression/security tests (runs under Firestore emulator).
- `rules_tests/storage.rules.test.mjs` — Storage rules negative/positive tests (runs under Storage emulator).
- `rules_tests/functions.integration.test.mjs` — permanent callable Functions integration tests (Auth + Functions + Firestore + Storage emulators).
- `test/chat_identity_test.dart` — Flutter unit test for deterministic chat ID.

NPM scripts (`rules_tests/package.json`):
- `npm run test:firestore`
- `npm run test:storage`
- `npm run test:functions`

## 9. Exact test commands and results

| Command | Result |
|---|---|
| `flutter pub get` | PASS |
| `flutter analyze` | PASS ("No issues found") |
| `flutter test` | PASS (15/15) |
| `node --check functions/index.js` | PASS (no output/error) |
| `npm install` (`functions/`) | Completed earlier in Phase 2.4 (deps present) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only firestore "node --test rules_tests/firestore.rules.test.mjs"` | PASS (exit code 0) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only storage "node --test rules_tests/storage.rules.test.mjs"` | PASS (exit code 0) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only auth,functions,firestore,storage "node --test rules_tests/functions.integration.test.mjs"` | PASS (exit code 0) |

**Not run:** live Firebase integration tests, real device end-to-end chat flow against emulators, App Check enforcement tests, production deploy verification. No production deployment occurred.

## 10. Remaining risks

- Legacy chats without participant UIDs remain inaccessible until admin-reviewed migration (safe fail-closed, but UX/data migration work remains).
- Chat IDs are now deterministic UID pairs for new writes; older name/subtitle chat docs are not auto-migrated.
- No trusted backend functions for job completion/payment/verification/payout notifications; only offer-acceptance notification is server-side.
- App Check not enabled/enforced.
- Rules still allow broad signed-in task reads and owner task updates (not a strict field-level workflow state machine).
- `acceptOffer` still uses non-transactional pre-queries for discovery (authoritative state rechecked in tx) — residual TOCTOU discovery window.
- FCM delivery is client-token capture only; no trusted server push sender.

## 11. Safe deployment instructions (future, authorized only)

Do not execute now.

1. Backup/export relevant Firestore metadata and confirm rollback owner.
2. Run full emulator suite:
   - `firebase emulators:exec --project kaam-efa04-rules-test --only firestore "node --test rules_tests/firestore.rules.test.mjs"`
   - `firebase emulators:exec --project kaam-efa04-rules-test --only storage "node --test rules_tests/storage.rules.test.mjs"`
   - `firebase emulators:exec --project kaam-efa04-rules-test --only auth,functions,firestore,storage "node --test rules_tests/functions.integration.test.mjs"`
3. Run Flutter checks: `flutter analyze` and `flutter test`.
4. Review legacy chat migration dry-run report (no guessed UIDs).
5. Deploy in order after approval:
   - `firebase deploy --only functions --project kaam-efa04`
   - `firebase deploy --only firestore:rules --project kaam-efa04`
   - `firebase deploy --only storage --project kaam-efa04`
6. Enable App Check in monitor mode first; enforce later after client verification.
7. Smoke-test auth, chat, offer acceptance, review submission, notifications, and admin flows with real test accounts (not fake production data).

## 12. Explicit GO / NO-GO decision

**NO-GO.**

Critical implementation/test gaps from Phase 2.4 were closed (acceptOffer transaction fixed + permanent emulator tests; review self-review/duplicate checks; chat deterministic UID IDs; cross-user notification fabrication blocked). Remaining production blockers are legacy chat migration, missing trusted backend coverage for unimplemented business-event notifications, App Check not enforced, and no staged live deployment validation.

## Security area status

| Security area | Status | Evidence | Remaining risk |
|---|---|---|---|
| Chat | Partially fixed | Deterministic UID-pair chat ID in `FirestoreDatabaseService`; ChatScreen requires `otherUserId`; rules require 2 participant UIDs + membership + sender match; Firestore rules tests pass; Flutter chat identity unit test passes | Legacy chats without participant UIDs not migrated; some runtime paths may lack IDs and will fail closed; chat IDs changed for new writes only |
| Notifications | Partially fixed | Rules block cross-user client creates and restrict owner updates to read-state; `acceptOffer` creates deterministic server-side notification; rules tests pass; function integration tests pass | No trusted functions for job completion/payment/verification/payout events; self-notifications still client-written |
| Cloud Functions | Partially fixed | `acceptOffer`/`submitReview` auth+validation+tx+deterministic IDs; emulator integration tests pass (happy/repeat/concurrent/duplicate) | Only 2 workflows covered; App Check not enforced; non-tx pre-queries remain for discovery |
| Firestore rules | Improved | Participant-only chat, no legacy fallback, blocked direct review/job/offer-accept writes, notification fabrication blocked; emulator rules tests pass | Broad task read/owner update surface; migration-dependent chat access for legacy records |
| Storage rules | Improved | Owner/admin/private-doc controls and size/MIME checks in rules; storage emulator tests pass including negative cases | No live Storage integration; rules not deployed |
| Automated tests | Improved | Permanent `rules_tests/functions.integration.test.mjs`, updated rules/storage tests, Flutter unit+widget tests; emulator + Flutter commands pass | No device/emulator E2E chat UI test; no CI wiring documented/executed |
| App Check | Not implemented/enforced | Code/config inspection; no enforcement added | Abuse protection gap until monitor->enforce rollout completed |