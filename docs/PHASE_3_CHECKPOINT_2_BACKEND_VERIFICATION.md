# KAAM Phase 3 Checkpoint 2 — Backend Callable Security & Regression Testing

**Date:** 2026-12-26  
**Project:** `C:\flutter dev\Projects\kaam`  
**Branch:** `saif-ui` (confirmed)  
**Emulator project ID:** `kaam-efa04-rules-test` (local only)  
**Scope:** Verify/fix Phase 3 callables (`withdrawOffer`, `cancelTask`, `createReport`) and related rules. No deploy. No production/staging data changes.

## 1. Safety

- Preserved all existing changes (no reset/clean/stash/checkout/commit/push).
- No Firebase deployment. No production/staging data modifications. No migrations.
- Local Firebase emulators only; no production credentials.

## 2. Bugs found and fixed

1. **`cancelTask` transaction ordering bug (real consistency defect).**
   - **Issue:** `cancelTask` performed `tx.update(taskRef, ...)` before `tx.get(offers query)`. Firestore Admin SDK transactions require reads before writes; callable failed with `INTERNAL` ("Firestore transactions require all reads to be executed before all writes").
   - **Impact before fix:** callable was broken (no partial commit observed because transaction threw). Open-task cancellation and pending-offer rejection could not complete.
   - **Fix:** read pending offers query before writes, then update task and pending offers in the same transaction. Atomicity preserved (single transaction).
   - **File:** `functions/index.js`.

2. **Integration test assertion bug.**
   - **Issue:** used `snap.exists` (property) instead of `snap.exists()` for Firestore client modular snapshot.
   - **Fix:** corrected test assertion. **File:** `rules_tests/functions.integration.test.mjs`.

## 3. Tests added

### Firestore rules (`rules_tests/firestore.rules.test.mjs`)
- Reporter can read own report; unrelated user denied; admin can read.
- Clients cannot create/update/delete reports directly (including admin client via client SDK path).

### Functions/Auth/Firestore/Storage integration (`rules_tests/functions.integration.test.mjs`)
- `withdrawOffer`: worker can withdraw own pending offer.
- `withdrawOffer`: rejects unauthenticated/other worker/client/accepted/rejected/missing.
- `withdrawOffer`: concurrent withdrawals safe (one success, one failure, final state Withdrawn).
- `cancelTask`: owner cancels open task and pending offers rejected atomically.
- `cancelTask`: rejects unauthenticated/other client/worker/assigned/in-progress/completed/missing.
- `cancelTask`: concurrent cancellations safe (no corruption; final state Cancelled, pending offer rejected).
- `createReport`: authenticated valid report created server-authoritatively; invalid targetType/reason/missing target/unauth rejected.
- `createReport`: rate limiting blocks excessive reports (11th request RESOURCE_EXHAUSTED).

## 4. Tests executed (exact results)

| Command | Result |
|---|---|
| `node --check functions/index.js` | PASS |
| `flutter analyze` | PASS (No issues found) |
| `flutter test` | PASS (15/15) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only firestore "node --test rules_tests/firestore.rules.test.mjs"` | PASS (24/24) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only storage "node --test rules_tests/storage.rules.test.mjs"` | PASS (5/5) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only auth,functions,firestore,storage "node --test rules_tests/functions.integration.test.mjs"` | PASS (47/47) |

## 5. Security findings / verification

- **withdrawOffer:** auth required; owner-only; pending-only; accepted/rejected/missing rejected; concurrent safe (transaction). PASS.
- **cancelTask:** auth required; task owner only; assigned/in-progress/completed/cancelled/missing rejected; pending offers rejected atomically in same transaction; concurrent safe. PASS.
- **createReport:** auth required; targetType allowlist enforced; reason required; details length bounded; server-authored `reporterId/status/timestamps`; no privileged field fabrication path. PASS.
- **Reports rules:** owner/admin read only; unrelated user denied; client create/update/delete denied. PASS.
- **Rate limiting:** existing rate-limit mechanism applied to new callables; createReport limit exercised (PASS). Withdraw/cancel use same mechanism (not separately stress-tested beyond normal path).
- **No existing collection permissions weakened** (full rules suite passed).

## 6. Flutter integration (checked)

- `DatabaseService` contract includes `withdrawOffer/cancelTask/createReport` (and no-op implementations).
- `FirestoreDatabaseService` passes expected callable args and maps responses/errors.
- `flutter analyze`/`flutter test` pass.
- Existing screens were not rewired in this checkpoint (new APIs available; UI adoption is separate work).

## 7. Remaining defects / gaps

- No dedicated rate-limit exhaustion tests for `withdrawOffer` and `cancelTask` (same mechanism, but not explicitly exercised).
- No emulator test for "accepted offer cannot be withdrawn" in a full task+job accepted workflow (covered by status check; deeper workflow test still useful).
- `cancelTask` currently supports owner cancellation for Open tasks only (by design for now); assigned/in-progress resolution/dispute flows not implemented.
- No UI wiring for new callables yet.
- New callables not production/staging verified.

## 8. Production blockers

- No staging verification/App Check enforcement/real-device verification.
- Payment/dispute full workflows incomplete.
- Broader Phase 3 marketplace scope incomplete.
- Production deployment remains NO-GO.

## 9. Completion statement

Checkpoint 2 is **complete for the scoped verification goal**: the three new callables have meaningful emulator coverage, the discovered `cancelTask` transaction defect was fixed, and relevant regression suites pass. No deploy/staging/prod verification performed.
