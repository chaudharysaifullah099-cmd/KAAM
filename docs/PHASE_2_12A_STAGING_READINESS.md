# KAAM Phase 2.12A — Staging Readiness & Security Hardening

**Date:** 2026-12-26  
**Project:** `C:\flutter dev\Projects\kaam` (`kaam-efa04`)  
**Branch:** `saif-ui` (confirmed)  
**Scope:** Local hardening/audit for staging readiness. No deploy. No production data changes. No migrations. No Phase 2.12B/Phase 3.

## 1. Safety / preservation

- Git inspected before changes; stayed on `saif-ui`.
- All pre-existing modified/untracked files preserved (no reset/clean/stash/switch/commit/push).
- No Firebase deploy (rules/functions/storage/indexes).
- No production/staging Firebase data modified. No migrations run.
- No secrets/service-account keys committed. No debug App Check tokens committed.
- Existing Firestore/Storage security rules not weakened.

**Initial git status (before Phase 2.12A work):**
```text
 M firestore.rules
 M functions/index.js
 M lib/admin/admin_service.dart
 M rules_tests/firestore.rules.test.mjs
 M rules_tests/functions.integration.test.mjs
?? docs/PHASE_2_10_TRUSTED_IDENTITY_REMEDIATION.md
?? docs/PHASE_2_11_1_INDEPENDENT_SECURITY_AUDIT.md
?? docs/PHASE_2_11_2_RECONCILIATION_FAIL_CLOSED.md
?? docs/PHASE_2_11_3_INDEPENDENT_REMEDIATION_AUDIT.md
?? docs/PHASE_2_11_AUTHORIZATION_INTEGRITY.md
?? rules_tests/functions.reconcile_fault_injection.test.mjs
```

**Final git status (before this report file creation):**
```text
 M firestore.rules
 M functions/index.js
 M lib/admin/admin_service.dart
 M lib/database/database_service.dart
 M lib/database/firestore_database_service.dart
 M rules_tests/firestore.rules.test.mjs
 M rules_tests/functions.integration.test.mjs
?? docs/PHASE_2_10_TRUSTED_IDENTITY_REMEDIATION.md
?? docs/PHASE_2_11_1_INDEPENDENT_SECURITY_AUDIT.md
?? docs/PHASE_2_11_2_RECONCILIATION_FAIL_CLOSED.md
?? docs/PHASE_2_11_3_INDEPENDENT_REMEDIATION_AUDIT.md
?? docs/PHASE_2_11_AUTHORIZATION_INTEGRITY.md
?? rules_tests/fail_point_guard.test.mjs
?? rules_tests/functions.reconcile_fault_injection.test.mjs
```

## 2. Files changed (Phase 2.12A)

- `functions/index.js` — added server-side per-user Firestore-transaction rate limiting for all callables; hardened `KAAM_TEST_FAIL_POINT` to emulator-only (`FUNCTIONS_EMULATOR==='true'`).
- `lib/database/database_service.dart` — added `requestWorkerVerification()` interface/fake.
- `lib/database/firestore_database_service.dart` — added `requestWorkerVerification()` callable wrapper; added stale-claim token refresh + one retry/clear message for approval-related `submitOffer` failures.
- `rules_tests/functions.integration.test.mjs` — added rate-limit tests (normal+limit exceeded+unauth path).
- `rules_tests/fail_point_guard.test.mjs` (new) — guard test proving fail-point seam is emulator-gated and not client-controlled.
- `docs/PHASE_2_12A_STAGING_READINESS.md` (this report).

Pre-existing modified/untracked files were not reverted.

## 3. Initial audit (summary)

- **Staging project config:** No separate staging Firebase project configured. `.firebaserc` default = `kaam-efa04`. `firebase.json`/`lib/firebase_options.dart`/`android/app/google-services.json` all point to `kaam-efa04`. `firebase.json` has `singleProjectMode: true`.
- **Callables (all audited):** `acceptOffer`, `submitOffer`, `requestWorkerVerification`, `setWorkerApproval`, `reconcileWorkerApproval`, `submitReview`. All require auth; admin-sensitive ones require admin token; worker-privileged path uses `assertApprovedWorkerForOffer()`.
- **Rules:** Firestore/Storage rules enforce owner/admin checks; offers/reviews direct-create blocked; chats participant-scoped; admin_logs client-create denied; trusted worker approval fields client-writable denied.
- **Tests present:** Firestore rules, Storage rules, Functions/Auth/Firestore/Storage integration, fail-point fault injection, Flutter tests.

## 4. App Check hardening (assessment)

**Current code (`lib/main.dart`):** App Check activated at startup. Android: debug provider in debug/profile, Play Integrity in release. Apple: debug provider in debug/profile, DeviceCheck in release. Web: `ReCaptchaV3Provider` with `--dart-define=KAAM_APPCHECK_WEB_SITE_KEY` (empty key throws in release). Unsupported platforms/non-web without key: fail-open with warning (no silent bypass in supported mobile release providers; but unsupported platform path is not protected).

**Findings:**
- Debug providers are debug/profile-only in code. **OK**.
- No debug token/secret committed. **OK**.
- Production providers are configured in code (Play Integrity / DeviceCheck / ReCaptchaV3). **Code-prepared, not console-verified**.
- Firebase Console registration/enforcement is not verifiable locally. **NOT VERIFIED / NOT ENABLED by this phase**.
- Unsupported platforms may run without App Check token protection (explicit warning). **Residual risk**.

**Exact Firebase Console configuration required (manual, not performed):**
1. Firebase Console → Build → App Check → Apps: register Android app (`1:744560311694:android:a2563c8950e4bfec26f8df`) with Play Integrity; iOS/macOS app with Device Check/App Attest as appropriate; Web app with reCAPTCHA v3 site key.
2. Add debug tokens only for local dev devices in App Check > Apps > Manage debug tokens (never in source).
3. Monitor App Check metrics before enforcement.
4. Enable enforcement for Cloud Functions / Firestore / Storage only after staging verification confirms legitimate clients pass.
5. For web release, provide real `KAAM_APPCHECK_WEB_SITE_KEY` via build define.

**Real-device verification instructions (not executed):**
- Debug build: confirm debug provider token accepted and callable/rules requests succeed.
- Release build on registered device: confirm Play Integrity/DeviceCheck token present, callable `submitOffer`/`requestWorkerVerification` succeed for authorized user.
- Unregistered/tampered client: confirm requests fail when enforcement enabled (only after staging).
- Do not enable production enforcement until staging pass.

## 5. Callable API rate limiting

**Implemented (server-side, Firestore transaction, per-user+action+window):** `rate_limits/{uid}_{action}_{windowStart}` doc counter incremented atomically in transaction; limit exceeded throws `HttpsError('resource-exhausted', ...)`.

**Limits (configurable via env, not client-controlled):**
| Callable | Default max | Window |
|---|---:|---:|
| `acceptOffer` | 20 | 60s |
| `submitOffer` | 60 | 60s |
| `requestWorkerVerification` | 5 | 10 min |
| `setWorkerApproval` | 60 | 60s |
| `reconcileWorkerApproval` | 60 | 60s |
| `submitReview` | 20 | 60s |

**Notes:** limits are server env-configurable (`KAAM_RL_*`), not request-controlled. Admin callables still require admin auth; rate limit applies after auth (no bypass, no privilege grant). This reduces abuse but is not a full WAF/quota/billing protection.

**Emulator tests added/passed:**
- Normal verification requests allowed up to limit. PASS.
- Limit exceeded returns `RESOURCE_EXHAUSTED`. PASS.
- Unauthenticated request rejected by auth (not limit bypass). PASS.

**Not covered by new tests:** concurrent limit-race stress, retry-after UX, per-IP/device throttling, distributed abuse, all callable-specific exhaustion cases.

## 6. Legacy worker rollout safety

**No auto-approve. No bulk production updates. No migrations performed.**

**Admin review process (safe):**
1. Identify legacy/conflicting accounts (read-only query/export in staging console/admin script review): `role=='worker'` AND (`workerApprovalStatus` missing OR not in approved/rejected/pending/not_requested OR `workerApproved` boolean conflicts with status OR `workerApprovalReconcileRequired==true` OR Auth claim mismatch).
2. Do not auto-approve. Admin reviews evidence/identity outside production data mutation scripts.
3. Admin uses existing trusted callable `setWorkerApproval` (`approve`/`reject`/`reset`) per user; reconciliation via `reconcileWorkerApproval` when needed.
4. User requests verification via callable `requestWorkerVerification` (new client service method added; no new risky UI flow added).
5. After approval/rejection/reconcile, user must refresh ID token (app retries once on approval-related submitOffer failure; user may need sign-out/sign-in if token remains stale).
6. Preserve existing account/profile data; only trusted callable mutates trusted approval fields.

## 7. Token refresh UX

- Server-side enforcement remains source of truth (custom claim + Firestore + reconcileRequired).
- Client `submitOffer` now refreshes ID token once and retries once on approval/reconciliation-related denial, then returns clear message asking sign-out/sign-in if still stale. **Minimal/safe; no forced sign-out.**
- `AuthService.isCurrentUserAdmin()` already forces token refresh. **Existing behavior preserved.**
- Added `requestWorkerVerification()` client method for explicit user-initiated verification request path.
- **Residual:** no dedicated UI screen/banner for "pending/rejected/reconcile required" state; full UX verification requires staging/device test.

## 8. Task/job read-permission audit (no rule changes)

| Collection | Read rule | Assessment |
|---|---|---|
| `users/{userId}` | owner or admin | Private. OK. |
| `users/{userId}/notifications` | owner or admin | Private. OK. |
| `tasks/{taskId}` | any signed-in user | Broad marketplace discovery; exposes task fields to all signed-in users. Necessary for discovery but broad. |
| `jobs/{jobId}` | any signed-in user | Broad; may expose job details beyond participants. Risk. |
| `workers/{workerId}` | any signed-in user | Broad worker profile visibility. |
| `earnings/{id}` | owner or admin | Private. OK. |
| `reviews/{id}` | any signed-in user | Public-to-signed-in review visibility. |
| `offers/{id}` | signed-in + `taskOwnerId==uid` OR admin | Owner/admin only. OK. |
| `chats/{chatId}` | participant only | OK. |
| `chats/{chatId}/messages` | participant only | OK. |
| `admin_logs` | admin only | OK. |
| `reports` | admin only | OK. |

**No permission changes made** because changing tasks/jobs/workers/reviews visibility can break existing client/worker queries; query mapping and staged migration needed first.

## 9. Legacy chat security

- Current rules require `participants` list containing requester for read/create/update; messages require participant and senderId match.
- Legacy chats without participants are denied until migrated by authorized admin process using trustworthy relationships (no guesses). **Fail-closed.**
- Deterministic UID-based chat IDs used by app/service (`ChatIdentityService`/chat service).
- Migration not performed. No production chat data modified.
- Existing emulator/rules tests cover participant constraints (prior suite); no production migration evidence.

## 10. Test fail-point hardening

- `KAAM_TEST_FAIL_POINT` seam in `functions/index.js` is now gated by `process.env.FUNCTIONS_EMULATOR === 'true'`; returns immediately outside emulator. Default off.
- No client-controlled activation path. No request data field controls it.
- Guard test added: `rules_tests/fail_point_guard.test.mjs` (PASS).
- Fault-injection tests remain emulator-only and require explicit env var.

## 11. Staging preparation

**No separate staging Firebase project detected.**

Steps required before staging (manual, not performed):
1. Create separate Firebase project (e.g. `kaam-staging`) in Console; do not reuse production.
2. Register Android/iOS/Web apps; generate staging `google-services` / `firebase_options` config for a staging flavor (do not overwrite production defaults).
3. Configure Auth providers, App Check, Firestore/Storage/Functions for staging.
4. Deploy rules/functions/indexes to staging only after explicit approval.
5. Seed minimal non-production test data; run emulator + staging smoke tests.
6. Verify App Check, token refresh UX, worker approval/reconcile flows, rate limits, and chat flows on real devices.
7. Only then consider production canary with explicit approval.

## 12. Tests (safe local / emulator project `kaam-efa04-rules-test`)

| Command | Result |
|---|---|
| `node --check functions/index.js` | PASS |
| `node --test rules_tests/fail_point_guard.test.mjs` | PASS (1/1) |
| `flutter analyze` | PASS |
| `flutter test` | PASS (15/15) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only firestore "node --test rules_tests/firestore.rules.test.mjs"` | PASS (22/22) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only storage "node --test rules_tests/storage.rules.test.mjs"` | PASS (5/5) |
| `firebase emulators:exec --project kaam-efa04-rules-test --only auth,functions,firestore,storage "node --test rules_tests/functions.integration.test.mjs"` | PASS (39/39) |

Notes: integration suite includes 2.11.2 A-F/I-K and 2.12A rate-limit tests. Fault-injection G/H were previously executed in Phase 2.11.2 (PASS) and not rerun in this phase.

## 13. Remaining blockers

- **High:** No separate staging project configured/verified; no staging deploy/smoke test.
- **High:** App Check not console-enforced/verified on real devices.
- **High:** Legacy worker accounts may need admin review/reconciliation (no auto-approve; no bulk update).
- **High:** Server-side rate limiting is basic (per-user/window) but not full abuse protection (no IP/device quotas, no App Check enforcement dependency, no alerting).
- **Medium:** Broad read permissions for `tasks/jobs/workers/reviews` to all signed-in users.
- **Medium:** Legacy chat migration not executed (legacy denied by rules).
- **Medium:** Token refresh UX is minimal (retry/message), no dedicated approval-state UI; needs staging UX verification.
- **Low:** Admin UI lacks reconcileRequired/error visibility.

## 14. Final decision

**CONDITIONAL GO** — local hardening completed for Phase 2.12A scope (rate limiting, fail-point emulator gating, minimal token-refresh handling, audit/docs/tests). Staging verification remains required.

**NO-GO for production deployment** until separate staging project, App Check console enforcement/real-device verification, legacy worker review rollout, and staged read-permission/chat migration decisions are completed with explicit approval. Do not start Phase 2.12B or Phase 3 automatically.
