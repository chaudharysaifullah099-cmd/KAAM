# KAAM Phase 2.9 — Security Integration and Closure

**Date:** 2026-12-26  
**Project:** `C:\flutter dev\Projects\kaam` (`kaam-efa04`)  
**Branch:** `saif-ui` (unchanged)  
**Scope:** Targeted security integration/closure only. No Phase 3. No Firebase deploy. No production data changes.

## 1. Initial Git branch and worktree status

- Branch: `saif-ui`
- `git status --short` (before Phase 2.9 edits):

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
```

## 2. Existing uncommitted changes preserved

All existing uncommitted changes were preserved. No files were reverted, stashed, cleaned, or discarded. Phase 2.9 edits were applied on top.

## 3. Files inspected

- Docs: `docs/PRODUCTION_BACKEND_AUDIT.md`, `docs/PHASE_2_SECURITY_IMPLEMENTATION.md`, `docs/PHASE_2_1_SECURITY_REVIEW.md`, `docs/PHASE_2_2_SECURITY_REMEDIATION.md`, `docs/PHASE_2_4_REMEDIATION.md`, `docs/PHASE_2_5_SECURITY_CLOSURE.md`, `docs/PHASE_2_6_INDEPENDENT_SECURITY_AUDIT.md`, `docs/PHASE_2_7_SECURITY_REMEDIATION.md`, `docs/PHASE_2_8_MARKETPLACE_SECURITY.md`
- Rules/config: `firestore.rules`, `storage.rules`, `firestore.indexes.json`, `firebase.json`
- Functions: `functions/index.js`, `functions/package.json`
- Flutter: `lib/main.dart`, `lib/auth/auth_service.dart`, `lib/auth/session.dart`, `lib/authentication_screen/login_screen.dart`, `lib/authentication_screen/create_account_screen.dart`, `lib/authentication_screen/select_role_screen.dart`, `lib/database/database_service.dart`, `lib/database/firestore_database_service.dart`, `lib/worker_screens/task_detail_screen.dart`, `lib/client_screens/task_card.dart`, `lib/client_screens/worker_profile_screen.dart`, `lib/client_screens/notification_screen.dart`, `lib/worker_screens/my_job_screen.dart`, `lib/worker_screens/worker_notification_screen.dart`, `lib/client_screens/chat_screen.dart`
- Tests: `rules_tests/firestore.rules.test.mjs`, `rules_tests/functions.integration.test.mjs`, `rules_tests/storage.rules.test.mjs`, `test/chat_identity_test.dart`, `rules_tests/package.json`

## 4. Files changed and reason for each

Phase 2.9 code/test/doc changes:
- `functions/index.js` — closed submitOffer missing-role compatibility bypass; require explicit trusted `worker` role; reject admin-claim callers for worker-only submitOffer.
- `firestore.rules` — removed free role self-edit; allow one-time role selection only when no valid role was previously set (prevents client->worker escalation by profile edit).
- `lib/main.dart` — App Check activation refactor: debug providers debug-only, production-capable provider selection for Android/iOS/Web, no debug tokens, no enforcement, unsupported platforms handled safely.
- `rules_tests/firestore.rules.test.mjs` — added regression test for role-change-after-set / one-time role selection / cannot modify another user.
- `rules_tests/functions.integration.test.mjs` — added regression test for missing/unknown role rejection on submitOffer.
- `docs/PHASE_2_9_SECURITY_INTEGRATION.md` — this report.

Pre-existing uncommitted changes were not reverted.

## 5. Worker role authorization design

### Authoritative policy (Phase 2.9)
- **submitOffer (worker-only):** requires authenticated caller, explicit `users/{uid}.role == 'worker'`, and existing user profile. Missing role is rejected (no bypass). Unknown/client/admin roles rejected. Admin custom-claim token is rejected for worker-only submitOffer.
- **Role source:** Firestore `users/{uid}.role` remains the current trusted role record, but self-edit is constrained.
- **Role self-edit hardening:** Firestore rules now allow owner role write only when no valid prior role (`client`/`worker`) exists (one-time selection). Owners cannot change role after it is set. Admin may update role via admin path (cannot set `admin`).
- **Admin identity:** remains Firebase Auth custom claim `admin==true` (trusted).

### Residual trust gap (honest)
- Initial role selection is still self-selected by the user (one-time). This is safer than editable profile-field escalation, but **not equivalent** to admin-provisioned worker custom claims.
- A user can still self-select `worker` during first role setup if no role exists. Therefore “become worker only by trusted provisioning” is **not fully closed** without a trusted provisioning workflow.
- No custom `worker` claim exists.

## 6. Legacy worker account provisioning/migration plan

**Do not execute automatically.**

1. Export users where `role` is missing/unknown or where `role==worker` but account legitimacy is uncertain.
2. For legitimate existing workers missing role, admin reviews evidence (existing worker profile, offers/jobs history) and sets `role='worker'` via trusted Admin SDK/admin tool.
3. Preferred future hardening: add admin-provisioned custom claim `worker=true` (or equivalent) and require claim+role agreement for privileged worker actions.
4. Reconcile conflicting records (admin claim + worker role, missing profile, unknown role) via admin-reviewed report.
5. Dry-run in emulator/staging first; no production writes without explicit approval.

## 7. App Check platform configuration and rollout

### Code/config status (Phase 2.9)
- `lib/main.dart` activates App Check after Firebase init.
- Debug builds: debug providers only (`AndroidDebugProvider`, `AppleDebugProvider` for mobile; web debug only when `APP_CHECK_WEB_SITE_KEY` is supplied). No debug tokens committed.
- Release/profile builds: `AndroidPlayIntegrityProvider` (Android), `AppleAppAttestProvider` (iOS), `ReCaptchaV3Provider` on web only when `APP_CHECK_WEB_SITE_KEY` is supplied via `--dart-define`. No debug providers in release.
- Unsupported desktop platforms: activation skipped with log (no false “active” claim).
- Activation is non-fatal (try/catch) to avoid breaking local workflows; this means rollout verification is required before enforcement.

### Platform/configured support
- Android: configured in code (Play Integrity for release). Firebase Console/App Check registration required.
- iOS: code path present (App Attest for release) but iOS Firebase/App Check console setup must be verified before claiming support.
- Web: code path present (reCAPTCHA v3 via dart-define key). Firebase Console + site key required.
- macOS/Windows/Linux: not App-Check-enforced by this code path.

### Manual Firebase Console/setup steps required
1. Register Android app in Firebase App Check with Play Integrity; complete Play Console linkage.
2. Register iOS app with App Attest/DeviceCheck as appropriate.
3. Register Web app with reCAPTCHA v3/Enterprise and obtain site key; pass with `--dart-define=APP_CHECK_WEB_SITE_KEY=...`.
4. Register debug tokens in Firebase Console for dev/test devices only (never commit tokens).
5. Start in **Monitor** mode for Functions/Firestore/Storage.
6. Verify valid requests produce App Check metrics and invalid/missing attestation is visible.
7. Only after monitoring is clean, enable enforcement gradually (Functions first, then Firestore/Storage as compatible).
8. Rollback: disable enforcement in Console; keep provider code; investigate rejected legitimate clients.

### Verification limitations
- No production App Check verification performed.
- No Firebase Console configuration changed.
- Emulator tests do not prove production App Check enforcement.

## 8. Chat UID coverage and legacy migration plan

### Re-inspected entry points
- `lib/client_screens/task_card.dart` — passes `workerId/acceptedWorkerId` for Open Chat. Fail-closed in chat/service if missing.
- `lib/client_screens/worker_profile_screen.dart` — passes `worker.id/workerId/uid`. Fail-closed if missing.
- `lib/client_screens/notification_screen.dart` — message open passes `senderId/otherUserId/userId`. Fail-closed if missing.
- `lib/worker_screens/task_detail_screen.dart` — passes `ownerId/clientId`. Fail-closed if missing.
- `lib/worker_screens/my_job_screen.dart` — passes `clientId/ownerId`. Fail-closed if missing.
- `lib/worker_screens/worker_notification_screen.dart` — passes `senderId/otherUserId/userId`. Fail-closed if missing.

### Status
- No insecure fallback to names/titles. Deterministic UID-pair chat ID remains.
- Missing/invalid participant IDs fail closed (safe) but can block legitimate chat.

### Legacy chat migration plan (NOT executed)
1. Inventory chats missing valid `participants`/`participantIds` or using legacy name-based IDs.
2. Determine participant UIDs only from trusted records (job/offer/task records containing both UIDs, or admin-verified mapping).
3. Do not guess from display names.
4. Dry-run report: migratable (deterministic), ambiguous (manual review), invalid (leave denied).
5. For migratable chats, write `participants`, `participantIds`, `chatType='direct'`, migration metadata; keep messages untouched.
6. Handle collisions by deterministic UID-pair ID; merge only with admin-reviewed proof.
7. Re-run emulator tests before any deploy. Keep fail-closed rules until migrated.

## 9. Trusted notification event coverage

### Actual trusted/implemented
- **Offer accepted:** server-authoritative in `acceptOffer` (deterministic notification ID/event key, recipient worker, sender client). Covered by emulator tests.
- **Offer submitted:** no user-facing cross-user notification implemented (and no trusted workflow added). Do not fake.
- **Reviews:** submission is trusted callable; no separate cross-user review notification workflow implemented.
- **Chat messages:** no FCM/server push notification workflow; in-app chat is Firestore message-based.

### Rules posture
- Cross-user client notification creation blocked.
- Owner may create only self notification.
- Owner updates limited to read/readAt/updatedAt; identity/event fields immutable.

### Not implemented (documented only)
- Job completion, cancellation, payment, payout, refund, verification decision notifications — no trusted workflow implemented.

## 10. Task/marketplace authorization findings

- Offer creation now trusted callable + direct create blocked (Phase 2.8, retained).
- Offer acceptance trusted callable; transactional query used for competing offers.
- Task owner updates constrained by strict top-level and nested data allowlists/type checks; workflow fields blocked.
- Task reads remain broad (`isSignedIn()`), which is consistent with current marketplace browsing but broader than least-privilege.
- Jobs/reviews direct client create blocked; trusted functions used.
- No speculative field-level redesign applied.

## 11. Rate-limiting findings and limitations

- **Present protections:** deterministic IDs prevent duplicate review per job and duplicate active offer per worker/task; repeated acceptance rejected; App Check code prepared (not enforced).
- **Missing protections:** no server-side rate limit/quota for submitOffer/submitReview/acceptOffer/chat message writes; no abuse monitoring/alerts.
- **Limitation:** reliable rate limiting needs trusted counters (Firestore/Redis) or App Check enforcement + backend quotas. Client-side throttling is not security.
- **Not claimed:** no effective production abuse-rate limiting is active.

## 12. Firestore index findings

- `firestore.indexes.json` contains no indexes.
- Reviewed actual queries:
  - `submitOffer`/task lookups use single-field/equality queries (`tasks.taskId==`, `kind==`, limits) and doc reads.
  - `acceptOffer` transactional competing query uses equality filters (`taskOwnerId==` + `taskId==` or `taskOwnerId==` + `taskTitle==`) — equality-only filters generally do not require composite indexes.
  - Flutter queries use simple `where` filters (`ownerId`, `taskOwnerId`, `workerId`, `title`) and collection reads.
- **No new composite index added** because no confirmed composite-index-required query was identified.
- Manual verification still required in staging/emulator logs before production deploy.

## 13. Staging project status

- No separate staging Firebase project is configured in inspected repo files (`.firebaserc` not present; default project id in tests/docs is `kaam-efa04`).
- `kaam-efa04` must be treated as production unless independently proven otherwise.
- No live tests were run against production.

### Manual staging setup required
1. Create a separate Firebase staging project.
2. Add staging FlutterFire config / aliases separately (do not overwrite production).
3. Deploy rules/functions/indexes to staging only after review.
4. Run emulator and staging smoke tests with test accounts.
5. Never point destructive tests at production.

## 14. Exact tests run and results

| Command | Result |
|---|---|
| `git status --short` | Captured (see section 1) |
| `node --check functions/index.js` | PASS (exit 0) |
| `flutter analyze` | PASS (`No issues found!`) |
| `flutter test` | PASS (`All tests passed!` 15 tests) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only firestore "node --test rules_tests/firestore.rules.test.mjs"` (JAVA_HOME set locally for shell) | PASS (`20 passed, 0 failed`) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only storage "node --test rules_tests/storage.rules.test.mjs"` (JAVA_HOME set) | PASS (`5 passed, 0 failed`) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only auth,functions,firestore,storage "node --test rules_tests/functions.integration.test.mjs"` (JAVA_HOME set) | PASS (`15 passed, 0 failed`; loaded `acceptOffer, submitOffer, submitReview`) |

## 15. Manual actions still required

- Firebase Console: configure App Check providers (Play Integrity/App Attest/reCAPTCHA), debug tokens, monitoring, and staged enforcement.
- Admin-reviewed legacy worker role reconciliation for users missing role (no auto migration).
- Admin-reviewed legacy chat migration dry-run/report (no auto migration).
- Verify iOS/Web Firebase project configuration before claiming App Check support on those platforms.
- Create/configure separate staging Firebase project.
- Deploy rules/functions/indexes only after explicit approval.
- Real-device/browser verification for App Check attestation and chat flows.

## 16. Remaining security risks

- **High:** App Check not enforced/verified in production; release activation depends on console/provider setup and web site key.
- **High:** Worker role is still self-selected at first setup (one-time). No worker custom-claim provisioning; missing-role bypass closed but trusted provisioning is not fully implemented.
- **High:** Legacy chat migration not executed; legacy chats remain inaccessible by design.
- **Medium:** Chat open fails closed when notification/message payload lacks sender UID.
- **Medium:** No server-side rate limiting/abuse quotas.
- **Medium:** Task reads remain broad (`isSignedIn()`).
- **Medium:** Trusted backend notification coverage incomplete for unimplemented business events.
- **Low:** No separate staging project configured.

## 17. Production deployment readiness decision

**NO-GO.**

Reason: high-risk gaps remain (App Check not enforced/production-verified, worker authorization still relies on self-selected initial role rather than trusted provisioning/claim, legacy chat migration unresolved, no rate limiting, no staging project/live verification). Emulator tests passed for covered scenarios, but they do not prove production enforcement.

No Phase 3 started.
