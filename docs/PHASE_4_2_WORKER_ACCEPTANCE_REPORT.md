# Phase 4.2 Worker Task Discovery, Secure Offer Acceptance, Atomic Assignment, and Concurrency Protection

**Date:** 2026-12-27  
**Branch:** `saif-ui`  
**Production Firebase:** `kaam-efa04` (NO deploy, NO prod/staging data changes)  
**Automated test Firebase:** `kaam-efa04-rules-test` only

## Status
- **Phase 4.2:** PASS (code + emulator evidence; no device/manual UI verification)

## Scope completed
- Inspected existing Phase 4.1 implementation and preserved it (no rewrite of accepted 4.1 work).
- Hardened `acceptOffer` (trusted callable, server-authoritative, transactional).
- Added/confirmed worker discovery constraints (Open public mirror only).
- Added Phase 4.2 concurrency/eligibility/failure-state integration tests.
- Added acceptOffer transaction fail-point test for no-partial-state evidence.
- Applied minimal Flutter integration hardening (double-submit guard on worker offer send; offers screen load error/retry/refresh).

## Files inspected (key)
- `functions/index.js` (`acceptOffer`, `submitOffer`, approval/eligibility helpers, rate limits, fail-point seam)
- `firestore.rules` (task read/create/update/delete, offers/jobs rules)
- `rules_tests/functions.integration.test.mjs`
- `rules_tests/firestore.rules.test.mjs`
- `rules_tests/storage.rules.test.mjs`
- `rules_tests/functions.accept_offer_fault_injection.test.mjs` (new)
- `lib/database/firestore_database_service.dart` (`getOpenTasksForWorker`, `acceptOfferTransaction`, `submitOffer`, `getMyJobs`)
- `lib/database/database_service.dart`
- `lib/worker_screens/browse_task_screen.dart`
- `lib/worker_screens/task_detail_screen.dart`
- `lib/worker_screens/my_job_screen.dart`
- `lib/client_screens/task_offers_screen.dart`
- `lib/client_screens/task_card.dart`
- `docs/PHASE_4_COMPLETION_REPORT.md`
- `docs/PHASE_3_EXECUTION_STATE.md`

## Files changed (Phase 4.2)
- `functions/index.js`
- `rules_tests/functions.integration.test.mjs`
- `rules_tests/functions.accept_offer_fault_injection.test.mjs` (new)
- `lib/worker_screens/task_detail_screen.dart`
- `lib/client_screens/task_offers_screen.dart`
- `docs/PHASE_4_2_WORKER_ACCEPTANCE_REPORT.md` (new)
- `docs/PHASE_4_COMPLETION_REPORT.md` (updated)
- `docs/PHASE_3_EXECUTION_STATE.md` (updated)

## Exact implementation

### A. Secure worker task discovery
- Preserved `getOpenTasksForWorker()` to query only public Open mirrors: `where('status','==','Open').where('kind','==','open')`.
- This prevents private/pending/rejected/cancelled/assigned/in-progress/completed client tasks from appearing in worker browse.
- Prevents duplicate entries from original client task docs because only `kind==open` mirror docs are queried.
- Stale mirrors with non-Open status cannot appear because query requires `status==Open`; Firestore rules also allow public read only for `kind=='open' && status=='Open'`.
- Firestore rules remain authoritative for preventing unauthorized reads and client-side status/assignment tampering.

### B. Atomic task acceptance (`acceptOffer`)
Hardened `acceptOffer` in `functions/index.js` (transactional, server-authoritative):
- Auth required (`requireAuth`) + rate limit (`acceptOffer`).
- Uses caller as task owner only; never accepts worker UID from client payload.
- Pre-reads offer/task refs for discovery only; all authoritative checks re-read inside transaction.
- Transaction reads: fresh offer, all related task docs, worker user profile, existing job, competing offers query.
- Requires canonical client task doc (`kind=='client'`) to exist; rejects mirror-only/stale state.
- Validates owner match, offer pending, task Open, task not already assigned (`acceptedOfferId/acceptedWorkerId/assignedWorkerId` absent).
- Revalidates worker eligibility inside transaction (fail-closed): profile exists, role `worker`, account status not suspended/blocked/deleted/inactive/disabled, not reconcile-required, approval status approved/verified, `canAcceptTasks` not false, `workerApproved` not explicitly false.
- Enforces deterministic job ID `job_{taskId}` and pre-checks existing job to prevent duplicate assignment/job.
- Writes atomically: accept selected offer, reject competing pending offers for same task, update canonical task + open mirror to `In Progress` with assignment fields, create job once, create deterministic worker notification (`offer_accept_{offerId}_{workerId}`) with merge-safe deterministic ID.
- Added deterministic audit record `admin_logs/accept_offer_{offerId}` (transactional) for acceptance auditability and no-duplicate retries.
- Added emulator-only fail point `after_accept_offer_reads_before_writes` for transaction-failure/no-partial-state test.

### C. Concurrency / idempotency protections
- Genuine concurrent integration test (`Promise.all`) runs two eligible workers accepting same task simultaneously.
- Exactly one callable succeeds; one fails.
- Exactly one job exists for task.
- Exactly one offer Accepted and one Rejected.
- Canonical task and mirror end in `In Progress` with accepted offer/worker consistent with winning job.
- Loser retry cannot create another assignment.
- Repeated same-worker acceptance/retry rejected safely; no duplicate jobs/notifications/audit records.
- Two different tasks accepted independently (parallel) succeed with two jobs.
- Stale mirror (canonical cancelled, mirror Open) cannot be accepted.
- Already assigned/in-progress task cannot be accepted.
- Fail-point test proves transaction failure leaves no partial state (offer remains Pending, task/mirror remain Open, no job, no notification).

### D. Worker eligibility / security checks
Server-side rejection verified for:
- missing worker profile
- incorrect account role (client)
- pending/unverified worker
- `canAcceptTasks` disabled (`false`)
- reconcile-required worker
- deleted worker
- inactive worker
- suspended worker (existing + retained test)
- unauthenticated request (existing test)
- spoofed workerId in client payload ignored (server uses offer.workerId; missing-profile offer still rejected)

Direct Firestore rules tests (existing) confirm blocked:
- direct offer status forge (`Accepted`/rejection by client path)
- direct task assignment field tampering (`acceptedWorkerId`/`acceptedOfferId` etc.)
- owner direct update of protected workflow fields
- direct job creation by client (jobs create/update/delete admin-only by rules)

### E. Flutter integration (minimal, no redesign)
- `BrowseTasksScreen` already uses `getOpenTasksForWorker()` (Open mirror query), has refresh/loading/error states.
- `TaskDetailsScreen` (worker send-offer flow): added in-flight submit guard (`_submittingOffer`), button disabled/loading text during submit; prevents double taps; shows server error; no fake success before server ok.
- `TaskOffersScreen` (client accept-offer flow): existing in-flight accept guard preserved; added load error state + retry and pull-to-refresh; keeps clear success/failure snackbars; reloads after accept/failure.
- `MyJobsScreen` already loads real jobs from `getMyJobs()` and has refresh/loading/error states.
- No client-side Firestore writes added for acceptance/assignment.

## Test evidence

### Commands run (actual)
1. `node --check functions/index.js` — EXIT 0
2. `firebase emulators:exec --project kaam-efa04-rules-test --only firestore "cd rules_tests && node --test --test-timeout=120000 firestore.rules.test.mjs"` — EXIT 0, **30 tests, 30 pass, 0 fail**
3. `firebase emulators:exec --project kaam-efa04-rules-test --only storage "cd rules_tests && node --test --test-timeout=120000 storage.rules.test.mjs"` — EXIT 0, **5 tests, 5 pass, 0 fail**
4. `firebase emulators:exec --project kaam-efa04-rules-test --only auth,functions,firestore,storage "node --test --test-timeout=180000 rules_tests/functions.integration.test.mjs"` — EXIT 0, **72 tests, 72 pass, 0 fail, 0 cancelled, 0 skipped**
5. `firebase emulators:exec --project kaam-efa04-rules-test --only auth,functions,firestore,storage "node --test --test-timeout=180000 rules_tests/functions.accept_offer_fault_injection.test.mjs"` with `KAAM_TEST_FAIL_POINT=after_accept_offer_reads_before_writes` — EXIT 0, **1 test, 1 pass, 0 fail**
6. `flutter analyze` — EXIT 0, "No issues found!"
7. `flutter test` — EXIT 0, **27 tests passed**

### New/covered Phase 4.2 automated tests
- `Phase4.2 acceptOffer: concurrent acceptance yields exactly one success, one job, consistent offers/task/mirror, loser cannot create assignment`
- `Phase4.2 acceptOffer: repeated same-worker acceptance/retry creates no duplicate jobs, audit events, or notifications`
- `Phase4.2 acceptOffer: two different tasks can be accepted independently`
- `Phase4.2 acceptOffer: stale mirror/cancelled/assigned/unavailable task cannot be accepted`
- `Phase4.2 worker eligibility: missing profile/role/pending/unverified/canAcceptTasks disabled/reconcile/deleted/inactive/blocked rejected; owner cannot spoof worker id`
- `Phase4.2 acceptOffer fault-injection: transaction failure leaves no partial state` (separate fail-point run)

### Existing relevant tests retained/passing
- `acceptOffer: unauthenticated is rejected`
- `acceptOffer: wrong owner is rejected`
- `acceptOffer: success creates one job, updates task, rejects competitors, creates deterministic notification`
- `acceptOffer: repeated acceptance is rejected (idempotent/safe)`
- `acceptOffer: concurrent acceptance yields one success, one job, one accepted offer`
- `Phase4.1 worker eligibility: unapproved/suspended workers cannot accept approved open task; approved worker can`
- Firestore rules tests covering direct offer-status forge and task assignment-field tampering

## Concurrency methodology
- Genuine concurrent callable requests issued with `Promise.all([...callFn('acceptOffer', ...), ...])` against Firebase Auth/Functions/Firestore emulators (same project `kaam-efa04-rules-test`).
- Assertions verified post-run state in Firestore emulator: job count, offer statuses, task/mirror status, accepted IDs, notification count, audit count.
- No sequential-only race simulation used as proof.

## Remaining limitations / blockers
- No Android device/manual UI walkthrough performed in this pass.
- No dedicated widget/integration test harness for real Firebase UI flows in this repo (existing Flutter tests are local/widget-level).
- `acceptOffer` fail-point test is run as a separate emulator invocation (required to inject env var into Functions emulator process); it is not part of the default integration suite.
- Full Phase 4 remains incomplete (4.3-4.6 not closed). No APK build.

## Safety confirmation
- No Firebase deploy.
- No production/staging data changes.
- No fake records created in production.
- No secrets exposed/committed.
- No git reset/clean/stash/checkout/switch/commit/push.
- No APK rebuild.