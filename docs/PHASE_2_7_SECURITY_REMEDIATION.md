# KAAM Phase 2.7 — Targeted Security Remediation

**Date:** 2026-12-26  
**Project:** `C:\flutter dev\Projects\kaam` (`kaam-efa04`)  
**Branch:** `saif-ui` (unchanged)  
**Scope:** Targeted remediation only. No Phase 3. No deploy. No production data changes/migrations.

## 1. Initial Git status (before Phase 2.7 edits)

```
?? docs/PHASE_2_6_INDEPENDENT_SECURITY_AUDIT.md
```

(Phase 2.5 working changes were already present in files from prior session state; no user changes were reverted.)

## 2. Phase 2.6 findings addressed

| Finding | Action | Status |
|---|---|---|
| P2.6-RULE-1 Task owner broad update allows workflow bypass | Tightened `firestore.rules` task create/update to allow only safe owner-editable fields; blocked status/assignment/acceptance/ownerId/taskId mutation by clients | Fixed (emulator-tested) |
| P2.6-CHAT-1/2/3 chat UID/migration gaps | Revalidated deterministic UID-pair chat ID and fail-closed missing participant behavior; documented entry points/migration | Partially fixed / documented |
| P2.6-NOTIF-1 trusted notifications incomplete | Kept cross-user client create blocked; documented remaining unimplemented business events | Partially fixed |
| P2.6-FN-1 acceptOffer pre-tx discovery TOCTOU | Reviewed; authoritative tx rechecks remain; no unsafe code change made without full redesign | Documented residual risk |
| P2.6-APP-CHECK missing | Added debug-only App Check activation (non-fatal, no prod enforcement) and staged plan | Partially implemented |
| P2.6-TEST gaps | Added rules tests for task field protection, task create constraints, notification protected-field update denial | Improved |

## 3. Task field permission matrix

| Field | Client (owner) | Worker | Admin | Trusted backend (Functions/Admin SDK) |
|---|---|---|---|---|
| ownerId | Create only (self), immutable | No | Yes (admin rule) | Yes |
| taskId | Create only, immutable | No | Yes | Yes |
| title | Edit | No | Yes | Yes |
| description | Edit | No | Yes | Yes |
| category | Edit | No | Yes | Yes |
| budget/price | Edit | No | Yes | Yes |
| location/where | Edit | No | Yes | Yes |
| deadline/due | Edit | No | Yes | Yes |
| workType/mode | Edit | No | Yes | Yes |
| info/action (UI display) | Edit (limited) | No | Yes | Yes |
| status | No (blocked) | No | Yes | Yes (`acceptOffer` uses Admin SDK) |
| assigned/acceptedWorkerId | No | No | Yes | Yes |
| acceptedOfferId | No | No | Yes | Yes |
| acceptedWorkerName/workerName | No | No | Yes | Yes |
| createdAt | Create only, immutable | No | Yes | Yes |
| updatedAt | Edit (set by client/service) | No | Yes | Yes |
| nested `data.status/workerId/worker/taskId/accepted*` | No (blocked when changed) | No | Yes | Yes |

## 4. Firestore rule changes

- **Tasks create:** owner must be auth uid; title required; status must be `Open` (or absent); disallow pre-assigned acceptance/worker fields; kind limited to `client|open`.
- **Tasks update:** owner-only (or admin). Owner updates limited to `title,description,category,budget,location,deadline,workType,info,action,updatedAt,data`; ownerId/taskId/kind/createdAt/status/accepted fields immutable; nested `data.status/workerId/worker/accepted* /taskId` cannot be changed by owner.
- **Tasks delete:** owner/admin only (unchanged).
- **Notifications catch-all:** removed permissive owner `write` on `notifications/{userId}/{document=**}` (was overriding stricter item rules); now `allow write: if false` (reads still owner/admin). Item-level rules remain explicit.
- **Chat/notification previous hardening retained:** participant-only chats (2 distinct UIDs), no legacy fallback, senderId binding, cross-user notification create blocked, owner notification updates limited to read-state fields.

## 5. Functions changes

- No new function deployment changes in this phase. Existing `acceptOffer` and `submitReview` remain the trusted workflows.
- `acceptOffer` re-reviewed: transaction reads critical docs before writes; job/notification IDs deterministic; repeats rejected. Residual: competing-offer discovery uses pre-transaction query (revalidated in tx but may miss newly created offers after query).
- `submitReview` re-reviewed: auth/ownership/completed/self-review/rating/text/deterministic ID/tx duplicate guard present.

## 6. App Check implementation and platform limitations

- Added `firebase_app_check` dependency and debug-only activation in `lib/main.dart`.
- Activation is **non-fatal** and only runs in `kDebugMode && !kIsWeb` with `AndroidDebugProvider`/`AppleDebugProvider`.
- **Not enabled for Web debug** (no safe local key handling in source). **No production provider activation**.
- **No enforcement enabled** in Firebase Console/services.
- Limitations/blockers: Play Integrity (Android release), App Attest/DeviceCheck (Apple release), reCAPTCHA Enterprise/site key (Web) require Firebase Console/project configuration and real app verification; cannot be safely completed/verified here.

## 7. Chat entry-point findings

| Entry point | UID source | Validated | Can initiate chat | Risk |
|---|---|---|---|---|
| `client_screens/task_card.dart` | `task.workerId/acceptedWorkerId` | UI+service fail-closed | Yes when present | Medium: legacy tasks may lack ID |
| `client_screens/worker_profile_screen.dart` | `worker.id/workerId/uid` | UI+service fail-closed | Yes when present | Medium: worker model key mismatch possible |
| `client_screens/notification_screen.dart` | `senderId/otherUserId/userId` | UI+service fail-closed | Only when present | High: message notifications may lack UID |
| `worker_screens/task_detail_screen.dart` | `task.ownerId/clientId` | UI+service fail-closed | Usually yes | Low/Medium |
| `worker_screens/my_job_screen.dart` | `job.clientId/ownerId` | UI+service fail-closed | Only when present | Medium |
| `worker_screens/worker_notification_screen.dart` | `senderId/otherUserId/userId` | UI+service fail-closed | Only when present | High: message notifications may lack UID |

No identity inferred from names/titles. Missing IDs produce safe error.

## 8. Legacy migration plan (non-destructive, NOT executed)

- Export chats where `participants` missing/invalid or chatId is legacy name-based.
- Deterministic mapping only from trusted records with both UIDs (confirmed job/offer/task linkage). No guessing.
- Ambiguous/unlinked chats => admin review queue.
- Admin-only dry-run migration script writes `participants`, `participantIds`, `migrationStatus`, `migratedAt`, `migratedBy`; does not delete messages.
- Re-run emulator tests before any deploy. Keep fail-closed rules until migrated.

## 9. Trusted notification implementation

- Cross-user client notification creation remains blocked by rules.
- `acceptOffer` remains the only verified trusted server-side business notification (deterministic event key).
- No payment/payout/refund/verification business events invented.
- Job completion/review/other lifecycle trusted notifications not fully implemented as backend functions.

## 10. Offer acceptance concurrency review

- Reviewed `acceptOffer`: pre-transaction query discovers candidates; transaction re-reads selected offer/task/job and competing refs before writes. This prevents double-job/double-accept for the same task/job ID.
- Residual risk: competing offer inserted after discovery query but before/around transaction may not be in candidate set (missed rejection). Would leave stale pending offer, not duplicate accepted job.
- Existing permanent integration test covers concurrent acceptance and confirms one success/one job/one accepted+one rejected for pre-existing competing offers.

## 11. Exact files changed

- `firestore.rules`
- `lib/main.dart`
- `pubspec.yaml` (firebase_app_check dependency)
- `pubspec.lock` (dependency lock update)
- `rules_tests/firestore.rules.test.mjs`
- `docs/PHASE_2_7_SECURITY_REMEDIATION.md`

(Pre-existing uncommitted Phase 2.5/2.6 files remain in worktree; not reverted.)

## 12. Exact test commands and results

| Command | Result |
|---|---|
| `git status --short` (before edits) | `?? docs/PHASE_2_6_INDEPENDENT_SECURITY_AUDIT.md` |
| `flutter pub add firebase_app_check` | PASS (dependency added) |
| `flutter analyze` | PASS (No issues found) |
| `flutter test` | PASS (15/15) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only firestore "node --test rules_tests/firestore.rules.test.mjs"` | PASS (15 passed, 0 failed) |
| `node --check functions/index.js` | PASS (previously verified; unchanged this phase) |

## 13. Tests not run and reasons

- `storage.rules.test.mjs` emulator — not rerun (storage rules unchanged this phase; previously PASS 5/5 in Phase 2.6).
- `functions.integration.test.mjs` emulator — not rerun in this phase (functions unchanged; previously PASS 8/8 in Phase 2.6). 
- Real device/E2E chat flow — not available.
- App Check provider/runtime verification — requires Firebase Console / real platform config.

## 14. Remaining risks

- **High:** Legacy chat migration not executed; some chat entry points may still lack runtime UID fields.
- **High:** App Check not production-enforced; debug-only client activation added.
- **High/Medium:** Task owner updates still allow `data` map edits (nested protected keys guarded, but broad schema not fully allowlisted); direct task workflow still not fully server-state-machined.
- **Medium:** Offer creation not validated against existing/open task ownership in rules.
- **Medium:** Trusted backend notifications missing for job completion/review/payment-like flows (no fake events added).
- **Medium:** acceptOffer competing-offer discovery TOCTOU window remains.
- **Low:** No rate limiting / abuse monitoring.

## 15. Future deployment instructions (DO NOT execute)

1. Run full emulator suite (firestore/storage/functions) and Flutter analyze/test.
2. Configure App Check providers in Firebase Console (Play Integrity, App Attest/DeviceCheck, reCAPTCHA) and debug tokens for dev.
3. Deploy Functions then rules/storage after review:
   - `firebase deploy --only functions --project kaam-efa04`
   - `firebase deploy --only firestore:rules --project kaam-efa04`
   - `firebase deploy --only storage --project kaam-efa04`
4. Monitor App Check metrics before enforcement.
5. Perform admin-reviewed legacy chat migration dry-run before enabling chat-dependent UX.

## 16. Explicit GO/NO-GO decision

**NO-GO.**

Task rule hardening and notification protected-field enforcement were improved and emulator-tested, and App Check debug scaffolding was added. Remaining high risks (legacy chat migration/UID propagation, App Check production enforcement, incomplete trusted notification workflows, residual task/offer concurrency/schema gaps) block production readiness. No Phase 3 started.