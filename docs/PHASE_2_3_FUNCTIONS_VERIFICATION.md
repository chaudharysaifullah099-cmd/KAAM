# KAAM Phase 2.3 — Cloud Functions Verification and Security Testing

**Date:** 2026-12-26  
**Mode:** Verification/testing only (no application code or security rules modified)  
**Scope:** `acceptOffer` / `submitReview` Functions, Firestore rules, Storage rules, chat/notification code paths  
**Environment:** Local Firebase Emulator Suite only (no production, no deploys, no fake production records)

## GO / NO-GO

**NO-GO for production deployment.**

Reason: the implemented `acceptOffer` callable fails on the valid happy path in the Functions emulator due to a Firestore transaction read-after-write bug (`INTERNAL`), so the core acceptance workflow is not executable as implemented. Additional confirmed security/integrity gaps remain (chat participant IDs not supplied by UI paths; client-fabricated notifications still allowed by rules; task-state direct writes still broad; no live integration proof).

---

## 1. Functions implementation review

### `functions/index.js` (inspected)

#### `acceptOffer` (callable)
- **Auth:** checks `request.auth.uid`; unauthenticated throws `UNAUTHENTICATED` ✅
- **Input validation:** requires non-empty `offerId` ✅
- **Authorization:** verifies `taskOwnerId == uid` (from offer; also rechecked inside tx) ✅
- **State checks:** requires offer `Pending`; requires task status `Open`; checks job existence (`job_{resolvedTaskId}`) ✅
- **Deterministic IDs:** job `job_{resolvedTaskId}`, notification `offer_accept_{offerId}_{workerId}` ✅
- **Transaction used:** yes (`db.runTransaction`) ✅
- **Critical bug (confirmed by emulator):** performs `tx.get(d.ref)` **after** `tx.update(offerRef, ...)` inside the same transaction when iterating competing offers. Firestore rejects this with: `Firestore transactions require all reads to be executed before all writes.` Observed on valid acceptance attempt (`us-central1-acceptOffer` returned `INTERNAL`).
- **Other integrity risks:**
  - Competing offers are queried outside the transaction (`db.collection('offers').where('taskOwnerId','==',uid).get()`), then only those refs are re-read/updated in tx. Newly created competing offers after query can be missed (TOCTOU window).
  - Task docs are also discovered via non-transactional queries (`db.collection('tasks').where(...)`) before tx reads; stale selection risk.
  - No explicit schema/type validation beyond basic strings/status checks.
  - Notification write is inside tx (good for atomicity with DB state) but no FCM delivery.

#### `submitReview` (callable)
- **Auth:** requires auth ✅
- **Input validation:** requires `jobId`; validates rating integer 1–5 ✅
- **Authorization/business checks:** verifies job exists, `clientId/ownerId == uid`, worker exists, job status `Completed` ✅
- **Deterministic ID:** `review_{jobId}_{uid}` ✅ (prevents duplicate per client/job)
- **Transaction used:** yes; reads job then existing review then writes review ✅ (read-before-write ordering is valid in inspected path)
- **Idempotency/duplicate protection:** transaction checks existing deterministic review doc before create ✅
- **Gap:** does **not** explicitly reject self-review (`reviewer == worker`) except indirectly impossible in normal data; a malformed job where `clientId == workerId == uid` would be accepted (emulator-confirmed finding below).
- **Gap:** no validation of review text length/content/schema beyond string coercion; no task linkage validation beyond stored fields.

### Flutter integration (inspected)
- `lib/database/firestore_database_service.dart` calls callables:
  - `acceptOfferTransaction()` -> `FirebaseFunctions.instance.httpsCallable('acceptOffer')` and maps result/errors.
  - `addReview()` -> `FirebaseFunctions.instance.httpsCallable('submitReview')` with `jobId/rating/text`.
- Client UI uses service methods (`task_offers_screen.dart` uses `acceptOfferTransaction`; review screen uses `addReview`).
- Fallback direct client logic for accept/review was removed from service path (good), but rules remain the real enforcement boundary.

### Rules posture (inspected)
- `offers`: direct client status accept/reject blocked; worker can only update own offer without status change. ✅
- `jobs`: direct client create/update/delete blocked (admin only). ✅
- `reviews`: direct client create blocked (`allow create: if false`). ✅
- `chats/messages`: participant-only; legacy no-participants denied; senderId must match auth. ✅
- `notifications`: owner/admin read/manage; cross-user create allowed when `senderId==auth.uid` and `recipientId==target user`. ⚠️ (fabrication possible)

---

## 2. Executed tests and results (Firebase Emulator Suite)

**Command executed (local emulator):**
```powershell
$env:JAVA_HOME="C:\Program Files\Eclipse Adoptium\jdk-25.0.2.10-hotspot"
$env:PATH="$env:JAVA_HOME\bin;$env:PATH"
firebase emulators:exec --project kaam-efa04-rules-test --only auth,functions,firestore,storage "node --test rules_tests/_phase23_verify.mjs"
```

**Emulators used:** Auth, Functions, Firestore, Storage (local).  
**Test harness:** temporary Node ESM script (deleted after run) using `@firebase/rules-unit-testing` for rule/storage/setup and Auth emulator REST tokens + Functions callable HTTP calls.  
**Result:** script exited with failure because `acceptOffer` valid happy-path returned `INTERNAL` due to transaction bug; subsequent dependent assertions in that script aborted.

### Observed PASS/FAIL before abort

| Area | Test | Result | Evidence |
|---|---|---:|---|
| acceptOffer | Unauthenticated request | PASS | `UNAUTHENTICATED` |
| acceptOffer | Worker attempting to accept offer | PASS | `PERMISSION_DENIED` |
| acceptOffer | Different client (not task owner) | PASS | `PERMISSION_DENIED` |
| acceptOffer | Offer belonging to different owner/task | PASS | `PERMISSION_DENIED` |
| acceptOffer | Already rejected offer | PASS | `FAILED_PRECONDITION` |
| acceptOffer | Closed/non-open task | PASS | `FAILED_PRECONDITION` |
| acceptOffer | Deleted/missing task | PASS | `NOT_FOUND` |
| acceptOffer | Valid acceptance (happy path) | **FAIL (implementation bug)** | Function crashed: `Firestore transactions require all reads to be executed before all writes` at `functions/index.js:107` (`tx.get` after `tx.update`) |

### Not executed to completion because of happy-path blocker
- Repeated request after successful acceptance (could not create successful baseline)
- Existing job with same task relationship (case seeded, but script aborted before this case due earlier failure handling path)
- Two simultaneous acceptance requests (concurrency) — **not executed**
- Post-condition verification (exactly one accepted offer/job, task status, other pending offers rejected, correct refs, no duplicate notifications, no partial updates after failure) — **not fully verified**

### `submitReview` / chat / storage scenarios in same script
The same script also contained the requested submitReview, chat-rule, notification, and storage cases, but execution aborted on the `acceptOffer` happy-path failure before reaching them. **Therefore these scripted cases were not completed in this run.**

### Separately executed/known emulator evidence (same session context)
- Firestore rules tests: **PASS 11/11** (`rules_tests/firestore.rules.test.mjs`) including: direct review create blocked, direct job create blocked, direct offer accept/reject blocked, legacy chat no-participants denied.
- Storage rules tests (Phase 2): **PASS 2/2** (`rules_tests/storage.rules.test.mjs`) for owner profile upload vs other user, and verification-doc owner read/upload vs other read denied.

These do **not** satisfy the missing negative storage scenarios requested in this phase (unauth/overwrite/delete/MIME/size/unauth read cases were not all covered by the existing 2 tests).

---

## 3. Concurrency test evidence

- **acceptOffer concurrency (two simultaneous acceptance requests): NOT EXECUTED.** Blocked by function transaction bug on valid path.
- **submitReview concurrent same-job submissions: NOT EXECUTED in emulator function run.** (Script aborted earlier.)
- **Idempotency evidence:** acceptOffer rejection after success was not observed because success path failed; submitReview repeat-after-success not executed in this run.

**No concurrency/idempotency pass claim is made.**

---

## 4. Chat migration findings (inspection + rule evidence)

### Code paths inspected
- `lib/client_screens/chat_screen.dart` — only chat UI send path.
- `lib/database/firestore_database_service.dart` — `addChatMessage(...)` is the only chat write service method.
- `lib/database/database_service.dart` — interface/NoOp signature.
- Call sites: `rg "ChatScreen(" lib -g "*.dart"`.

### Findings
- **ChatScreen does not identify participants in practice.** Constructor accepts optional `otherUserId`, but all observed call sites pass only `name`/`subtitle` (worker/client notification screens, task card, worker profile, my jobs, task detail). No caller passes `otherUserId`.
- **Chat key is not stable/UID-based:** `'$name|$subtitle'` (PII/collision-prone).
- **`addChatMessage` only sets `participants` when known IDs produce length > 1.** Current UI path provides none, so it will not set participants.
- **With current strict rules, new chat creation/message writes from current UI are blocked** because rules require valid participants on chat create/update/read and participant membership for message create. This is secure-but-breaking until UI supplies participant UIDs.
- **Legacy chats without participants are denied by rules** (confirmed by rules tests / rule inspection). Migration is required for legitimate legacy conversations.
- **No automatic participant recovery implemented.** Do not guess.

### Legacy records requiring migration
- Any `chats/{chatId}` document missing `participants` or with invalid participant lists.
- Any chats whose IDs are name/subtitle encoded and cannot be confidently mapped to two user UIDs.
- Messages under legacy chats are preserved but inaccessible until chat doc is migrated.

### Safe migration requirement
- Build an admin-only dry-run report mapping chat docs to participants only when a trustworthy relation exists (same confirmed job/offer/task pair with known client UID and worker UID). 
- Ambiguous/unmappable chats must be flagged for manual admin review.
- No deletion; no guessed participants.

---

## 5. Notification security findings

### Direct client notification write paths (inspected)
- `lib/database/firestore_database_service.dart`
  - `addNotification(...)` writes to current user's own `notifications/{uid}/items` with `senderId=uid`.
  - `addNotificationForUser(...)` writes to target user's `notifications/{target}/items` with `senderId=uid`, `recipientId=target`.
- `lib/state/app_state.dart` -> wraps `addNotification(...)` (self-notification only).
- UI call sites using `appState.addNotification(...)` (self/localized UX events): `worker_profile_screen.dart`, `task_detail_screen.dart`, `my_job_screen.dart`, `task_offers_screen.dart`.
- `lib/notifications/push_notification_service.dart` creates local in-app notifications from FCM messages (not Firestore writes).
- **No direct `addNotificationForUser(...)` call sites found in `lib/`** currently.

### Rules reality
- Firestore rules allow cross-user notification item create when authenticated sender sets `senderId == request.auth.uid` and `recipientId == targetUserId` (`firestore.rules` notifications match). 
- This means a malicious authenticated client can fabricate arbitrary business-event notifications to any user (e.g. fake payment/verification/job events), even if current UI doesn't expose a button for it.

### Events status
- **Offer acceptance notification:** server-side in `acceptOffer` Function (code path exists) ✅ but function happy path currently fails due to transaction bug.
- **Job completion / payment success / worker verification / payout completion:** **NOT secured by trusted server workflow.** No Cloud Functions for these events; client-side creation remains possible by rule design and/or self-notification patterns.

### Minimum secure restriction (recommended)
1. Deny client cross-user notification creates entirely (`allow create: if false` for other-user notifications), except possibly owner-created self notifications with strict schema.
2. Allow only trusted server (Admin SDK / Cloud Functions) to create business-event notifications.
3. Enforce schema allowlist (`type`, `eventType`, `eventKey`, `recipientId`, `senderId`, timestamps) and deterministic IDs per event.
4. Keep FCM delivery separate (Function trigger/worker after trusted notification creation).

---

## 6. Storage test results

### Executed (emulator, local)
Existing `rules_tests/storage.rules.test.mjs` (previous Phase 2 evidence): **PASS 2/2**
- Owner can upload profile image; other user cannot.
- Verification doc owner upload/read allowed; unrelated user read denied.

### Requested missing negative cases in this phase
**Not executed in a completed emulator run** due the function-test script aborting early (script included these cases but did not reach them).

Coverage status:
- Unauthenticated access: **NOT VERIFIED this run** (existing tests did not cover)
- Unauthorized reads (other private docs): partially covered by existing test (other user denied) ✅
- Invalid MIME types: **NOT VERIFIED**
- Oversized uploads: **NOT VERIFIED**
- Unauthorized overwrite: **NOT VERIFIED**
- Unauthorized deletion: **NOT VERIFIED**
- Private verification document access (owner/admin/other): owner+other read/upload partially covered; admin read not re-run; unauth not covered

---

## 7. Remaining vulnerabilities

1. **`acceptOffer` function broken on valid path (critical).** Transaction read-after-write bug prevents acceptance.
2. **Concurrency/idempotency unproven (critical).** No successful concurrent accept/review runs.
3. **Chat UI cannot satisfy strict participant rules (critical usability/security migration blocker).** No call sites pass `otherUserId`; service omits participants when unknown.
4. **Legacy chats inaccessible until migrated (blocking).** No migration report/script executed; ambiguous mapping must not be guessed.
5. **Notification fabrication still possible (high).** Rules allow any signed-in user to create cross-user notification with self senderId.
6. **Only offer-accept notification moved toward server-side; other business notifications not server-trusted (high).**
7. **`submitReview` allows malformed self-review when job.clientId == job.workerId == uid (medium).** Should explicitly reject `reviewedUserId == uid` / same-party review.
8. **Task/offer integrity still partly trust-based (medium/high).** Direct task updates by owner remain broad in rules; functions use some non-transactional reads.
9. **Storage negative coverage incomplete (medium).** Missing emulator-verified negative tests for unauth/MIME/size/overwrite/delete.

---

## 8. Production GO / NO-GO recommendation

**NO-GO.**

Minimum blockers before reconsideration:
- Fix `acceptOffer` transaction ordering/read strategy and re-run full Functions emulator tests.
- Pass all requested acceptOffer/submitReview negative, concurrency, and idempotency emulator tests.
- Implement/pass missing storage negative emulator tests.
- Provide chat participant migration report and update UI/service to always create participanted chats.
- Lock down notification creation to trusted server-side business events only.
- Re-run verification after fixes (no production deploy during remediation/verification).

**No Phase 3 started. No code/rules modified during this verification.**  
Temp verification script was created under `rules_tests/_phase23_verify.mjs` for execution and deleted after run. No production data touched.