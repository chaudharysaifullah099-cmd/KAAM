# KAAM Phase 2.12B — Staging Environment Preparation Plan

**Date:** 2026-12-26  
**Project:** `C:\flutter dev\Projects\kaam`  
**Production Firebase project:** `kaam-efa04` (DO NOT deploy/modify)  
**Branch:** `saif-ui` (confirmed)  
**Mode:** Inspection/planning only. No Firebase project created. No deploy. No production config changed. No production data touched.

## 1. Safety confirmation

- Stayed on `saif-ui`. No reset/clean/stash/switch/commit/push.
- No deploy to `kaam-efa04` (or anywhere).
- No production/staging data modified. No migrations.
- No credentials/service-account keys exposed or committed.
- No configuration changes applied. Proposed changes are documented for explicit approval only.

**Initial git status (Phase 2.12B start, observed):**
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
?? docs/PHASE_2_12A_STAGING_READINESS.md
?? rules_tests/fail_point_guard.test.mjs
?? rules_tests/functions.reconcile_fault_injection.test.mjs
```

**Final git status (observed at report completion):**
```text
?? docs/PHASE_2_12B_STAGING_ENVIRONMENT_PLAN.md
```

**Note (important):** During this phase the working tree became clean and `HEAD` is now `396cef4 "Add secuirty rules"` which already contains the previously modified/untracked Phase 2.10–2.12A files (confirmed by `git show --name-only HEAD` and file contents). No reset/clean/stash/commit/push was performed by this agent. The change in git status was observed, not caused by an agent command.

## 2. Production references found (`kaam-efa04` / prod IDs/keys)

| File | Reference | Risk |
|---|---|---|
| `.firebaserc` | `"default": "kaam-efa04"` | **High**: default Firebase CLI project is production. |
| `firebase.json` | `flutter.platforms.*.default.projectId/appId` = `kaam-efa04` / prod app IDs | Medium: config metadata points to prod. |
| `lib/firebase_options.dart` | All platforms use `projectId: 'kaam-efa04'`, prod `appId`, `messagingSenderId`, `apiKey`, `authDomain`, `storageBucket` | **High**: app runtime targets production unless rebuilt with different options. |
| `android/app/google-services.json` | `project_id=kaam-efa04`, project_number `744560311694`, prod mobile SDK app id, API key, oauth clients | **High**: Android build binds to production. |
| `android/google-services.json` | Duplicate prod file at `android/` root | **Medium**: confusing duplicate; source of truth should be clarified. |
| `ios/` / `macos/` | No `GoogleService-Info.plist` found in workspace search | **Gap**: iOS/macOS staging/prod separation not configured in repo files. |
| `functions/index.js` | No hardcoded project ID; uses Admin SDK default credentials/env | OK for code portability; deploy target still controlled by CLI project. |
| `docs/PHASE_2_8_MARKETPLACE_SECURITY.md` | Contains `firebase deploy --only ... --project kaam-efa04` | **High docs hazard**: copy/paste risk. |
| `rules_tests/*` | Use local emulator project ID `kaam-efa04-rules-test` | OK (local emulator only). |
| `windows/flutter/ephemeral/**` plugin examples | Contain other Firebase sample project IDs | Low (not app-owned config; ephemeral). |

**No hardcoded production service-account keys found in app source.** Firebase web/mobile API keys are present in client config files as expected for Firebase client apps (not service-account secrets), but they identify the production project.

## 3. Required Firebase services (staging)

- **Authentication** (Email/Password + Google provider as used by app; admin claims support)
- **Cloud Firestore** (rules + indexes; native mode)
- **Cloud Storage** (rules; profile/verification/task/chat media paths as per storage rules)
- **Cloud Functions** (callables: `acceptOffer`, `submitOffer`, `requestWorkerVerification`, `setWorkerApproval`, `reconcileWorkerApproval`, `submitReview`)
- **App Check** (Play Integrity Android, DeviceCheck/App Attest Apple, reCAPTCHA v3 Web; debug tokens for dev only)
- **Firebase project settings / app registrations** (Android/iOS/Web/macOS/windows as needed)
- **IAM/service accounts** (default Functions/Admin SDK runtime; no manual key files)
- **Budget/quotas/alerts** (recommended)

Indexes required: currently `firestore.indexes.json` is empty (`indexes: [], fieldOverrides: []`). Verify during staging smoke tests; add indexes only when Firestore reports required composite indexes.

## 4. Staging configuration strategy (proposed, NOT applied)

**Goal:** make production selection impossible by accident during staging work.

### Proposed changes (require explicit approval before applying)
1. **`.firebaserc`**: add aliases, keep production explicit but NOT default for staging workflows.
   - Example: `"projects": { "prod": "kaam-efa04", "staging": "<STAGING_PROJECT_ID>" }` and remove/avoid `default` or set default to non-prod placeholder only after team agreement. Prefer no default.
2. **FlutterFire config split**: generate separate `lib/firebase_options_staging.dart` (and optionally `firebase_options_prod.dart`) via FlutterFire CLI for staging project; keep current prod file unchanged until approved.
3. **Runtime selection**: add explicit flavor/`--dart-define=KAAM_ENV=staging|prod` bootstrap to select Firebase options file. Default must be safe (fail closed or prod only in explicit release pipeline) — design to be approved.
4. **Android**: use product flavors (`prod`, `staging`) with separate `android/app/src/prod/google-services.json` and `android/app/src/staging/google-services.json`; remove ambiguous `android/google-services.json` duplicate after confirmation.
5. **iOS/macOS**: add `GoogleService-Info.plist` per flavor/config (staging/prod) using Xcode build configs / Firebase setup; do not overwrite prod.
6. **Functions env**: keep current env vars (`KAAM_RL_*`, `KAAM_TEST_FAIL_POINT`). Ensure `KAAM_TEST_FAIL_POINT` is never set in deployed staging/prod; keep emulator-gated guard in code.
7. **App Check**: staging uses separate App Check registrations/debug tokens; never reuse prod debug tokens.
8. **CI/deploy scripts** (if later added): require explicit `--project staging` and block `prod` unless release-approved command.

**Not applied now** (awaiting explicit approval).

## 5. Deployment safety assessment

**Current risk: HIGH (accidental production deploy possible).**
- `.firebaserc` default is `kaam-efa04`.
- A plain `firebase deploy` (or deploy without `--project`) can target production.
- Docs contain production deploy commands.
- App runtime config is production-bound.

**Required safety controls before any staging deploy:**
- Create/use separate staging project ID (manual).
- Use explicit `firebase use staging` / `--project <STAGING_PROJECT_ID>` for every command.
- Never run `firebase deploy` without `--project`.
- Add shell/CI guard: refuse deploy when project is `kaam-efa04` except an explicitly approved production release checklist.
- Keep production credentials/config unchanged.
- Dry-run with `firebase use` and `firebase projects:list` (read-only) before any deploy; verify active project.
- Deploy only specific targets in staging: `firestore:rules,storage,functions` as needed.

## 6. Manual Firebase Console setup checklist (user action required)

1. Create new Firebase project for staging (name like `kaam-staging`; do **not** use `kaam-efa04`).
2. Enable Authentication; configure Email/Password and Google sign-in; set authorized domains.
3. Create Firestore database (region chosen deliberately; match prod constraints as needed); start locked down.
4. Enable Cloud Storage bucket; start locked down.
5. Enable Cloud Functions (Blaze plan may be required for functions deploy); confirm region.
6. Register staging apps (Android package, iOS bundle, Web) and download staging config files.
7. Configure App Check for staging apps (Play Integrity / DeviceCheck / reCAPTCHA v3); add dev debug tokens in Console only.
8. Set IAM roles minimally for deployer account; do not create downloadable service-account keys unless strictly required and secured.
9. Configure budget alerts/quotas.
10. After config/code split is approved and applied: deploy rules/functions/storage/indexes to staging only with `--project <STAGING_PROJECT_ID>`.
11. Create test users/data in staging only; verify approval/reconcile/rate-limit/app flows.

## 7. Tests performed

- No code/config changes made; no runtime tests required for this planning step.
- Inspection commands used (read-only): `git status/branch`, `rg` for project refs, file reads for firebase configs/functions env.
- No emulators/tests rerun in this phase.

## 8. Files changed

- `docs/PHASE_2_12B_STAGING_ENVIRONMENT_PLAN.md` (new, this report only).

## 9. Final decision

**CONDITIONAL GO** — staging environment preparation is documented; production references identified; safe split strategy proposed.

**NO-GO** for any staging deploy/config mutation until: explicit approval is given for proposed config changes, a separate staging Firebase project is created manually, staging config files are generated/isolated, and deploy guardrails are in place. Production deployment remains NO-GO. Do not start Phase 2.12C or Phase 3.