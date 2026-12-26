# KAAM Phase 2 — Security Foundation Implementation

**Date:** 2026-12-26  
**Project:** `C:\flutter dev\Projects\kaam`  
**Firebase project:** `kaam-efa04`  
**Scope:** Phase 2 only (incremental security hardening). No Phase 3 workflow rewrite. No rules/functions deployed.

## 1. Files created and modified

### Modified
- `firestore.rules` — hardened user/chat/notification/review/offer constraints (incremental; admin protections preserved).
- `firebase.json` — added `storage.rules` reference, Functions config, and emulator config (auth/firestore/storage/ui).
- `lib/database/database_service.dart` — added `addNotificationForUser(...)`, added `acceptOfferTransaction(...)`, added `updateTaskById/deleteTaskById`, extended `addChatMessage(...)` with optional `participantIds`, changed `addReview(...)` to return result.
- `lib/database/firestore_database_service.dart` — implemented the above service changes; chat messages now include `senderId` and set `participants` when known; reviews validated (rating/job/duplicate/ownership) before write; atomic `acceptOfferTransaction` added.
- `lib/client_screens/task_offers_screen.dart` — uses atomic accept transaction; loading/disable/retry-safe UI feedback; worker notification delivered to worker user.
- `lib/client_screens/task_card.dart` — passes stable task IDs for edit/delete/offers/review; passes worker/job IDs to review screen.
- `lib/client_screens/leave_review_screen.dart` — requires worker/job reference, validates rating, submits structured review payload.
- `lib/auth/auth_service.dart` — Web Google sign-in uses Firebase popup flow; mobile flow preserved (earlier fix in this session).

### Created
- `storage.rules` — Storage security rules (profile images vs private verification docs).
- `rules_tests/package.json` — local Firestore/Storage rules test harness (dev-only).
- `rules_tests/firestore.rules.test.mjs` — Firestore emulator rules tests.
- `rules_tests/storage.rules.test.mjs` — Storage emulator rules tests.
- `functions/package.json` — Cloud Functions placeholder project config.
- `functions/index.js` — placeholder (no business logic deployed/implemented).
- `functions/.gitignore`
- `docs/PRODUCTION_BACKEND_AUDIT.md` (Phase 1 audit)
- `docs/PHASE_2_SECURITY_IMPLEMENTATION.md` (this report)

### Not committed/should not be committed
- `rules_tests/node_modules/` (local install; ignored by `node_modules/` gitignore pattern)
- No service account keys / secrets added.

## 2. Security issues fixed (Phase 2)

### Chat security (partial/incremental)
- **Fixed in code:** chat messages now include `senderId` (auth UID) when written.
- **Fixed in code:** chat service now stamps `participants` when participant IDs are known (does not fabricate unknown IDs).
- **Fixed in rules:** message creation requires `senderId == request.auth.uid`.
- **Fixed in rules:** when a chat has `participants`, access is restricted to participants.
- **Legacy compatibility:** chats without `participants` remain accessible to signed-in users (to avoid breaking existing conversations). This is still a known risk until migration.

### User profile security
- **Fixed in rules:** owner self-updates cannot escalate to admin role and cannot change protected fields (`accountStatus`, `isAdmin`, `adminClaimedAt`, `createdByAdmin`, `verifiedBy`, `verificationPrivileges`).
- **Fixed in rules:** owner self-updates restricted to an explicit allowlist (`name,email,role,city,bio,skills,workPreference,language,toggles,updatedAt,createdAt,lastFcmToken,fcmTokens`).
- **Preserved:** admin can still moderate user docs (per existing admin-claim model).
- **Intentional restriction:** owner cannot self-update `verificationStatus` (security hardening; may require admin/server workflow for verification approval).

### Notification security
- **Fixed in rules:** cross-user notification creation allowed only when `senderId == auth.uid` and `recipientId == target user`.
- **Fixed in code:** cross-user notification delivery method added (`addNotificationForUser`) with sender/recipient IDs.
- **Fixed in code:** offer acceptance now notifies worker via target-user notification (not only current user local notification).
- **Remaining risk:** rules validate sender/recipient identity but do not fully validate business-event legitimacy (e.g. arbitrary signed-in user can send a notification-shaped doc to another user). Server-side notification delivery is still recommended.

### Review integrity
- **Fixed in code/service:** review submission requires signed-in user, reviewed worker ID, job ID, rating 1–5, and prevents duplicate review by same author for same job (client-side/service check).
- **Fixed in code/service:** service checks job exists, matches client/worker (when fields present), and is `Completed`.
- **Fixed in rules:** review create requires `authorId == reviewerId == auth.uid`, valid `reviewedUserId`, valid `jobId`, rating int 1–5, job exists, job worker matches reviewed user, job client/owner matches reviewer, job status is `Completed`.
- **Preserved:** reviews immutable (`update: false`), admin can delete.

### Offer acceptance / data integrity (from Phase 2 continuation work)
- **Fixed:** added `acceptOfferTransaction(offerId)` using Firestore transaction, deterministic job ID (`job_{taskId}`), deterministic notification ID, offer/task re-checks, and competing-offer rejection.
- **Fixed:** client UI uses transaction and prevents double taps.

## 3. Rules and authorization changes

### Firestore rules (`firestore.rules`)
- Users: owner self-create/update allowlist + protected-field blocks; admin moderation preserved.
- Chats/messages: participant-restricted when `participants` exist; legacy chats without participants still readable/writable by signed-in users for compatibility; message create requires `senderId == auth.uid`.
- Notifications: owner read/manage; cross-user create only with matching sender/recipient; admin read.
- Reviews: strong create constraints (job existence/completion/ownership/rating). No updates.
- Offers: create constrained to worker; worker cannot accept own offer; task owner can set Accepted/Rejected/Pending without changing identity/title.
- Tasks/jobs/savedJobs/admin/platform_config: prior constraints retained/tightened slightly.

### Storage rules (`storage.rules`) (new)
- `profile_images/{userId}/{fileName}`: signed-in read; owner-only image upload (<10MB); owner/admin delete.
- `verification_docs/{userId}/{fileName}`: owner/admin read; owner upload image/PDF (<10MB); owner/admin delete.
- Default deny for all other paths.

## 4. Legacy data compatibility

- **No existing Firestore data deleted or overwritten automatically.**
- **Chats:** legacy chats without `participants` remain supported (signed-in access fallback in rules). New code adds `senderId` and can add `participants` when known.
- **Tasks/jobs/offers:** title-based fallbacks retained in service/UI where needed; stable ID support added for new task writes and ID-first edit/delete/accept paths.
- **Reviews:** new stricter rules require job linkage and completed status; legacy job docs missing `clientId/workerId/status` in expected shape may not be reviewable until migrated.
- **Notifications:** existing owner-only notifications remain readable; new cross-user notifications require sender/recipient fields.

### Safe migration strategy (recommended, not executed)
1. Backfill chat `participants` for conversations where both UIDs can be reliably determined (from known job/task/offer relationships). Do not guess.
2. Backfill legacy task docs with `taskId` (where unambiguous).
3. Backfill jobs with `clientId/workerId/taskId/offerId/status` (deterministic IDs where possible).
4. Backfill reviews/savedJobs with stable references.
5. After migration verification, remove legacy chat fallback (`allow when no participants`) in a later phase.

## 5. Emulator test results

### Firestore rules tests (emulator) — PASS
Command (executed):  
`firebase emulators:exec --project kaam-efa04-rules-test --only firestore "node --test rules_tests/firestore.rules.test.mjs"`

Result: **9 passed, 0 failed**.

Covered:
- Client can read own profile, not another user's profile
- User cannot self-escalate role/admin or change protected account fields (owner can update allowed profile fields)
- Admin can read/moderate user doc
- Participant chat access restricted to participants
- Message create requires senderId == auth.uid and participant membership
- Notification create allowed only for owner or valid sender->recipient
- Review create requires completed job, matching client/worker, valid rating; rejects invalid cases
- Worker cannot accept own offer; task owner can accept
- Unauthenticated access denied

### Storage rules tests (emulator) — PASS
Command (executed):  
`firebase emulators:exec --project kaam-efa04-rules-test --only storage "node --test rules_tests/storage.rules.test.mjs"`

Result: **2 passed, 0 failed**.

Covered:
- Owner can upload profile image; other user cannot
- Verification docs private to owner/admin only

### Flutter local checks — PASS
- `flutter pub get` — PASS
- `flutter analyze` — PASS
- `flutter test` — PASS (14/14)

## 6. Remaining risks

- **Legacy chats without participants** are still accessible to signed-in users (compatibility fallback). This must be removed after migration.
- **Notification legitimacy** is not fully enforced (sender/recipient identity is checked, but event/business relationship is not server-validated).
- **Reviews** are blocked for legacy jobs missing required linkage/status fields (intentional integrity protection; requires migration/backfill).
- **Chat UI/model still uses name/subtitle IDs** in many places; full participant-aware chat refactor not completed.
- **No Cloud Function business logic yet** (accept offer / notifications / review aggregates should move server-side for production).
- **No App Check enforcement** configured/tested.
- **No FCM server sender**; push delivery not end-to-end.
- **Rules/functions not deployed**; live Firebase behavior not validated.

## 7. Manual Firebase Console configuration required

1. **Deploy rules after review** (Firestore + Storage) using commands below.
2. **Firebase Auth > Google provider**: ensure enabled and authorized domains configured (Web).
3. **Android Google Sign-In**: ensure SHA-1/SHA-256 registered for debug/release keystores; download updated `google-services.json` if changed.
4. **Firebase Storage**: enable Storage bucket for `kaam-efa04` (if not already enabled) before deploying/testing storage rules/uploads.
5. **App Check (when ready):** register Android (Play Integrity/Debug provider for dev) and Web (reCAPTCHA) apps; do not enforce until verified.
6. **Cloud Functions:** configure runtime/service account/params only when implementing; no secrets in source.
7. **FCM:** configure server-side sender (Function/Admin SDK) for real push notifications.

## 8. Exact deployment commands (NOT executed)

Run only after review/backup and correct Firebase project selection:

```bash
# Select project
firebase use kaam-efa04

# Deploy Firestore rules only
firebase deploy --only firestore:rules --project kaam-efa04

# Deploy Storage rules only
firebase deploy --only storage --project kaam-efa04

# Deploy both rules
firebase deploy --only firestore:rules,storage --project kaam-efa04

# (Later, after Functions implemented/reviewed)
firebase deploy --only functions --project kaam-efa04
```

Optional local emulator commands:

```bash
# Firestore rules tests
firebase emulators:exec --project kaam-efa04-rules-test --only firestore "node --test rules_tests/firestore.rules.test.mjs"

# Storage rules tests
firebase emulators:exec --project kaam-efa04-rules-test --only storage "node --test rules_tests/storage.rules.test.mjs"
```

## 9. Testing status (explicit)

- **Locally tested:** `flutter pub get`, `flutter analyze`, `flutter test` (PASS).
- **Emulator tested:** Firestore rules tests (PASS 9/9), Storage rules tests (PASS 2/2).
- **Live Firebase tested:** **No** (no deployed rules, no live Auth/Firestore/Storage/FCM end-to-end run).
- **Not tested:** Cloud Functions runtime, App Check enforcement, real FCM push delivery, Android/Web Google sign-in live flow after console changes, migration scripts for legacy chat/task/job data.

**Phase 2 audited/implemented incrementally. Do not start Phase 3 until this phase is reviewed.**