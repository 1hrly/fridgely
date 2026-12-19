# Fridgely

Fridge inventory tracker: scan your fridge, get nudged before food expires.

- `backend/` — Cloudflare Worker (Hono REST API + hourly cron), D1, R2
- `ios/` — SwiftUI app (onboarding, camera scan, SwiftData cache, actionable notifications; sign-in removed for now)

## Backend

Use Node.js 22.19 or newer (verified with 22.22.0). From a fresh clone or cloud workspace, install the locked dependencies and run these checks without production credentials:

```sh
cd backend
npm ci
npm run typecheck
npm test
npx wrangler deploy --dry-run
```

To run the local API from the same directory:

```sh
cp .dev.vars.example .dev.vars   # fill in secrets
npm run db:migrate:local
npm run dev                      # http://localhost:8787
```

Trigger the cron locally: `curl "http://localhost:8787/cdn-cgi/handler/scheduled"`.

Routes (`501` = stub):

| Route | Status |
| --- | --- |
| `GET /health` | done |
| `POST /auth/apple` | stub |
| `GET /v1/items` | done |
| `POST /v1/items`, `PATCH/DELETE /v1/items/:id`, `POST /v1/items/:id/logs` | stub |
| `POST /v1/scans` | stub |
| `GET /v1/recipes`, `POST /v1/recipes/optimize` | stub |
| `POST /v1/replies` | stub |
| `GET/PATCH /v1/me`, `PUT /v1/me/device` | stub |
| `POST /webhooks/sms` | stub |

`/v1/*` requires `Authorization: Bearer <HS256 session JWT signed with JWT_SECRET, sub = user id>`.

Before the first deploy: set each secret in `wrangler.jsonc` → `secrets.required` with `npx wrangler secret put <NAME>`, set `VISION_MODEL` / `TEXT_MODEL`, and add an R2 lifecycle rule on `fridgely-photos` for photo TTL.

## iOS

Use Run (Cmd+R) for design work. Debug simulator builds create a sample profile only if none exists. To start at onboarding, add `-uiTesting` under Edit Scheme > Run > Arguments. This uses a fresh in-memory store on each launch; disable it to return to your saved data.

Open any screen under `ios/Fridgely/Views` and press Option+Cmd+Return to show its SwiftUI preview. Each onboarding step lives in `Views/Onboarding`; `OnboardingView.swift` controls the order, shared buttons and navigation.

Open `ios/Fridgely.xcodeproj` (Xcode 26+, iOS 18+). Set your development team, and change the bundle ID (`com.fridgely.app`) and the Release `API_BASE_URL` build setting. Debug builds talk to `http://localhost:8787`.

```sh
cd ios
xcodebuild -project Fridgely.xcodeproj -scheme Fridgely -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO build
```
