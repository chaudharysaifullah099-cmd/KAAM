# KAAM Phase 2.1 — Independent Security Review

**Date:** 2026-12-26  
**Reviewer mode:** Independent audit (no code/rules changes, no deploys, no fake production data)  
**Inputs reviewed:**
- `docs/PRODUCTION_BACKEND_AUDIT.md`
- `docs/PHASE_2_SECURITY_IMPLEMENTATION.md`
- `firestore.rules`
- `storage.rules`
- `lib/database/firestore_database_service.dart`
- `lib/client_screens/chat_screen.dart`
- `lib/client_screens/task_offers_screen.dart`
- `rules_tests/firestore.rules.test.mjs`
- `rules_tests/storage.rules.test.mjs`

## GO / NO-GO

**NO-GO for production deployment.**

Passing emulator tests (9 Firestore + 2 Storage) do **not** establish production readiness. Critical authorization/integrity gaps remain (legacy chat access, rule-bypassable business workflows, duplicate-review race, unvalidated notification events, missing negative/concurrency tests).

---

## 1. Verified secure behaviors (evidence-based)

### Firestore (rules + emulator-tested)
- **User profile privacy:** owner can read own `users/{uid}`; other non-admin user denied (`firestore.rules` users read; test passed).
- **User self-protection:** owner cannot self-escalate to admin or change protected fields (`accountStatus`, `isAdmin`, `verificationStatus`) via self-update; allowed profile field update succeeds (rules + test passed).
- **Admin moderation:** admin claim can read/moderate user doc (rules + test passed).
- **Participant chats (when participants exist):** only participants can read chat and messages (rules + test passed).
- **Message sender identity (participant chats):** message create requires `senderId == auth.uid` and membership (rules + test passed).
- **Notification basic identity checks:** create allowed for owner or signed-in sender where `senderId == auth.uid` and `recipientId == target`; unrelated user cannot spoof sender/recipient pair in tested case; recipient can read own notification container (rules + test passed).
- **Review eligibility (rule-level, when data is well-formed):** create requires signed-in author/reviewer match, reviewedUserId != self, jobId present, rating int 1-5, job exists, job worker matches reviewed user, job client/owner matches reviewer, job status `Completed` (rules + tests passed for positive/negative cases).
- **Offers status control:** worker cannot accept own offer; task owner can set accepted status (rules + test passed).
- **Unauthenticated access:** denied for protected user/notification/chat reads (test passed).

### Storage (rules + emulator-tested)
- Profile image upload: owner allowed, other user denied (test passed).
- Verification docs: owner can upload/read; unrelated user cannot read; admin can read (test passed).

### Offer acceptance implementation (code inspection)
- Uses Firestore transaction (`runTransaction`) in `FirestoreDatabaseService.acceptOfferTransaction` (`lib/database/firestore_database_service.dart`).
- Re-reads offer and task docs inside transaction and re-validates ownership/status before writes.
- Uses deterministic job ID `job_{resolvedTaskId}` and checks for existing job inside transaction.
- Uses deterministic notification ID to reduce duplicate notification risk on retry.

---

## 2. Confirmed vulnerabilities / insecure behaviors

### 2.1 Chat security — CRITICAL (legacy fallback is insecure)

**Every rule path permitting access without explicit participants (by design):**
- `canAccessChat(data)` returns `isSignedIn() && (!chatHasParticipants(data) || request.auth.uid in data.participants)` — allows **any signed-in user** when `participants` is missing/invalid (`firestore.rules`).
- `match /chats/{chatId} allow read`: uses `canAccessChat(resource.data)` (legacy no-participants => any signed-in user).
- `match /chats/{chatId} allow create`: allows create if `!chatHasParticipants(request.resource.data)` (no participants required).
- `match /chats/{chatId} allow update`: allows update for legacy chat (`resource has no participants && (!chatHasParticipants(request.resource.data) || request.auth.uid in request.resource.data.participants)`), which also allows any signed-in user to update a legacy chat and potentially stamp arbitrary participants.
- `match /chats/{chatId}/messages/{messageId} allow read`: uses `canAccessChat(get(chatDoc).data)` (legacy chat => any signed-in user can read messages).
- `match /chats/{chatId}/messages/{messageId} allow create`: requires senderId==auth.uid but still allows if chat is legacy-accessible (`canAccessChat(get(chatDoc).data)`), so any signed-in user can inject messages into a legacy no-participants chat.
- `match /chats/{chatId}/{document=**} allow read`: same legacy fallback.

**Code trace confirms legacy chats remain creatable/accessed without participants:**
- `ChatScreen` sends only `chatKey` and message `{from,text}`; no participant IDs (`lib/client_screens/chat_screen.dart`).
- `addChatMessage` writes `senderId` and only sets `participants` when `participants.length > 1` (i.e., only when known IDs were passed). Current chat screen passes none (`lib/database/firestore_database_service.dart`).
- Chat ID is `Uri.encodeComponent(name|subtitle)` (metadata leakage/collision risk) and not UID-based.

**Conclusion:** an authenticated unrelated user can read/write legacy no-participant conversations/messages by targeting the chat doc ID. This is a production blocker.

### 2.2 Offer acceptance — HIGH (transaction exists, but rule-level bypass/integrity gaps remain)

**What is good:**
- Client service method uses a Firestore transaction and rechecks offer/task ownership/status inside transaction.

**Gaps / risks:**
- **No trusted server authority:** acceptance is executed from client app code; business invariants rely on client behavior plus partial rules.
- **Rule-level bypass is possible:** rules allow task owner to update offer status to Accepted/Rejected/Pending (and other allowed updates) and allow task owner to create job docs. A malicious task owner can bypass `acceptOfferTransaction` via direct Firestore writes and create inconsistent state (e.g., accept offer without creating job, create job without rejecting competitors, inconsistent task fields, forged job content within allowed schema).
- **TOCTOU window (limited):** offer/task/competing offers are queried/read before transaction; transaction re-reads selected offer and task docs and each competing offer ref before update. This mitigates stale selected offer/task status, but competing-offer discovery is based on pre-transaction query results (newly created competing offers after query may be missed).
- **Legacy/title fallback ambiguity:** when `taskId` missing, code falls back to title-based task/offer resolution; duplicate titles can cause wrong/ambiguous associations.
- **Concurrency not actually tested:** no emulator test executed for simultaneous accept attempts. Duplicate-job prevention appears likely due to deterministic job ID + tx check, but not verified under concurrency.
- **Client-side manipulation:** cannot bypass Firestore rules, but can bypass intended workflow because rules do not encode the full acceptance invariant.

### 2.3 Notification security — HIGH

- **Sender/recipient checks exist** but are minimal: rules allow cross-user create when `senderId == auth.uid` and `recipientId == target`.
- **Fabricated business events are possible:** any authenticated user can send arbitrary notification payload/type to any other user (spam/phishing/social engineering) if they set their own senderId and target recipientId.
- **No event legitimacy validation:** rules do not verify that sender is related to a task/offer/job/chat or that event type is allowed.
- **Update/delete permissions:** recipient (owner) or admin can update/delete notification items (`notifications/{userId}/items` allow update/delete owner/admin). Sender cannot update/delete after create (good), but recipient can mutate content.
- **Privacy:** reads are restricted to owner/admin (positive).

**Should be server-only (trusted backend/Cloud Functions):**
- Offer accepted/rejected/created notifications
- Job status change notifications
- Review received notifications
- Chat message push/in-app notification fanout (or at least trusted validation)
- Any system/moderation/payment notifications

### 2.4 Reviews — HIGH

**Verified by rules/tests:**
- Completed job required (`job.status == 'Completed'`).
- Reviewer must be job client/owner and reviewed user must be job worker.
- Reviewer identity must match auth UID.
- Rating must be int 1–5.
- Unauthorized unrelated reviewer rejected in tested case.

**Bypasses/gaps:**
- **Duplicate review prevention is NOT enforced in rules.** Service checks for existing review by `jobId` + author before create, but this is race-prone and bypassable by direct Firestore write (two concurrent creates or manual client write).
- **Rules trust job document fields** (`clientId/ownerId/workerId/status`) but do not validate job schema completeness beyond those fields; legacy/inconsistent jobs may be unusable for reviews.
- **No rule-level unique key** (e.g., deterministic review ID `review_{jobId}_{reviewerId}`) to prevent duplicates atomically.
- **Task linkage not enforced** (rules do not require `taskId` to match job's task).

### 2.5 Storage — MEDIUM/HIGH

**Verified:**
- Profile image owner-only write; other user denied.
- Verification docs private to owner/admin read; owner upload allowed.

**Gaps (not tested / not fully enforced):**
- No emulator test for **unauthorized delete/overwrite** (rules allow owner/admin delete; overwrite is write and should be owner-only but not explicitly tested).
- No emulator test for **MIME type enforcement** (e.g., non-image upload to profile_images, disallowed type in verification_docs).
- No emulator test for **size limit** (>10MB).
- No test for unauthenticated access.
- No test for admin delete behavior.
- Rules validate `contentType` and `size` for writes, but `contentType` is client-supplied metadata (better than nothing, not malware-proof).

### 2.6 Other rule/design observations (relevant to production)
- `users` create allowlist includes `verificationStatus` (owner can set initial verificationStatus on create) while updates block it; acceptable only if intended, but should be reviewed carefully.
- `tasks` and `jobs` are readable by any signed-in user (broad data exposure).
- Chat rules do not validate `participants` schema deeply (types/size/contains both UIDs) when present.
- Admin operations are client-SDK + claim based; sensitive actions still need server-side functions (account disable/enable, audit-critical workflows).

---

## 3. Missing tests (not executed / not covered)

### Critical missing negative tests
- Legacy chat **without participants** readable/writable by unrelated authenticated user (should currently demonstrate vulnerability).
- Legacy chat update by unrelated user adding/removing `participants`.
- Message create to legacy chat by unrelated signed-in user.
- Chat create without participants (currently allowed) / migration-target behavior.
- Notification fabrication: authenticated user sends arbitrary `type/title/data` to unrelated recipient (currently allowed).
- Notification update/delete by recipient vs sender vs unrelated user.
- Review duplicate create for same job (same author/jobId) via two writes.
- Review create when job is Completed but reviewer/worker mismatch in edge fields (ownerId vs clientId combinations).
- Review create missing required fields (`jobId`, `reviewerId`, `rating`) rejected (some implied, not explicit).

### Concurrency / integration tests missing
- **Concurrent offer acceptance** (two clients accept different offers for same task simultaneously).
- Same offer accepted twice / retry idempotency.
- Accept offer while task already moved to non-Open.
- Accept offer where competing offer created after pre-query (TOCTOU case).
- End-to-end rules+service flow for `acceptOfferTransaction` (emulator integration, not just rules unit tests).

### Storage missing tests
- Unauthorized delete/overwrite by non-owner.
- Owner overwrite allowed/denied as intended.
- Non-image upload denied for `profile_images`.
- Disallowed MIME type denied for `verification_docs`.
- >10MB upload denied.
- Unauthenticated read/write denied.

### Coverage note
Only the 9 Firestore and 2 Storage tests shown in `rules_tests/*.mjs` are evidenced as executed in Phase 2. No concurrency tests were executed. No live Firebase tests were executed.

---

## 4. Critical production blockers

1. **Legacy chat authorization bypass**: any signed-in user can access/update legacy no-participant chats and read/write messages.
2. **Business workflow bypass via direct writes**: offer acceptance/job/notification consistency not enforced by rules/server function; client can partially mutate state.
3. **Duplicate review prevention not rule-enforced** (race + direct-write bypass).
4. **Notification event fabrication/spam** possible to any recipient by any authenticated user.
5. **No trusted Cloud Functions for sensitive workflows** (accept offer, notifications, review validation/aggregation, admin auth actions).
6. **Insufficient security test coverage** for negative/concurrency scenarios.

---

## 5. Recommended remediation (priority order)

### P0 (before any production deployment)
1. **Chat migration + hard lock-down**
   - Backfill `participants` (UIDs) for all legacy chats where mapping is certain.
   - Change rules to require `chatHasParticipants(request.resource.data)` and `request.auth.uid in participants` on create/update; require membership on read.
   - Remove legacy `canAccessChat` no-participants fallback after migration.
   - Add rules validation: participants is list of 2+ UIDs, contains sender/auth user, no arbitrary join.

2. **Make acceptance server-authoritative**
   - Implement callable Cloud Function `acceptOffer` (Admin SDK transaction).
   - Client only calls function; function validates ownership/task/offer state and writes task/offer/job/notification atomically.
   - Tighten rules to prevent direct client acceptance side effects (or restrict to function-only paths).

3. **Prevent duplicate reviews atomically**
   - Use deterministic review ID (`review_{jobId}_{reviewerId}`) and rule `!exists(...)` / create-only.
   - Keep server-side validation in Function for schema/eligibility.

4. **Restrict notification creation**
   - Move business-event notifications to Cloud Functions (Admin SDK).
   - If client-created notifications remain, limit to narrow self-authored types and strict schema; deny arbitrary cross-user business events.

### P1
5. Add emulator tests for all missing negative/concurrency cases listed above.
6. Add storage negative tests (MIME/size/delete/overwrite/unauthenticated).
7. Migrate title-based IDs to stable IDs everywhere; remove title fallbacks after backfill.
8. Add App Check + monitoring (Crashlytics/Analytics) before production rollout.

### P2
9. Tighten `tasks/jobs` read exposure (least privilege).
10. Add schema allowlists/field-type validation across collections.
11. Add admin callable functions for Auth disable/enable and audited verification/status changes.

## 6. Final decision

**Decision: NO-GO.**

Rationale: core security controls exist in parts, but legacy chat fallback and client-bypassable business invariants leave exploitable production risks. Do not deploy Phase 2 rules as a production-ready final state without P0 remediations and expanded emulator/concurrency testing.