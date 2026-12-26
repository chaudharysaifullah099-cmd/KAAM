# KAAM Production Backend Audit (Phase 1 — refreshed)

**Date:** 2026-12-26  
**Project:** `C:\flutter dev\Projects\kaam`  
**Firebase project:** `kaam-efa04` (`com.example.kaam`)  
**Branch:** `saif-ui` (unchanged)  
**Audit mode:** Read-only inspection + existing local checks. No deploy, no production data changes, no secrets exposed.

## 1. Current architecture

- **Client:** Flutter (Dart, `sdk ^3.10.1`), Material UI, Provider-style local `AppState` + Firestore-backed service.
- **Auth:** Firebase Auth (`firebase_auth`) + Google Sign-In. Web uses Firebase popup (`signInWithPopup`); mobile uses `google_sign_in` v7 token flow. Session persistence is Firebase default.
- **Database:** Cloud Firestore (primary). No app Node/Mongo backend.
- **Backend logic:** Firebase Cloud Functions code exists for `acceptOffer` and `submitReview` (`functions/index.js`, Node 20, Admin SDK). Not deployed by this audit.
- **Rules:** `firestore.rules` and `storage.rules` exist; emulator tests exist.
- **Notifications:** FCM client token capture + foreground local notification display (`firebase_messaging`); no trusted server push sender. In-app notifications stored in Firestore.
- **App Check:** `firebase_app_check` dependency and debug-only non-fatal activation added in `lib/main.dart` (Android/iOS debug providers only, no web/release enforcement). Not production-enforced.
- **Missing/not production-complete:** Crashlytics, Analytics, Maps integration, payment gateway, server-side FCM delivery, App Check enforcement, monitoring/alerting, backup/runbook, indexes.

## 2. Existing features and implementation status

| Area | Status | Evidence / notes |
|---|---|---|
| Email/password sign-up/sign-in/reset | Implemented (code) | `lib/auth/auth_service.dart`, `lib/authentication_screen/*` |
| Google sign-in (mobile/web) | Implemented (code), console-config dependent | Web popup; mobile google_sign_in v7; Android SHA/package config required in Firebase/Google |
| Role selection (client/worker) | Implemented | `SelectRoleScreen` + local `UserSession` |
| Admin authz | Partial/real | Firebase custom claim `admin==true`; rules/admin service check claim; provisioning script exists (`backend/provision_admin.js`) |
| Client profile | Partial | Firestore `users/{uid}` read/write; no Storage upload flow verified |
| Worker profile/service info | Partial | `workers/{uid}` + user doc updates; verification is field/status based |
| Client task CRUD | Partial | Create/edit/delete flows exist; rules now restrict owner edits to safe fields and block workflow/assignment/status mutation |
| Worker browse/apply offer | Partial | Offer creation exists; rules do not validate target task existence/open state |
| Offer acceptance | Improved, server-authoritative path exists | `acceptOffer` callable Function + transaction + deterministic job/notification IDs; Flutter calls callable |
| Jobs | Partial | Job created by `acceptOffer`; direct client job writes blocked by rules; other lifecycle transitions not fully server-authoritative |
| Chat | Partial / fail-closed | Deterministic UID-pair chat IDs in service; `ChatScreen` blocks missing `otherUserId`; rules require 2 participants + sender match; legacy chats unmigrated/inaccessible |
| Notifications | Partial | Self notifications + server-side offer-accepted notification; cross-user client fabrication blocked by rules; no trusted functions for other business events |
| Reviews | Partial / improved | `submitReview` callable Function with deterministic ID, auth/eligibility/self-review/rating checks; direct client review create blocked |
| Saved items | Partial | Firestore-backed owner-scoped saved jobs |
| Admin dashboard/moderation | Partial | Client-side admin UI/service reads/writes under claim+rules; audit logs collection exists |
| Worker verification | Partial | Status fields/docs model present; no end-to-end Storage evidence workflow verified |
| Earnings/payments | UI/local-partial | No real payment gateway; no trusted payout/transaction workflow |

## 3. Missing and incomplete functionality

- Legacy chat migration (name/subtitle/no-participant chats) not executed; some chat entry points may lack runtime UID.
- Trusted backend workflows missing for job completion/cancellation, review notifications, verification decisions, payment/payout events.
- FCM server-side sender absent (token capture only).
- App Check not production-enforced; web/release provider setup not completed.
- Storage upload/verification document UX not fully verified end-to-end.
- Task/offer schema still mixed (title-based fallbacks remain in places).
- Broad Firestore reads (`tasks/jobs` readable by signed-in users) and some broad owner-write surfaces remain.
- No real payment integration/ledger/reconciliation.
- No Crashlytics/Analytics/monitoring/alerting/backup automation.

## 4. Security vulnerabilities and severity

| Severity | Finding | Status/notes |
|---|---|---|
| High | Legacy chat data inaccessible/unmigrated; runtime UID may be missing on some chat entry points | Rules are fail-closed (safe) but UX/data migration gap remains |
| High | Task workflow bypass surface remains | Owner task edits constrained (Phase 2.7), but task rules still allow broad `data` map edits with nested guards and no full state machine; offer creation not validated against existing/open task |
| High | App Check missing/not enforced | Debug-only client activation added; no production enforcement |
| High | Trusted notification coverage incomplete | Only offer acceptance notification server-side; other business events not trusted |
| Medium | `acceptOffer` competing-offer discovery TOCTOU window | Candidate offers queried pre-tx; authoritative rechecks in tx prevent double job/accept but may miss newly inserted competing offer |
| Medium | Broad reads / data exposure | `tasks` and `jobs` readable by any signed-in user |
| Medium | Offer creation integrity | No rule check that task exists/is open/owner matches taskOwnerId |
| Medium | Admin operations are client-SDK driven | Depends on claims/rules; sensitive actions should move to audited Functions |
| Low | Chat local key uses name/subtitle | Firestore ID is deterministic UID-pair; local cache key can conflate |
| Low | Storage rules test coverage gaps | Missing unauth profile-read and bad verification MIME negative tests |

## 5. External API / Firebase integrations required or optional

| Integration | Required | Current status |
|---|---:|---|
| Firebase Auth | Required | Implemented |
| Cloud Firestore | Required | Implemented |
| Firestore Rules | Required | Present, not deployed by audit |
| Cloud Functions | Required for trusted workflows | Code exists (`acceptOffer`, `submitReview`), not deployed |
| Firebase Storage + rules | Required for profile/verification files | Rules exist; client upload flow not fully verified |
| FCM + server sender | Required for push delivery | Client token/foreground only |
| App Check | Strongly required | Debug-only scaffold, not enforced |
| Crashlytics | Strongly recommended | Missing |
| Analytics | Recommended | Missing |
| Google Maps/Places | Optional (only if location features need it) | Missing |
| Payment gateway | Required only for real payments | Missing (no fake flows) |

## 6. Database schema and migration concerns

**Collections in code/rules:** `users`, `tasks`, `offers`, `jobs`, `reviews`, `chats/{chatId}/messages`, `notifications/{uid}/items`, `savedJobs`, `earnings`, `workers`, `admin_logs`, `platform_config`.

**Concerns:**
- Mixed ID strategy: taskId/docId/title fallbacks; deterministic IDs used for jobs/reviews/acceptance notifications/chat.
- Duplicate task docs (`client`/`open` kinds) increase update complexity.
- Chat legacy docs keyed by encoded name/subtitle and lacking participants.
- No migration scripts executed; migration must be admin-reviewed and non-destructive.
- `firestore.indexes.json` empty.

## 7. Recommended Cloud Functions (next)

1. `acceptOffer` hardening follow-up (already exists): add App Check enforcement (staged), tighter discovery/rate limiting.
2. `submitReview` hardening (already exists): App Check/rate limiting.
3. `completeJob` / job lifecycle transition function (trusted status transitions + notifications).
4. `createTrustedNotification`/internal helpers for server-only business events.
5. Admin moderation callables (verify worker, suspend/restore with Auth Admin SDK + audit log).
6. Legacy chat migration callable/admin script (dry-run + audited apply, no guessing).

## 8. Testing gaps

**Passing local checks (2026-12-26):**
- `flutter analyze` — PASS
- `flutter test` — PASS (15/15)
- Firestore rules emulator — PASS (15 passed, Phase 2.7 run)
- Storage rules emulator — PASS (5 passed, Phase 2.6 run)
- Functions integration emulator — PASS (8 passed, Phase 2.6 run)

**Gaps:**
- No live Firebase integration tests (Auth/Firestore/Storage/FCM/Functions/App Check).
- No device/E2E chat flow test.
- No offer-create rule validation tests.
- No App Check tests/enforcement verification.
- No migration tests.
- No CI pipeline evidence.

## 9. Production deployment blockers

- Legacy chat migration not completed/reviewed.
- App Check not configured/enforced.
- Functions/rules not deployed to production project.
- Trusted workflows incomplete (job lifecycle/business notifications).
- No monitoring/Crashlytics/Analytics/backup/rate limiting.
- No live end-to-end verification on real Firebase project.

## 10. Ordered implementation plan (acceptance criteria)

### Phase 1 — Audit (this document) ✅
- **Acceptance:** report created with architecture, gaps, risks, tests, blockers, ordered plan.

### Phase 2 — Security foundation (mostly implemented, not production-approved)
- **Acceptance:** rules + functions + emulator tests cover authz/acceptOffer/submitReview/chat participants/notifications/storage basics. **Status:** partial; NO-GO.

### Phase 2.7+ — Targeted remediation (next)
- **Acceptance:** task workflow bypasses blocked by rules/functions; chat migration dry-run reviewed; App Check monitor-mode enabled; missing trusted notifications implemented; emulator tests pass.

### Phase 3 — Reliable user workflows (blocked until security GO)
- **Acceptance:** client/worker/admin critical flows pass emulator + real-device smoke tests; no direct-write bypasses; errors/loading/empty states handled.

### Phase 4 — Production hardening
- **Acceptance:** App Check enforced, Crashlytics/Analytics/monitoring enabled, indexes deployed, backup/runbook documented.

### Phase 5 — Release readiness
- **Acceptance:** staging/live smoke tests pass, deployment checklist completed, rollback plan documented, GO decision recorded.

## Terminal summary

- **Inspected:** `lib/`, `functions/`, `firestore.rules`, `storage.rules`, `firebase.json`, `pubspec.yaml`, `rules_tests/`, `test/`, `docs/`.
- **Tests executed:** `flutter analyze` (PASS), `flutter test` (PASS 15/15). Prior emulator evidence: Firestore rules PASS 15/15, Storage rules PASS 5/5, Functions integration PASS 8/8.
- **Issues found:** High-risk remaining gaps in chat migration/UID availability, task workflow rule strictness, App Check enforcement, trusted notification coverage, and production ops readiness.
- **Files changed by this audit refresh:** `docs/PRODUCTION_BACKEND_AUDIT.md` only.