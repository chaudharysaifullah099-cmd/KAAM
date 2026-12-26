# KAAM Production Backend Audit (Phase 1)

**Date:** 2026-12-26  
**Project:** `C:\flutter dev\Projects\kaam`  
**Firebase project:** `kaam-efa04` (`com.example.kaam`)  
**Scope:** Audit only (no broad rewrite, no rule/function deployment, no fake data, no secrets exposed)

## 1. Current architecture

### Stack
- **Client:** Flutter (Dart, `sdk ^3.10.1`), Material UI, local in-memory state (`AppState`/`sample_data`) mixed with Firestore.
- **Auth:** Firebase Auth (`firebase_auth`) + Google Sign-In (`google_sign_in` 7.2.0). Web uses Firebase `signInWithPopup`; mobile uses `google_sign_in` ID token flow.
- **Database:** Cloud Firestore (primary). No MongoDB/Node API for app functionality.
- **Backend/admin tooling:** `backend/provision_admin.js` (Node Admin SDK, modular v14) for single-admin claim provisioning.
- **Notifications:** FCM client integration (`firebase_messaging`) for token capture + foreground message -> in-app notification. No server-side push sender.
- **Missing integrations:** no Firebase Storage, App Check, Crashlytics, Analytics, Google Maps, or payment gateway SDK.

### App structure (inspected)
- `lib/auth/` auth service/session/router
- `lib/database/` `DatabaseService` abstraction + `FirestoreDatabaseService`
- `lib/client_screens/`, `lib/worker_screens/`, `lib/admin/`, `lib/profile_screens/`, `lib/authentication_screen/`, `lib/notifications/`, `lib/state/`, `lib/theme/`, `lib/widgets/`
- `firestore.rules`, `firestore.indexes.json` (empty), `firebase.json` (Firestore only), `backend/`

### Runtime/data flow (current)
- Firebase initialized once in `main.dart`; auth/DB/FCM initialized at startup.
- `FirestoreDatabaseService` loads shared collections (`tasks`, `jobs`, `workers`, `reviews`, `chats`) and user profile/notifications after auth.
- UI mostly reads/writes in-memory lists (`myTasks`, `openTasks`, `myJobs`, `workerList`, `appState`) and also calls Firestore service methods.
- Many operations are title-based; some recent paths now support stable IDs (`taskId`/`docId`, offer `id`, transactional accept creates deterministic `job_{taskId}`).

## 2. Existing features and implementation status

| Area | Feature | Status | Evidence / notes |
|---|---|---|---|
| Auth | Email/password sign up/sign in | Implemented (code) | `FirebaseAuthService` create/sign-in + error mapping |
| Auth | Password reset | Implemented (code) | `sendPasswordResetEmail` + reset screen |
| Auth | Google sign-in (Android/mobile) | Implemented (code), config-sensitive | `google_sign_in` v7 flow; requires Firebase/Google OAuth + SHA config |
| Auth | Google sign-in (Web) | Implemented (code), console-sensitive | Uses Firebase popup flow on web; needs provider/authorized domains |
| Auth | Session persistence | Implemented (Firebase default) | FirebaseAuth current user + authStateChanges |
| Auth | Role selection | Implemented | `SelectRoleScreen` + `UserSession` (local role state) |
| Auth | Admin authorization | Partial but real | Trusted by Firebase custom claim `admin==true`; Firestore rules use claim; client also checks claim |
| Profile | Client profile read/update | Partial | Local + Firestore `users/{uid}` save/sync; no image upload (no Storage) |
| Profile | Worker profile/service info | Partial | Writes `workers/{uid}` + user profile fields; verification is user-writable status field in code |
| Tasks (Client) | Create task | Partial | Creates Firestore task docs (new stable `taskId` dual-doc pattern) + local list |
| Tasks (Client) | My tasks/read/filter | Partial | Loads from Firestore into local list; UI filters local state |
| Tasks (Client) | Edit/delete | Partial | ID-first with title fallback in UI/service; still title-based in places |
| Offers | Worker submit offer | Partial | `SendOfferScreen` returns data; `addOffer` exists; flow is still simple/title/taskOwnerId based |
| Offers | Client view offers | Partial | `getOffersForTask` by owner + title filter |
| Offers | Accept offer | Improved, partial | `acceptOfferTransaction(offerId)` added (transaction, deterministic job/notification IDs); UI uses it |
| Jobs | Client/worker jobs view | Partial | Jobs loaded from Firestore; local sample structures still used in UI |
| Jobs | Completion/status transitions | Partial/incomplete | No robust server-enforced lifecycle; status updates mostly client-driven |
| Chat | 1:1 messaging UI | Partial | Real-time local list not Firestore-streamed; messages saved to Firestore `chats/{encodedKey}/messages` |
| Chat | Membership/identity | Incomplete/insecure (legacy compat) | No participant IDs in code; key is name/subtitle; rules allow legacy chats for signed-in users |
| Notifications | In-app notifications | Partial | Stored in `notifications/{uid}/items`; local+Firestore mix |
| Notifications | Cross-user delivery | Partial | Implemented for offer acceptance; not consistently used for all events |
| Notifications | FCM push | Partial | Token saved to user doc; no backend sender/Cloud Function; foreground handler only |
| Reviews | Leave review | Partial | Client can submit; no verified completed-job/duplicate enforcement in backend |
| Saved items | Save/remove/list | Partial | Saved jobs collection exists; ownership checks in rules/service basic |
| Admin | Dashboard/stats | Partial | Reads collections directly from client; admin claim + rules guard |
| Admin | User moderation/verification | Partial | Can set account/verification status; no Cloud Function/Auth disable integration |
| Admin | Task/job/review moderation | Partial | Delete/list flows exist; audit logs written |
| Admin | Single-admin safeguard | Implemented (provisioning) | `backend/provision_admin.js` transaction + claim checks; Firestore rules block admin self-escalation |
| Worker verification | Submit verification | UI/local/field status | No Storage evidence upload pipeline; status stored in user doc |
| Earnings/payments | Earnings records | Partial local/backend mix | `earnings` collection supported; no real payment processing |
| Payments | Client payments screen | UI summary only | No gateway/transaction verification |

## 3. Missing and incomplete functionality

### High-priority gaps
- **Stable ID migration incomplete** across app (tasks partly done; offers/jobs/chats/reviews/saved still mixed title-based).
- **Offer acceptance** is improved but still not fully end-to-end robust (legacy task compatibility, UI local-state reconciliation, no emulator concurrency tests).
- **Chat backend** lacks proper conversation model (`participants`, stable chatId, message sender/timestamps/read state enforcement in code).
- **Cross-user notifications** not implemented for all required events (new offer, message, job status changes, review, etc.).
- **Reviews integrity** missing: no completed-job eligibility check, no duplicate-per-job constraint, no stable job/worker linkage enforcement.
- **Job lifecycle** incomplete/inconsistent (no authoritative state machine, worker completion/client confirmation flow not fully enforced).
- **Worker offer submission flow** still returns data from screen (`SendOfferScreen`) without a complete audited end-to-end Firestore submission/ownership check in UI path.
- **Profile image upload** absent (no Firebase Storage integration/rules).

### Functional/UX backend gaps
- Inconsistent loading/error/empty/refresh states across all client/worker/admin screens.
- Pagination/limits missing for many Firestore reads (`get()` loads whole collections in places).
- Search/discovery mostly local/sample-data driven.
- Notifications unread count/read-all/delete behavior not fully implemented end-to-end.
- Saved items do not fully handle deleted original entities/references.

## 4. Security vulnerabilities and severity

| Severity | Finding | Details |
|---|---|---|
| Critical | Chat access is not properly restricted for legacy chats | `firestore.rules` allows signed-in access when chat has no `participants` (backward compat). Chat code also stores no participants; chat IDs are name/subtitle based. Unauthorized signed-in users may access legacy chat docs/messages. |
| Critical | Client-side trust for sensitive workflows | Role/admin UI state and some business logic are client-controlled/local-state influenced. Rules help, but critical workflows (acceptance side effects, notifications, moderation semantics) need tighter server-side enforcement/Cloud Functions for production. |
| High | User profile self-update is overly permissive | Rules block some protected fields (`accountStatus`, `isAdmin` etc.) but still allow owners to update many fields including `verificationStatus` and arbitrary profile keys; no strict schema/allowlist. |
| High | Reviews lack integrity constraints | Rules require `authorId` and different `reviewedUserId`, but do not enforce job existence/completion, one-review-per-job, rating range, or reviewer eligibility. |
| High | Notification creation trust model is weak | Any signed-in user can create notification for another user if `senderId/recipientId` match; no validation of relationship/event legitimacy (spam/abuse possible). |
| High | Offer acceptance race/consistency risk remains in legacy paths | New transaction exists, but not all flows use stable IDs; legacy title-based offers/tasks/jobs still exist and can create ambiguity/duplicates. |
| High | Admin operations from client SDK | Admin dashboard/service uses client Firestore access under admin claim. Acceptable only with strict rules; sensitive actions (disable Auth user, audit integrity, privileged workflows) should be server-side. |
| Medium | Broad read rules | `tasks` and `jobs` are readable by any signed-in user (`allow read: if isSignedIn()`), which may expose data beyond intended audience. |
| Medium | FCM token handling | Tokens stored in user doc (`fcmTokens` array) without dedicated subcollection/rules for token lifecycle; no server cleanup/sender. |
| Medium | Missing Storage/App Check rules/integration | No `storage.rules`; no App Check; upload abuse and API abuse protections are limited. |
| Medium | No Firestore indexes file entries | `firestore.indexes.json` is empty; future query changes may fail in production. |
| Low | Title-based IDs / PII in chat key | Chat key uses names/subtitle; leaks metadata in ID and causes collisions. |
| Low | Local sample data still present in production code paths | Can confuse real-data behavior and testing; not a direct exploit but a reliability risk. |

## 5. External API integrations required or optional

| Integration | Required? | Status | Notes |
|---|---|---:|---|
| Firebase Auth | Required | Present | Email/password + Google configured in code |
| Cloud Firestore | Required | Present | Primary backend |
| Firebase Cloud Messaging | Required for push notifications | Partial | Client token/foreground only; server sender missing |
| Firebase Storage | Required for profile/verification images | Missing | No SDK/rules/upload flows |
| Firebase App Check | Strongly recommended | Missing | Abuse protection for Firestore/Auth/Storage/Functions |
| Crashlytics | Strongly recommended | Missing | No crash reporting |
| Analytics | Optional/recommended | Missing | No event tracking |
| Google Maps / Places | Optional (only if location features need it) | Missing | No SDK; current location fields are plain text |
| Payment gateway (Stripe/Paymob/etc.) | Required only for real payments | Missing | Current payments are summaries only; do not fake |
| Cloud Functions (Firebase) | Strongly recommended/required for production workflows | Missing | Needed for privileged automation/consistency |

## 6. Database schema and migration concerns

### Collections observed in code/rules
- `users/{uid}`
- `notifications/{uid}/items/{notificationId}`
- `tasks/{taskId}` (legacy random IDs also exist)
- `jobs/{jobId}` (legacy random IDs also exist)
- `offers/{offerId}`
- `workers/{workerId}`
- `earnings/{earningId}`
- `reviews/{reviewId}`
- `chats/{chatId}/messages/{messageId}`
- `savedJobs/{savedId}`
- `admin_logs/{logId}`
- `platform_config/{docId}`

### Schema/migration concerns
- **Dual task-doc pattern:** new tasks create client/open docs (`{taskId}` and `{taskId}_open`) with duplicated data. Legacy tasks may not have `taskId` field. This complicates queries and consistency.
- **Title-based relationships:** jobs/offers/chats/reviews/saved items still reference titles/names in many paths.
- **Missing stable references:** reviews do not reliably reference `jobId/taskId/offerId`; chats do not store participant UIDs.
- **Ownership fields inconsistent:** jobs use `ownerId` (client) and now may include `clientId/workerId`, but older docs may not.
- **No schema versioning/migration metadata.**
- **Potential duplicates:** title-based add/update/delete and non-transactional flows can create duplicate jobs/offers/notifications.
- **Indexes empty:** no explicit index management.
- **No Storage schema/rules** for uploads.

### Migration recommendations (no automatic destructive migration)
- Backfill `taskId` on legacy task docs (where uniquely mappable).
- Add `taskId` to offers/jobs/reviews/saved items and migrate by safe mapping.
- Introduce stable `chatId` + `participants[]` and migrate legacy chats only when mapping is certain.
- Add deterministic IDs for unique relationships (e.g. one accepted job per task, one review per job).
- Keep legacy read fallback until migration verified; report ambiguous records for manual review.

## 7. Recommended Cloud Functions (production)

1. **`onOfferCreated`**: validate task/worker ownership, create notification for task owner, prevent duplicates/spam.
2. **`acceptOffer` (callable/HTTP, admin-validated)**: authoritative atomic acceptance (task/offer/job/notifications/audit) with server timestamps and idempotency key.
3. **`onJobStatusChanged`**: enforce valid transitions and notify both parties.
4. **`onChatMessageCreated`**: validate membership, update chat metadata/unread counters, send FCM to recipient.
5. **`onReviewCreated`**: validate completed job eligibility, enforce one review per job, update worker rating aggregates transactionally.
6. **`setUserAccountStatus` (admin-only callable)**: update Firestore status + disable/enable Firebase Auth user + audit log.
7. **`setWorkerVerification` (admin-only callable)**: verify worker with audit trail and protected fields.
8. **`cleanupOrphanedRefs` (scheduled/admin tool)**: detect orphaned offers/jobs/saved refs/chats after deletions.
9. **`sendPushNotification`**: trusted FCM sender using stored tokens.
10. **`migrateLegacyIds` (admin-only, dry-run + apply)**: controlled backfill for task/offer/job/chat/review IDs.

## 8. Testing gaps

### Existing automated tests (inspected/executed)
- `test/app_flow_test.dart` (widget flow)
- `test/widget_test.dart` (widget flow)
- `test/repro_test.dart` (validation regression)
- `test/fake_auth_service.dart` (fake auth support)

**Current status (executed in this audit):**
- `flutter analyze`: PASS (no issues)
- `flutter test`: PASS (14 tests, all passed)

### Gaps / untested real workflows
- No Firestore emulator tests.
- No Firestore rules tests.
- No tests for offer acceptance transaction/concurrency/double-accept.
- No tests for cross-user notification permissions.
- No tests for chat membership restrictions.
- No tests for review eligibility/duplicate prevention.
- No tests for admin claim enforcement against Firestore rules.
- No real Firebase Auth/Google Sign-In end-to-end tests on Android/Web device.
- No FCM delivery tests (server -> device).
- No Storage upload/security tests (Storage not implemented).
- No integration tests for task lifecycle across client/worker/admin roles.
- No build verification run in this audit for Android debug/web release (previous sessions ran some builds; not re-run now).

## 9. Production deployment blockers

1. **Security rules not production-safe for chats/notifications/reviews/profile writes** (legacy chat access, weak validation).
2. **No Cloud Functions for critical workflows** (atomic acceptance authority, notifications, review integrity, admin Auth disable/enable).
3. **No Storage rules/implementation** for required media/verification flows.
4. **No App Check / Crashlytics / Analytics / monitoring**.
5. **FCM incomplete** (no trusted server sender, no end-to-end push validation).
6. **Data model migration incomplete** (title-based links, dual task docs, missing stable IDs in many entities).
7. **No emulator/rules/integration test coverage** for real Firebase behavior.
8. **Firestore indexes empty** and query/index readiness unverified.
9. **Payments not real** (summary only; external provider + secure backend required before any payment claims).
10. **Rules changed locally but not deployed/reviewed in Firebase Console**.

## 10. Ordered implementation plan with acceptance criteria

### Phase 1 — Audit (this phase)
- **Work:** inspect code/rules/config/tests; produce audit.
- **Acceptance:** `docs/PRODUCTION_BACKEND_AUDIT.md` created with architecture, gaps, risks, integrations, migration plan, blockers, ordered phases.

### Phase 2 — Data model stabilization (IDs & relationships)
- **Work:** complete stable IDs for task/offer/job/review/chat/saved references; add compatibility adapters; migration dry-run report.
- **Acceptance:** new records use stable IDs only; legacy records readable; no title-only critical path for accept/edit/delete/review/chat; ambiguous legacy records reported.

### Phase 3 — Firestore rules hardening
- **Work:** tighten users/tasks/jobs/offers/reviews/chats/notifications rules; participant checks; field allowlists; owner/role checks.
- **Acceptance:** emulator rules tests pass for allowed/denied cases (owner/non-owner/admin, chat membership, offer acceptance constraints, protected fields).

### Phase 4 — Atomic workflows & Cloud Functions
- **Work:** move critical workflows to callable Functions (accept offer, notifications, review validation, admin status actions).
- **Acceptance:** concurrency tests show single accepted offer/job per task; duplicate review prevented; admin disable/enable reflected in Auth + Firestore audit log.

### Phase 5 — Chat & notifications completion
- **Work:** participant-based chats, unread counts, message metadata, FCM sender, notification event coverage.
- **Acceptance:** only participants can read/write chats; users receive correct in-app/push notifications for defined events; no duplicate notifications on retry.

### Phase 6 — Worker/client feature completion
- **Work:** complete profile image/verification evidence (Storage), job lifecycle, earnings consistency, saved items cleanup, UI loading/error/empty/refresh states.
- **Acceptance:** end-to-end manual/emulator scenarios pass for client and worker role flows; no broken buttons; no orphaned references.

### Phase 7 — Admin hardening & observability
- **Work:** admin-only server actions, audit completeness, dashboard pagination/metrics, App Check/Crashlytics/Analytics.
- **Acceptance:** admin actions audited; unauthorized admin actions denied; crashes/analytics visible in Firebase; App Check enforced where supported.

### Phase 8 — Release readiness
- **Work:** indexes/rules/functions deployment checklist, backup/rollback plan, staging smoke tests, Android/Web release builds.
- **Acceptance:** all critical tests pass; staging sign-off for auth/roles/tasks/offers/jobs/chat/notifications/admin; no production blockers remain.

## Evidence collected in this audit
- Inspected code/config/rules: `lib/*` key modules, `firestore.rules`, `firestore.indexes.json`, `firebase.json`, `pubspec.yaml`, `web/index.html`, `android/app/google-services.json`, `backend/provision_admin.js`, `test/*`.
- Executed: `flutter analyze` (PASS), `flutter test` (PASS, 14 tests).
- Not executed: emulator rules tests, live Firebase flows, FCM server push, Storage/App Check/Crashlytics/Analytics validation.
