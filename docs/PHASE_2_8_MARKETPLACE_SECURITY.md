# KAAM Phase 2.8 — Marketplace Workflow Security

**Date:** 2026-12-26  
**Project:** `C:\flutter dev\Projects\kaam` (`kaam-efa04`)  
**Branch:** `saif-ui` (unchanged)  
**Scope:** Targeted marketplace workflow security only. No Phase 3. No Firebase deploy. No production data changes.

## 1. Initial Git status

Before Phase 2.8 edits (captured):

```text
 M firestore.rules
 M lib/main.dart
 M macos/Flutter/GeneratedPluginRegistrant.swift
 M pubspec.lock
 M pubspec.yaml
 M rules_tests/firestore.rules.test.mjs
 M windows/flutter/generated_plugin_registrant.cc
 M windows/flutter/generated_plugins.cmake
?? docs/PHASE_2_6_INDEPENDENT_SECURITY_AUDIT.md
?? docs/PHASE_2_7_SECURITY_REMEDIATION.md
```

All existing uncommitted changes were preserved. No files were reverted.

## 2. Phase 2.7 findings addressed

| Phase 2.7 / 2.6 finding | Phase 2.8 action | Status |
|---|---|---|
| P2.6-RULE-3 / offer creation weak (no task existence/open/owner validation, no amount validation, spoofable fields, duplicate risk) | Added trusted callable `submitOffer`; blocked direct Firestore offer create in rules; client now uses callable | Fixed (emulator-tested) |
| P2.6-RULE-1 / nested task data could bypass protected fields via broad `data` map | Replaced blacklist with strict owner data-key change allowlist + type checks; create also uses strict nested allowlist | Fixed (emulator-tested) |
| P2.6-FN-1 / acceptOffer competing-offer discovery TOCTOU (pre-transaction query) | Replaced pre-transaction competing-offer query with transactional `tx.get(query)` inside transaction before writes | Fixed for discovery window (emulator-tested; see concurrency limits) |
| App Check debug-only but readiness not documented for Phase 2.8 | Re-verified code/config and documented platform readiness, init order, emulator compatibility, monitoring-first rollout | Documented (no enforcement) |
| Chat/notification regression risk | Re-verified chat participant guards and notification rules; added/kept regression tests | Re-verified (no redesign) |

## 3. Offer creation architecture

### Before
- Worker client wrote offers directly to Firestore (`addOffer` -> `offers.add(...)`).
- Rules checked only basic fields (`workerId == auth.uid`, `taskOwnerId != auth.uid`, title non-empty, status Pending/absent).
- No server-side validation of task existence/open/ownership/assignment, no amount/message validation, no deterministic duplicate prevention.

### After (Phase 2.8)
- **Trusted path:** Flutter `FirestoreDatabaseService.submitOffer()` calls callable `submitOffer`.
- **Direct client create blocked:** `firestore.rules` `offers/{offerId}` `allow create: if false`.
- **Function validates:** auth required; taskId required; amount parsed/validated (positive, numeric, bounded); message required (>=10 chars, max 1000); trusted user role from `users/{uid}` (rejects explicit client/admin/unknown roles; allows worker/missing-role for compatibility); task exists (canonical task doc by taskId, fallback to discovered/open doc); task owner exists; task is open; task not assigned/accepted; caller is not task owner.
- **Trusted identity fields:** server sets `taskId`, `taskTitle`, `taskOwnerId`, `workerId=uid`, `status='Pending'`, timestamps; client-supplied owner/worker/status/taskTitle are not trusted.
- **Deterministic ID:** `offer_{taskId}_{workerId}`.
- **Duplicate/active-offer handling:** transaction reads existing deterministic offer; rejects if existing status is pending/accepted (`already-exists`). If an existing rejected/cancelled offer exists, function replaces it with a new pending offer under the same deterministic ID (safe re-submit path; no duplicate active offer).
- **UI compatibility:** `TaskDetailsScreen` now calls `submitOffer()` and shows function result/error; `SendOfferScreen` UI unchanged.

## 4. Offer field permission matrix

| Field | Worker (trusted submitOffer) | Worker (direct client) | Task owner client (direct) | Admin | Notes |
|---|---|---|---|---|---|
| offerId | Set by function (doc ID) | Blocked | Blocked | Admin SDK only | Deterministic `offer_{taskId}_{workerId}` |
| taskId | Set from server-read task | Blocked | Blocked | Admin SDK only | Required input; validated against task |
| taskTitle | Set from server-read task | Blocked | Blocked | Admin SDK only | Not trusted from client |
| taskOwnerId | Set from server-read task | Blocked | Blocked | Admin SDK only | Must match task owner |
| workerId | Set to auth uid | Blocked | Blocked | Admin SDK only | No spoofing |
| workerName | Allowed (bounded string) | Blocked | Blocked | Admin SDK only | Can be edited while pending by worker via rule-limited update |
| price | Allowed (validated amount) | Blocked | Blocked | Admin SDK only | Editable while pending by worker via rule-limited update |
| message | Allowed (validated length) | Blocked | Blocked | Admin SDK only | Editable while pending by worker via rule-limited update |
| status | Server sets `Pending` | Blocked | Blocked | Admin SDK only | Accept/reject only via trusted acceptOffer |
| createdAt | Server set/preserved | Blocked | Blocked | Admin SDK only | Immutable to clients |
| updatedAt | Server set | Worker may update (int) on pending edit | Blocked | Admin SDK only | Limited update only |
| submittedBy | Server set uid | Blocked | Blocked | Admin SDK only | Audit metadata |

**Direct client update (rules):** worker may update only `price,message,updatedAt,workerName` on their own **Pending** offer; identity/task/status/createdAt immutable.  
**Direct client delete (rules):** worker or task owner or admin may delete (withdraw/cancel/cleanup path preserved).  
**Direct accept/reject:** blocked; only `acceptOffer` callable.

## 5. Nested task field permission matrix

| Field / path | Client owner create | Client owner update | Worker | Admin | Trusted backend |
|---|---|---|---|---|---|
| ownerId | Self only | Immutable | No | Yes | Yes |
| taskId | Optional string | Immutable | No | Yes | Yes |
| kind | `client`/`open` | Immutable | No | Yes | Yes |
| title | Required string | Allowed (string) | No | Yes | Yes |
| description | Optional string | Allowed (string) | No | Yes | Yes |
| category | Optional string | Allowed (string) | No | Yes | Yes |
| budget | Optional string | Allowed (string) | No | Yes | Yes |
| location | Optional string | Allowed (string) | No | Yes | Yes |
| deadline | Optional string | Allowed (string) | No | Yes | Yes |
| workType | Optional string | Allowed (string) | No | Yes | Yes |
| info/action (top-level) | Not used by create path; blocked by schema assumptions where absent | Allowed (string) | No | Yes | Yes |
| status (top-level) | Must be `Open`/absent | Immutable | No | Yes | Yes |
| createdAt | Optional int | Immutable | No | Yes | Yes |
| updatedAt | Optional int | Allowed (int) | No | Yes | Yes |
| accepted*/assigned*/worker* (top-level) | Blocked | Blocked | No | Yes | Yes |
| data (map) | Optional map, strict key allowlist | Only safe keys may CHANGE (strict allowlist) | No | Yes | Yes |
| data.title/description/category/budget/location/deadline/workType/due/price/where/mode/km/posted/info/action/client/docId | Allowed (typed strings) | Allowed to change (typed strings) | No | Yes | Yes |
| data.taskId/data.ownerId | Allowed on create (typed/owner match) | Not owner-changeable | No | Yes | Yes |
| data.status/data.workerId/data.worker/data.acceptedOfferId/data.acceptedWorkerId/data.assignedWorkerId/data.workerName/data.clientId/data.acceptedWorkerName | Blocked on create | Not owner-changeable (may remain unchanged on legacy docs) | No | Yes | Yes |
| Unknown data keys | Blocked on create | Cannot be newly changed/added | No | Yes | Yes |

## 6. Firestore rules changes

- **Offers:** direct client create blocked (`allow create: if false`); worker update restricted to own pending offer safe fields (`price,message,updatedAt,workerName`) with identity/task/status/createdAt immutability; delete remains worker/task-owner/admin.
- **Tasks create:** strict nested `data` key allowlist and type checks; blocks workflow/assignment keys in data; ownerId in data must match auth.
- **Tasks owner update:** strict allowlist for changed top-level fields; strict allowlist for changed nested `data` keys (not just blacklist); protected workflow/identity nested keys may remain untouched on legacy docs but cannot be changed/added; top-level and nested type checks.
- **No rule weakening:** notification/chat/task/job/review hardening retained.

## 7. Cloud Function changes

- **Added `submitOffer` callable:** auth, trusted role check, input validation, server task read, owner/open/assigned validation, deterministic offer ID, transaction with authoritative task+offer re-read, duplicate-active rejection, safe re-submit over rejected/cancelled deterministic offer, server-owned fields only.
- **Updated `acceptOffer`:** removed pre-transaction competing-offer discovery query; competing offers are now discovered via transactional `tx.get(query)` inside the transaction (taskId query preferred, taskTitle fallback for legacy). Authoritative reads remain before writes.
- **No secrets added.** No App Check enforcement added in functions.

## 8. Offer acceptance concurrency analysis

### Evidence
- `acceptOffer` reads selected offer, task refs, job doc, and competing-offer query results via `tx.get(...)` inside `db.runTransaction(...)` before any writes.
- Competing offer discovery is transactional (`tx.get(query)`), eliminating the previous pre-transaction query discovery window where a newly created offer could be missed.
- Job ID is deterministic (`job_{taskId}`) and existing-job check is transactional.
- Offer/task ownership and open-state are revalidated transactionally.
- Competing offers are rejected only when same owner+task and still pending.

### Tests
- Existing: unauthenticated/wrong-owner rejected, success creates one job/updates task/rejects competitors/creates deterministic notification, repeated acceptance rejected, concurrent acceptance yields one success/one job/one accepted+one rejected.
- Added: competing pending offer present at acceptance is rejected transactionally (transactional query case).

### Residual concurrency limitation (honest)
- A true "insert competing offer between transaction reads and commit from outside" race is not deterministically reproducible in this emulator test harness. The code now uses a transactional query read, which removes the previously identified pre-query discovery gap. Any remaining race would be constrained by Firestore transaction isolation/contended-write behavior; no claim of perfect serializable external behavior is made beyond the transaction/query evidence and emulator tests.

## 9. App Check platform readiness

| Area | Status | Evidence / note |
|---|---|---|
| Existing debug activation | Present (debug-only) | `lib/main.dart`: `FirebaseAppCheck.instance.activate(...)` only when `kDebugMode && !kIsWeb`; AndroidDebugProvider / AppleDebugProvider |
| Initialization ordering | Correct | `Firebase.initializeApp(...)` runs before App Check activation |
| Emulator/local compatibility | Preserved | Debug-only, non-fatal try/catch, not enabled on web debug |
| Android release provider readiness | Not production-ready | Requires Play Integrity/App Check Console registration and release app attestation setup; no code-side release enforcement enabled |
| iOS provider readiness | Not production-ready | Requires App Attest/DeviceCheck/App Check Console setup; no release enforcement enabled |
| Web provider readiness | Not production-ready | No web debug activation; release requires reCAPTCHA Enterprise/site key configured in Firebase Console (not hardcoded) |
| Debug tokens | No token committed | No debug token values stored in source |
| Monitoring-first enforcement | Documented only | Do not enforce before client/provider rollout and monitoring |
| Production enforcement | **NOT enabled** | Intentionally off |

## 10. Chat and notification regression findings

- **Chat:** deterministic UID-pair chat ID remains (`chat_<uidA>_<uidB>`). `addChatMessage` still requires auth + exactly 2 participant UIDs including current user. `ChatScreen.send()` still fail-closes when `otherUserId` is missing. Chat rules still require participant membership and no legacy fallback.
- **Chat entry points (re-inspected):** task card, worker profile, client notification screen, worker task detail, worker my job screen, worker notification screen all pass UID fields when available and remain fail-closed when missing.
- **Notifications:** cross-user client creation remains blocked by rules. Owner notification updates remain limited to `read/readAt/updatedAt`; identity/event fields immutable. `acceptOffer` remains the trusted server-side business notification path with deterministic event key.
- **No redesign performed.**

### Unresolved (documented)
- Legacy chats without valid participants remain inaccessible until admin-reviewed migration (not executed).
- Message notifications may still lack sender UID in stored payloads, causing fail-closed chat open.
- Trusted server-side notifications are still incomplete for unimplemented business events (job completion, review lifecycle events beyond review submission, payments/payouts/verification flows not implemented).

## 11. Files changed

Phase 2.8 code/test/doc changes:
- `firestore.rules`
- `functions/index.js`
- `lib/database/database_service.dart`
- `lib/database/firestore_database_service.dart`
- `lib/worker_screens/task_detail_screen.dart`
- `rules_tests/firestore.rules.test.mjs`
- `rules_tests/functions.integration.test.mjs`
- `docs/PHASE_2_8_MARKETPLACE_SECURITY.md`

Pre-existing uncommitted changes preserved (not reverted): `lib/main.dart`, `pubspec.yaml`, `pubspec.lock`, `macos/Flutter/GeneratedPluginRegistrant.swift`, `windows/flutter/generated_plugin_registrant.cc`, `windows/flutter/generated_plugins.cmake`, and pre-existing untracked docs `docs/PHASE_2_6_INDEPENDENT_SECURITY_AUDIT.md`, `docs/PHASE_2_7_SECURITY_REMEDIATION.md`.

## 12. Test commands and exact results

| Command | Result |
|---|---|
| `git status --short` (before edits) | ` M firestore.rules`, ` M lib/main.dart`, ` M macos/Flutter/GeneratedPluginRegistrant.swift`, ` M pubspec.lock`, ` M pubspec.yaml`, ` M rules_tests/firestore.rules.test.mjs`, ` M windows/flutter/generated_plugin_registrant.cc`, ` M windows/flutter/generated_plugins.cmake`, `?? docs/PHASE_2_6_INDEPENDENT_SECURITY_AUDIT.md`, `?? docs/PHASE_2_7_SECURITY_REMEDIATION.md` |
| `flutter pub get` | PASS (`Got dependencies!`; 21 packages have newer incompatible versions available) |
| `node --check functions/index.js` | PASS (exit code 0, no output) |
| `flutter analyze` | PASS (`No issues found!`) |
| `flutter test` | PASS (`00:14 +15: All tests passed!`) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only firestore "node --test rules_tests/firestore.rules.test.mjs"` (with local JAVA_HOME set for shell) | PASS (`tests 19, pass 19, fail 0`) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only storage "node --test rules_tests/storage.rules.test.mjs"` (with local JAVA_HOME set for shell) | PASS (`tests 5, pass 5, fail 0`) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only auth,functions,firestore,storage "node --test rules_tests/functions.integration.test.mjs"` (with local JAVA_HOME set for shell) | PASS (`tests 14, pass 14, fail 0`; functions loaded: `acceptOffer, submitOffer, submitReview`) |

## 13. Tests not run

- Real device/end-to-end Flutter flows (no device/emulator UI run in this session).
- App Check provider runtime verification (requires Firebase Console/provider setup and real app attestation).
- Staging/live Firebase integration against production project.
- Deterministic mid-transaction competing-offer insertion race (harness cannot pause transaction). A transactional-query consistency test was added instead.

## 14. Remaining security risks

- **High:** App Check not production-enforced; debug-only activation only.
- **High:** Legacy chat migration not executed; legacy chats remain inaccessible by design.
- **Medium:** Chat open still fail-closed when notification/message payload lacks participant UID.
- **Medium:** Trusted backend coverage incomplete for unimplemented business-event notifications/lifecycle events (no fake events added).
- **Medium:** Task reads remain broad (`isSignedIn()` can read tasks); owner workflow still not fully server-state-machined beyond protected fields.
- **Medium:** submitOffer role check is Firestore-profile based (no custom claim for worker role); missing-role accepted for backward compatibility, unknown explicit role rejected.
- **Low:** No rate limiting / abuse monitoring / App Check enforcement for callable functions.
- **Low:** Firestore indexes file still empty; monitor for query/index needs before production.

## 15. Future deployment instructions (DO NOT execute now)

1. Review code/rules/functions diff and run full emulator suites.
2. Configure App Check providers in Firebase Console (Play Integrity, App Attest/DeviceCheck, reCAPTCHA Enterprise) and register debug tokens for dev/test.
3. Deploy after approval in order:
   - `firebase deploy --only functions --project kaam-efa04`
   - `firebase deploy --only firestore:rules --project kaam-efa04`
   - `firebase deploy --only storage --project kaam-efa04`
4. Monitor App Check metrics before enforcement.
5. Run admin-reviewed legacy chat migration dry-run (deterministic UID mapping only; no guesses).
6. Smoke-test with real test accounts: worker offer submit, duplicate offer, offer accept/reject, chat open, notifications.

## 16. Explicit GO/NO-GO decision

**NO-GO (for production).**

Phase 2.8 marketplace workflow targets are implemented and emulator-tested (secure offer creation callable + blocked direct offer create, stricter nested task data allowlists, transactional competing-offer query in `acceptOffer`, chat/notification regression checks). Production remains blocked by missing App Check enforcement/provider rollout, legacy chat migration, incomplete trusted backend coverage for all business notifications, and lack of staged live deployment verification. No Phase 3 started.
