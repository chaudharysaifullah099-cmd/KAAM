# KAAM Phase 2.12B.1 — Staging Configuration Isolation (Implementation Only)

**Date:** 2026-12-26  
**Project:** `C:\flutter dev\Projects\kaam`  
**Branch:** `saif-ui` (confirmed)  
**Production Firebase project:** `kaam-efa04` (unchanged)  
**Staging project:** NOT created (owner must supply real staging project ID/config).  
**Local emulator project ID:** `kaam-efa04-rules-test` (tests only).

## 1. Safety compliance

- Stayed on `saif-ui`. No reset/clean/stash/checkout/branch switch/commit/push.
- No Firebase deploy executed. No Firebase project created.
- No production data modified. No migrations.
- No production Firebase credentials/app IDs changed.
- No secrets/service-account keys printed or committed.
- No Firestore/Storage/Functions security weakened.
- Existing marketplace functionality preserved; only environment-isolation + one bugfix applied.

## 2. Initial / final Git status

**Initial git status (before 2.12B.1 implementation):**
```text
?? docs/PHASE_2_12B_STAGING_ENVIRONMENT_PLAN.md
?? "how --format=fuller --no-patch HEAD"
```
(HEAD was `396cef4 "Add secuirty rules"` containing prior Phase 2.10–2.12A work.)

**Final git status:**
```text
 M android/app/build.gradle.kts
 M lib/database/firestore_database_service.dart
 M lib/firebase_options.dart
 M lib/main.dart
?? android/app/src/prod/
?? android/app/src/staging/
?? docs/PHASE_2_12B_STAGING_ENVIRONMENT_PLAN.md
?? "how --format=fuller --no-patch HEAD"
?? lib/firebase_environment.dart
?? lib/firebase_options_prod.dart
?? lib/firebase_options_staging.dart
?? scripts/
```

Pre-existing untracked `how --format=fuller --no-patch HEAD` preserved.

## 3. Files inspected

- `.firebaserc`, `firebase.json`
- `lib/firebase_options.dart`, `lib/main.dart`
- `android/app/build.gradle.kts`
- `android/app/google-services.json`, `android/google-services.json`
- `functions/index.js`
- `lib/database/firestore_database_service.dart`
- `docs/PHASE_2_12B_STAGING_ENVIRONMENT_PLAN.md`

## 4. Files changed and why

| File | Change | Why |
|---|---|---|
| `lib/firebase_environment.dart` (new) | Central `KAAM_ENV` selector (`prod` default, `staging` explicit). Invalid value fails closed. | Explicit environment selection; no silent fallback. |
| `lib/firebase_options_prod.dart` (new) | Exact copy of existing production Firebase options (`kaam-efa04`). | Preserve production behavior/config as auditable prod source. |
| `lib/firebase_options_staging.dart` (new) | Staging template that **fails closed** (throws) unless real staging config is provided. No fabricated credentials. | Staging must never use production credentials. |
| `lib/firebase_options.dart` (modified) | Keeps `DefaultFirebaseOptions.currentPlatform` API but delegates to `FirebaseEnvironment`; retains backward-compatible prod static accessors. | Production default unchanged; existing imports intact. |
| `lib/main.dart` (modified) | Logs selected env (`debugPrint`) and still initializes with `DefaultFirebaseOptions.currentPlatform`. | Auditable env selection; no startup behavior change for prod default. |
| `android/app/build.gradle.kts` (modified) | Added `env` flavor dimension with `prod` and `staging` product flavors. Staging has suffixes; no fabricated config. | Android config isolation. |
| `android/app/src/prod/google-services.json` (new, copied) | Exact copy of existing production `android/app/google-services.json`. | Prod flavor has explicit production config. Original file kept. |
| `android/app/src/staging/README_REQUIRED_GOOGLE_SERVICES.txt` (new) | Instructions placeholder; no fake JSON/config. | Makes missing staging config explicit; staging build fails without real file. |
| `scripts/firebase_deploy_safe.ps1` (new) | Safe deploy wrapper: requires explicit env/project/targets; blocks staging->prod; blocks prod without explicit confirm; dry-guard by default; prints selection. | Prevent accidental production deploy. |
| `lib/database/firestore_database_service.dart` (modified) | Bugfix: `_auth.currentUser?.getIdToken(true)` -> `FirebaseAuth.instance.currentUser?.getIdToken(true)`. | Fix analyzer error introduced by prior 2.12A change present in HEAD; preserves intended token-refresh behavior. |

## 5. Production compatibility assessment

- **Runtime default:** `KAAM_ENV` defaults to `prod`; `DefaultFirebaseOptions.currentPlatform` resolves to `ProdFirebaseOptions` with identical production values. **Production behavior unchanged when KAAM_ENV is unset/prod.**
- **Android:** Existing `android/app/google-services.json` retained. Prod flavor copy is identical (same SHA-256). No production app IDs/package changed.
- **Functions:** no code changes; Admin SDK still uses default initialization.
- **.firebaserc/firebase.json:** unchanged (no production alias/config removal).
- **Risk:** Android flavor addition changes Gradle project structure; `flutter run` may require `--flavor prod` on some setups. Production config values remain identical.

## 6. Staging architecture

- **Production:** `kaam-efa04` (default). Existing prod Firebase options and Android config.
- **Staging:** separate project ID to be supplied later. Selected only via `--dart-define=KAAM_ENV=staging`.
- **Local emulator tests:** `kaam-efa04-rules-test` only.

**Selection:**
- `KAAM_ENV` unset/`prod` => production options.
- `KAAM_ENV=staging` => staging options; fails closed unless real staging config is provided.
- Any other value => throws `StateError` (fail closed).

## 7. Android flavor setup

- Flavors: `prod` (default intent), `staging` (`applicationIdSuffix=.staging`, `versionNameSuffix=-staging`).
- `android/app/src/prod/google-services.json` = exact copy of existing production config.
- `android/app/src/staging/` contains README only (no fabricated google-services.json).
- Original `android/app/google-services.json` retained for compatibility.
- `android/google-services.json` (root) inspected: byte-identical duplicate of `android/app/google-services.json`; **not deleted** (proof of non-use not established by build execution in this phase).

## 8. Environment selection behavior

| `KAAM_ENV` | Result |
|---|---|
| unset / empty / `prod` | Uses production `kaam-efa04` options (default, unchanged) |
| `staging` | Uses staging options; throws clear error if staging config missing / not generated. **No production fallback.** |
| anything else | Throws clear error (fail closed) |

## 9. Deployment safety controls

- `scripts/firebase_deploy_safe.ps1`:
  - requires `-Env staging|prod`, `-Project`, `-Only`.
  - blocks `Env=staging` when project is `kaam-efa04` or placeholder.
  - blocks `Env=prod` unless project is `kaam-efa04` and `-ConfirmDeploy` passed.
  - staging defaults to dry-guard (prints command, does not deploy without `-ConfirmDeploy`).
  - uses explicit `--project` (no implicit default).
- `.firebaserc` left unchanged to avoid breaking existing production workflows; wrapper is the guardrail.

**Not executed:** no deploy command run.

## 10. Functions configuration

- `functions/index.js` uses `admin.initializeApp()` with default runtime credentials/project; no hardcoded prod/staging project ID.
- Rate limits, callable auth/approval checks, reconciliation barriers, and emulator-gated fail-point (`FUNCTIONS_EMULATOR==='true'`) preserved.

## 11. Missing manual Firebase Console requirements / exact staging values still required

Owner must create/configure a real staging Firebase project and supply:
- Staging Firebase project ID.
- Staging Android app registration + real `google-services.json` (place at `android/app/src/staging/google-services.json`).
- Staging Web/iOS/macOS/Windows Firebase app configs (regenerate `lib/firebase_options_staging.dart` via FlutterFire for staging project).
- Staging Auth providers, Firestore, Storage, Functions, App Check registrations.
- Staging reCAPTCHA/App Check debug tokens (Console-only).
- Real deployer access to staging project.

**Do not use production values for staging.**

## 12. Rollback procedure

- Revert code changes to `lib/main.dart`, `lib/firebase_options.dart`, `android/app/build.gradle.kts` and delete new files (`lib/firebase_environment.dart`, `lib/firebase_options_prod.dart`, `lib/firebase_options_staging.dart`, `android/app/src/prod`, `android/app/src/staging`, `scripts/firebase_deploy_safe.ps1`, this doc) if rollback is approved.
- Do not delete/alter production `android/app/google-services.json` or `.firebaserc`.

## 13. Tests executed / not executed

| Check | Result |
|---|---|
| `node --check functions/index.js` | PASS |
| `flutter analyze` | PASS (after fixing pre-existing-in-HEAD bug in `firestore_database_service.dart`: `_auth` -> `FirebaseAuth.instance`) |
| `flutter test` | PASS (15/15) |
| `powershell -ExecutionPolicy Bypass -File scripts/firebase_deploy_safe.ps1 -Env staging -Project kaam-efa04 -Only firestore:rules` | PASS (blocked as expected: "staging deploy cannot target production project kaam-efa04"; no deploy executed) |
| `powershell -ExecutionPolicy Bypass -File scripts/firebase_deploy_safe.ps1 -Env prod -Project kaam-efa04 -Only firestore:rules` | PASS (blocked as expected: "prod deploy requires -ConfirmDeploy..."; no deploy executed) |

**Not executed (blocked/not safe/not requested):** Firebase deploy; staging project verification; Android flavor Gradle build (`flutter build apk --flavor prod/staging`) not run (would require local Android build environment/time and staging config for staging flavor); iOS/macOS build; emulator rules/functions suites rerun (no rules/functions behavior changed in this phase except bugfix noted; prior 2.12A emulator passes recorded).

## 14. Final decision

**CONDITIONAL GO** for Phase 2.12B.1 implementation (staging config isolation scaffolded; staging fails closed; production default preserved; deploy guard script added).

**NO-GO** for staging deployment/verification and production deployment until: real staging Firebase project exists, real staging configs are supplied/generated, Android staging google-services.json is installed, flavor builds and staging smoke tests pass, and explicit approval is given. No Phase 2.12C/Phase 3 started.
