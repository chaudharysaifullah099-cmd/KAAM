# KAAM Worker Approval Backend (Cloudflare Workers Free)

This backend replaces the Blaze-dependent Firebase callable workflow for **worker verification and approval** with a secure Cloudflare Worker that uses:
- Firebase ID token verification (JWKS, signature/issuer/audience/expiry)
- Google service-account OAuth2 access token (Web Crypto RS256 JWT bearer grant)
- Firebase Auth Admin REST (`accounts:lookup`, `accounts:update`) for custom claims
- Firestore REST API transactions/commits for state + audit writes

It is designed for Cloudflare Workers Free (no Firebase Admin Node SDK).

## Endpoints

- `GET /health` - health check (no auth)
- `POST /v1/worker/request-verification` - worker requests verification (Firebase ID token required)
- `POST /v1/admin/worker-approval` - admin approve/reject/reset (Firebase ID token + admin claim required)
- `POST /v1/admin/reconcile-worker-approval` - admin reconciliation (Firebase ID token + admin claim required)
- `POST /v1/worker/submit-offer` - approved worker submits offer (Firebase ID token required; server-side approval checks)

## Security model

- Every protected endpoint verifies Firebase ID token signature, issuer, audience, expiry.
- Admin actions require verified `admin == true` custom claim.
- Worker/admin identity is taken from verified token `sub` (never client-supplied UID for actor).
- Service account credentials are stored only as Cloudflare Worker secrets.
- Firestore/Auth updates preserve reconciliation barrier (`workerApprovalReconcileRequired`) and fail closed.
- CORS allows only configured origins (and non-browser clients with no `Origin` header still must authenticate).

## Required Cloudflare secrets / vars

Set as Wrangler secrets (recommended):
- `GOOGLE_SERVICE_ACCOUNT_JSON` - **secret**. Full Firebase/Google service account JSON (string). Keep private.
- `FIREBASE_PROJECT_ID` - project id (`kaam-efa04` for production). Can be secret or plain var.

Optional plain var:
- `ALLOWED_ORIGINS` - comma-separated allowed browser origins for the real KAAM web origins.
  Example: `https://kaam.example.com,https://app.kaam.example.com`

## Safe secret setup (do NOT paste secrets into chat / do NOT commit)

1. Create/select a Google service account with least privilege for this backend:
   - Firebase Auth Admin / Identity Toolkit admin (to read users and set custom claims)
   - Cloud Datastore User / Firestore access (to read/write Firestore documents)
2. Download the service account JSON key locally to a secure path (do not commit).
3. Store it as a Cloudflare secret from your local terminal:

```powershell
cd cloudflare/worker-approval
npx wrangler login
npx wrangler secret put FIREBASE_PROJECT_ID
# enter: kaam-efa04

npx wrangler secret put GOOGLE_SERVICE_ACCOUNT_JSON
# paste the JSON content from your local secure file when prompted, then remove local temp copies if needed
```

Alternative (safer than manual paste): use shell redirection from a local file on a trusted machine:

```powershell
cd cloudflare/worker-approval
Get-Content -Raw C:\secure\kaam-service-account.json | npx wrangler secret put GOOGLE_SERVICE_ACCOUNT_JSON
```

**Never** commit the JSON file, `.env` secrets, or paste private keys into ChatGPT/issues.

## Local dev

```powershell
cd cloudflare/worker-approval
npm install
# create .dev.vars locally (DO NOT COMMIT) with FIREBASE_PROJECT_ID and GOOGLE_SERVICE_ACCOUNT_JSON
npx wrangler dev
```

Example `.dev.vars` (local only, gitignored by you / do not commit):
```text
FIREBASE_PROJECT_ID=kaam-efa04-rules-test
ALLOWED_ORIGINS=http://localhost:3000,http://localhost:5000
GOOGLE_SERVICE_ACCOUNT_JSON={"type":"service_account",...}
```

## Deploy

```powershell
cd cloudflare/worker-approval
npm install
npx wrangler deploy
```

After deploy, Wrangler prints the Worker URL (for `workers.dev`, e.g. `https://kaam-worker-approval.<subdomain>.workers.dev`).

## Flutter configuration (no secrets in app)

The Flutter app uses the backend only when `KAAM_WORKER_APPROVAL_API_BASE_URL` is configured:

```powershell
flutter run --dart-define=KAAM_WORKER_APPROVAL_API_BASE_URL=https://kaam-worker-approval.<subdomain>.workers.dev
flutter build apk --flavor prod --release --dart-define=KAAM_WORKER_APPROVAL_API_BASE_URL=https://kaam-worker-approval.<subdomain>.workers.dev
```

When not configured, the app keeps the existing Firebase callable path (useful for local emulator/dev).

## Health check

```powershell
curl https://kaam-worker-approval.<subdomain>.workers.dev/health
```

Expected JSON includes `"ok":true`.

## Manual smoke test (after deploy, test project first)

Use a Firebase ID token from a test user (do not paste tokens into chat). Example:

```powershell
$token = "<FIREBASE_ID_TOKEN_FROM_TEST_SESSION>"
curl -X POST "https://<worker-url>/v1/worker/request-verification" `
  -H "Authorization: Bearer $token" `
  -H "Content-Type: application/json" `
  -d "{}"
```

Admin actions require an admin user's ID token:
```powershell
curl -X POST "https://<worker-url>/v1/admin/worker-approval" `
  -H "Authorization: Bearer $ADMIN_ID_TOKEN" `
  -H "Content-Type: application/json" `
  -d '{"targetUserId":"<workerUid>","action":"approve","reason":"Verified"}'
```

## Rollback

- **Fast rollback (app side):** rebuild/redeploy Flutter without `KAAM_WORKER_APPROVAL_API_BASE_URL` to return to callable path (only works where callables are available).
- **Worker rollback:** redeploy previous known-good worker version from git:
  ```powershell
  git checkout <known-good-commit> -- cloudflare/worker-approval
  cd cloudflare/worker-approval
  npx wrangler deploy
  ```
- **Disable endpoint quickly:** remove route/custom domain or deploy a temporary "maintenance" worker returning 503 (do not expose secrets).
- **Auth/claims safety:** if a claim update is inconsistent, keep `workerApprovalReconcileRequired=true` (backend already does this) and run admin reconcile endpoint.

## Limitations / notes

- Cloudflare Free has 10ms CPU/request. This backend uses minimal crypto + REST calls; it should fit typical approval traffic, but load/perf must be verified in live environment.
- `submit-offer` is implemented to support the approval/authorization workflow; `accept-offer` remains on the existing Firebase callable path unless migrated.
- Do not deploy to production Firebase / do not modify production data during setup.
