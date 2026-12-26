# KAAM Phase 2.6 — Independent Security Audit (AUDIT ONLY)

**Date:** 2026-12-26  
**Project:** `C:\flutter dev\Projects\kaam`  
**Firebase project:** `kaam-efa04`  
**Branch:** `saif-ui`  
**Audit mode:** Read-only inspection + existing test execution. No source/rules/functions/tests/deps/config modified. No deploy. No production data changes.

## 1. Executive summary

Phase 2.4/2.5 materially improved the highest-risk areas: `acceptOffer` no longer has the transaction read-after-write bug (verified by code inspection and passing emulator integration tests), `submitReview` is server-authoritative with deterministic IDs and duplicate/self-review guards, chat writes are fail-closed without participant UIDs and use deterministic UID-pair IDs, and cross-user client notification fabrication is blocked by Firestore rules.

**However, NO-GO for production remains.** Remaining high/medium risks are still present: legacy chats are inaccessible/unmigrated, chat availability depends on caller-provided UIDs (some paths may fail closed), task workflow state can still be mutated directly by task owners via broad rules, App Check is not initialized/enforced, and several business-event notifications/workflows are not server-authoritative.

## 2. Audit scope and limitations

**Inspected (read-only):**
- Docs: `docs/PRODUCTION_BACKEND_AUDIT.md`, `docs/PHASE_2_SECURITY_IMPLEMENTATION.md`, `docs/PHASE_2_1_SECURITY_REVIEW.md`, `docs/PHASE_2_2_SECURITY_REMEDIATION.md`, `docs/PHASE_2_3_FUNCTIONS_VERIFICATION.md`, `docs/PHASE_2_4_REMEDIATION.md`, `docs/PHASE_2_5_SECURITY_CLOSURE.md`
- Code/rules: `firestore.rules`, `storage.rules`, `functions/index.js`, `lib/database/firestore_database_service.dart`, `lib/client_screens/chat_screen.dart`, chat call sites (`task_card.dart`, `worker_profile_screen.dart`, `notification_screen.dart`, `worker_screens/task_detail_screen.dart`, `worker_screens/my_job_screen.dart`, `worker_screens/worker_notification_screen.dart`), notification call sites, `lib/auth/auth_service.dart` (App Check absence), `firebase.json`
- Tests: `rules_tests/firestore.rules.test.mjs`, `rules_tests/storage.rules.test.mjs`, `rules_tests/functions.integration.test.mjs`, `rules_tests/package.json`, `test/chat_identity_test.dart`, `functions/package.json`

**Executed (existing tests):** Flutter analyze/test, node syntax check, Firestore rules emulator tests, Storage rules emulator tests, Functions emulator integration tests.

**Limitations:** No live Firebase inspection/deploy. No real device/E2E chat flow. No migration execution. No load/fuzz testing. Emulator tests prove covered scenarios only.

## 3. Initial Git status

Command: `git status --short`

```
 M firestore.rules
 M lib/database/firestore_database_service.dart
 M rules_tests/firestore.rules.test.mjs
 M rules_tests/package.json
?? docs/PHASE_2_5_SECURITY_CLOSURE.md
?? rules_tests/functions.integration.test.mjs
?? test/chat_identity_test.dart
```

No audit-time source modifications were made.

## 4. Chat security findings

### Evidence
- `FirestoreDatabaseService.deterministicChatIdForParticipants` sorts/dedupes trimmed UIDs and returns `chat_<uidA>_<uidB>` (`lib/database/firestore_database_service.dart`).
- `addChatMessage` rejects when not authenticated, rejects unless exactly 2 unique participants including current UID, and writes deterministic chat doc + message with `senderId=uid` (`firestore_database_service.dart`).
- `ChatScreen.send()` blocks when `otherUserId` is empty (`lib/client_screens/chat_screen.dart`).
- Rules: `validParticipants` requires list size == 2, includes auth UID, both strings, distinct. Read/create/update/message-create require membership; update requires `participantsUnchanged`; message create requires `senderId == request.auth.uid` (`firestore.rules`).
- Tests: Flutter `test/chat_identity_test.dart` passes (order-independent deterministic ID). Firestore rules tests pass including participant-only access, invalid participants, no legacy fallback, nonparticipant denial, sender spoof denial.

### Entry-point table

| Entry point | UID source | Validated | Can initiate chat | Risk |
|---|---|---|---|---|
| `lib/client_screens/task_card.dart` (client opens chat with hired worker) | `task['workerId'] ?? task['acceptedWorkerId'] ?? ''` | Fail-closed in UI/service if empty; not verified as always present in real data | Only when ID present | Medium: legacy/incomplete task docs may block legitimate chat |
| `lib/client_screens/worker_profile_screen.dart` | `worker['id'] ?? worker['workerId'] ?? worker['uid'] ?? ''` | Fail-closed if empty | Only when ID present | Medium: depends on worker doc shape containing one of these IDs |
| `lib/client_screens/notification_screen.dart` message tap | `item['senderId'] ?? item['otherUserId'] ?? item['userId'] ?? ''` | Fail-closed if empty | Only when ID present | High: current notification payloads sampled in code do not show senderId/otherUserId; legacy notifications likely blocked |
| `lib/worker_screens/task_detail_screen.dart` | `task['ownerId'] ?? task['clientId'] ?? ''` | Fail-closed if empty | Usually yes for Firestore tasks | Low/Medium: depends on task having ownerId |
| `lib/worker_screens/my_job_screen.dart` | `job['clientId'] ?? job['ownerId'] ?? ''` | Fail-closed if empty | Only when ID present | Medium: sample/local jobs may lack IDs |
| `lib/worker_screens/worker_notification_screen.dart` message tap | `item['senderId'] ?? item['otherUserId'] ?? item['userId'] ?? ''` | Fail-closed if empty | Only when ID present | High: same as client notifications; IDs likely absent |

### Findings
- **P2.6-CHAT-1 (High, unresolved):** Legitimate chat entry points can be blocked because participant UIDs are not guaranteed in notification/local data models. Evidence: notification screens pass senderId/otherUserId/userId but sample payloads and current self-notification creation do not include these fields. Impact: secure fail-closed UX break.
- **P2.6-CHAT-2 (High, unresolved):** Legacy chats (name/subtitle IDs, no participants) remain inaccessible and unmigrated. Rules intentionally deny them. No migration executed. Impact: historical conversation loss of access until safe admin-reviewed migration.
- **P2.6-CHAT-3 (Low, partially fixed):** Local in-memory chat key remains `name|subtitle` (`ChatScreen.chatKey`), while Firestore doc ID is deterministic UID pair. Firestore identity is secure; local cache can still conflate display-name-based conversations.
- **P2.6-CHAT-4 (Info):** No alternate direct Firestore chat-create path found in app code except `addChatMessage`; rules also block invalid creates.

## 5. Notification security findings

### Evidence
- Rules: notification item create allowed only for owner, and sender/recipient (if present) must equal owner. Cross-user create denied. Owner update only `read/readAt/updatedAt`; sender/recipient/eventType/eventKey immutable. Delete owner/admin. (`firestore.rules`)
- `addNotificationForUser` exists in service but no call sites found in `lib/`; self `addNotification` used by local UX.
- `acceptOffer` function writes deterministic notification to worker via Admin SDK with `eventType='offer.accepted'`, `eventKey`, `recipientId`, `senderId`.
- Rules tests pass for cross-user fabrication denial and owner self-notification.

### Findings
- **P2.6-NOTIF-1 (High, partially fixed):** Only offer-acceptance business notification is server-authoritative. Job completion/review/payment/verification/payout events have no trusted backend implementation; current code uses local/self notifications for some events (e.g., worker marks done -> client local notification). Cannot claim trusted delivery for unimplemented business events.
- **P2.6-NOTIF-2 (Medium, unresolved):** `FirestoreDatabaseService.addNotification()` / client self-notification writes are schema-loose (no strict type/event allowlist). They are self-addressed, limiting cross-user impact, but can create inconsistent/noisy records.
- **P2.6-NOTIF-3 (Low, fixed):** Cross-user fabrication and sender/recipient spoofing via client Firestore writes are blocked by rules (emulator-tested).

## 6. Cloud Functions findings

### `acceptOffer` (`functions/index.js`)
- **Verified good:** auth required; offerId required; ownership/status/pending checks; tx reads all critical docs before writes; deterministic job/notification IDs; existing job check; competing offer recheck in tx; idempotent repeat rejected; concurrent test shows 1 success/1 job/1 accepted+1 rejected.
- **P2.6-FN-1 (Medium, unresolved):** Candidate task/offer discovery uses non-transactional queries before transaction. Authoritative selected offer/task/job existence are revalidated in tx, but competing offers created after pre-query may be missed from rejection loop (TOCTOU discovery gap). Impact: possible pending competing offers left pending after acceptance in race windows; not same as double-accept/job duplication.
- **P2.6-FN-2 (Medium, unresolved):** No App Check enforcement (`request.app` not checked). Authenticated abuse possible.
- **P2.6-FN-3 (Low, unresolved):** Function assumes taskId/title relationships; legacy title fallback remains for compatibility. Safe-guarded by owner checks but ambiguous legacy data can still produce operational edge cases.

### `submitReview` (`functions/index.js`)
- **Verified good:** auth required; jobId/rating/text validation; self-review rejected; job exists/completed; reviewer must be client/owner; worker required; deterministic review ID `review_{jobId}_{uid}`; tx duplicate check; concurrent duplicate test passes.
- **P2.6-FN-4 (Low, unresolved):** No App Check enforcement. No rate limiting. Review text length bounded (1000) but no content moderation.

## 7. Firestore rules findings

### Verified strengths
- Default deny (no open wildcard allow). 
- Users: owner read/create/update constrained; protected fields blocked from self-update; admin claim required for moderation.
- Chats/messages: participant-only; no legacy fallback; senderId binding on message create; participants immutable.
- Notifications: cross-user create blocked; owner read-state-only update.
- Offers: direct accept/reject status by client blocked.
- Jobs: admin-only create/update/delete.
- Reviews: direct client create blocked.

### Findings
- **P2.6-RULE-1 (High, unresolved):** Task updates remain broad for owner (`resource.data.ownerId == request.auth.uid && request.resource.data.ownerId == resource.data.ownerId`) with no field-level state machine. Owner can directly mutate task status/worker linkage/data fields outside trusted workflow. Impact: workflow/data integrity bypass (not auth bypass).
- **P2.6-RULE-2 (Medium, unresolved):** Tasks/jobs are readable by any signed-in user (`allow read: if isSignedIn()`), broader than necessary.
- **P2.6-RULE-3 (Medium, unresolved):** Offer create requires workerId==auth.uid and taskOwnerId!=auth.uid but does not verify task exists, owner matches task, or task is open. Impact: fake/spam offers for arbitrary task titles/owners.
- **P2.6-RULE-4 (Medium, unresolved):** `addNotification`/self-notification schema not constrained by rules (type/event fields free-form). Low confidentiality impact (self-only) but integrity/noise risk.
- **P2.6-RULE-5 (Low, unresolved):** `platform_config` admin-only, `admin_logs` create admin-only immutable — acceptable. `savedJobs` owner-scoped.

## 8. Storage findings

- Rules enforce signed-in profile image reads, owner-only image writes, size <10MB, image MIME for profile images; verification docs owner/admin read, owner write (image/pdf + size), owner/admin delete.
- Storage emulator tests pass (5 tests): owner/other profile upload, private verification read, unauth denied, invalid MIME/oversize denied, unauthorized overwrite/delete denied, admin access allowed.
- **P2.6-STOR-1 (Low, unresolved):** No explicit unauthenticated read test for profile images (rule implies signed-in read) and no test for invalid verification-doc MIME type (rule checks image/pdf). Coverage gap, not confirmed vulnerability.
- **P2.6-STOR-2 (Low, unresolved):** App Check not enforced for Storage.

## 9. App Check assessment

- **Status:** Not implemented/enforced. No `firebase_app_check` dependency/init in inspected Flutter code; no App Check enforcement in Functions; no App Check config evidence.
- **Risk:** API abuse/bot traffic not gated by App Check (auth/rules still apply).
- **Staged plan (do not execute now):** Console monitor mode -> add debug providers for dev/CI -> instrument Flutter (`activate` per platform) -> verify metrics -> enforce Functions first, then Firestore/Storage after client rollout.

## 10. Automated test quality assessment

### What exists
- `rules_tests/firestore.rules.test.mjs` (12 tests pass) — covers key rule denials/allows.
- `rules_tests/storage.rules.test.mjs` (5 tests pass) — covers main positive/negative cases.
- `rules_tests/functions.integration.test.mjs` (8 tests pass) — covers acceptOffer auth/wrong owner/success/repeat/concurrency and submitReview success/invalid/self/duplicate/concurrent duplicate.
- `test/chat_identity_test.dart` (1 test pass) — deterministic UID-pair ID.

### Gaps / weaknesses
- **P2.6-TEST-1 (High):** No end-to-end emulator test for actual Flutter chat send path / service integration; only rules + ID unit test.
- **P2.6-TEST-2 (Medium):** No tests for offer creation validation gaps (nonexistent task/open-state mismatch).
- **P2.6-TEST-3 (Medium):** No test proving notification update cannot change protected fields (new rule) except by absence; add explicit negative test later.
- **P2.6-TEST-4 (Medium):** No test for competing-offer TOCTOU/discovery-gap scenario.
- **P2.6-TEST-5 (Low):** Storage missing unauth profile-read and bad verification MIME tests.
- **P2.6-TEST-6 (Low):** Functions tests do not assert absence of unexpected side effects on failed calls (partial-state checks) beyond targeted cases.

## 11. Production-readiness gaps

- Firebase App Check: missing/not enforced.
- FCM server-side delivery: missing (client token capture only).
- Crashlytics/Analytics: not evidenced as integrated.
- Storage integration: rules exist, client upload flow not audited as complete.
- Indexes: `firestore.indexes.json` empty.
- Monitoring/alerting/audit trails: minimal (admin_logs only for some actions).
- Backup/recovery: not evidenced.
- Rate limiting/abuse prevention: absent.
- Admin account protection: custom-claim admin exists; operational controls not fully evidenced.
- Legacy chat migration: required, not executed.
- Live integration verification: not performed.

## 12. Prioritized remediation roadmap

1. **P0 (before prod):** Migrate legacy chats with admin-reviewed deterministic UID mapping; do not guess.
2. **P0:** Add field-level task state machine / restrict owner direct status/assignment mutations to trusted workflows.
3. **P0:** Enforce App Check (monitor then enforce) for Functions/Firestore/Storage; add debug tokens for dev.
4. **P1:** Add trusted backend functions for remaining business notifications/lifecycle events (job completion/review/moderation) with deterministic IDs.
5. **P1:** Tighten offer creation rules (task exists, owner matches task, task open) and add tests.
6. **P1:** Add notification protected-field update negative tests and chat service emulator integration tests.
7. **P2:** Add indexes, monitoring/alerting, Crashlytics, Analytics, rate limiting, backup/runbook.

## 13. Exact test commands and results

| Command | Result |
|---|---|
| `git status --short` | ` M firestore.rules`, ` M lib/database/firestore_database_service.dart`, ` M rules_tests/firestore.rules.test.mjs`, ` M rules_tests/package.json`, `?? docs/PHASE_2_5_SECURITY_CLOSURE.md`, `?? rules_tests/functions.integration.test.mjs`, `?? test/chat_identity_test.dart` |
| `node --check functions/index.js` | PASS (`NODECHECK_OK`) |
| `flutter analyze` | PASS ("No issues found") |
| `flutter test` | PASS (15/15) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only firestore "node --test rules_tests/firestore.rules.test.mjs"` | PASS (12 passed, 0 failed) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only storage "node --test rules_tests/storage.rules.test.mjs"` | PASS (exit code 0) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only auth,functions,firestore,storage "node --test rules_tests/functions.integration.test.mjs"` | PASS (8 passed, 0 failed) |

## 14. Explicit GO / NO-GO decision

**NO-GO.**

Reason: critical/high unresolved issues remain (legacy chat migration/blocked legitimate chat paths, broad owner task-state mutation bypass, missing App Check enforcement, incomplete trusted backend coverage for business notifications). Existing emulator tests pass for covered scenarios, but they do not establish production readiness.

## Required table

| Area | Independent result | Evidence | Severity | Required action |
|---|---|---|---|---|
| Chat | Partially secure; fail-closed | Deterministic UID-pair ID + rules/tests pass; call sites pass IDs but may be missing in runtime payloads; legacy chats denied | High | Migrate legacy chats safely; ensure all chat entry points carry trusted UIDs; add service/E2E emulator test |
| Notifications | Improved; incomplete | Rules block cross-user create and protected-field updates; acceptOffer server notification verified | High | Move remaining business notifications to trusted Functions; add update-field negative tests |
| Cloud Functions | Improved; limited scope | `acceptOffer`/`submitReview` pass emulator integration incl. concurrency/duplicate cases | Medium | Add App Check, rate limits, tighten competing-offer discovery/rules, expand workflows |
| Firestore rules | Improved but broad | Rules tests pass; direct job/review/offer-accept blocked | High | Restrict task owner field/state mutations; tighten offer create validation; reduce broad reads where feasible |
| Storage rules | Acceptable for tested scope | Storage emulator tests pass (5/5) | Low | Add unauth profile-read and bad verification-MIME tests; deploy only after review |
| App Check | Not implemented | No app/function enforcement/config evidence | High | Staged monitor->enforce rollout for Auth/Functions/Firestore/Storage |
| Automated tests | Good baseline, gaps remain | Firestore 12 pass, Storage 5 pass, Functions 8 pass, Flutter 15 pass | Medium | Add chat E2E/service, notification field-update denial, offer validation, TOCTOU/abuse cases |
| Production readiness | Not ready | No deploy/live verification, no App Check/monitoring/index strategy/migration execution | High | Complete P0/P1 remediation, staged deploy, monitoring, backup, live smoke tests |
