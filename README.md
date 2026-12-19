# Fridgely

Fridge inventory tracker: scan your fridge, get nudged before food expires.

- `backend/` — Cloudflare Worker (Hono REST API + hourly cron), D1, R2
- `ios/` — SwiftUI app (onboarding, camera scan, SwiftData cache, actionable notifications; sign-in removed for now)

## Backend

Use Node.js 24.22.3 (as in CI and Devin Cloud) or a supported Node 22 release from 22.19 onward. From a fresh clone or cloud workspace, run these checks without production credentials:

```sh
cd backend
npm ci
npm run typecheck
npm test
npx wrangler deploy --dry-run
```

To run the local API from the same directory:

```sh
cp -n .dev.vars.example .dev.vars   # set a local-only JWT_SECRET
npm run db:migrate:local
npm run dev -- --local              # http://localhost:8787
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

## Cloud and releases

- Devin Cloud: `.devin/environment.yaml` is the repo-specific blueprint for `1hrly/fridgely`. It installs dependencies and initializes local D1. Changes to this copy must also be applied in Devin's environment settings. Never load production credentials into the development snapshot.
- Production: [fridgely-api](https://fridgely-api.1hrly.workers.dev/health) uses D1 `fridgely`, private R2 `fridgely-photos` (7-day object expiry) and an hourly cron. `JWT_SECRET` lives on the Worker. Add the remaining example variables to `secrets.required` and configure them on Cloudflare when implementing the corresponding integrations. The cron does not send messages yet.
- Backend pull requests and pushes to `main` run typechecking, tests and a packaging dry run. Set the **repository Actions secret** `CLOUDFLARE_API_TOKEN` to enable deployment. Scope the token to the Fridgely account with Workers Scripts and D1 edit access. Do not use a Wrangler login token. Without the secret, pushes run checks only.
- After checks pass, backend pushes to `main` and manual **Backend** runs on `main` apply pending remote migrations and deploy. Use backward-compatible migrations: a failed deployment does not undo an applied migration.

## iOS

Use a physical iPhone (iOS 18+, Developer Mode enabled) with Xcode 26+. Select the development team and the connected iPhone in Xcode. To start at onboarding, add `-uiTesting` under Edit Scheme > Run > Arguments. This uses a fresh in-memory store on each launch; disable it to return to your saved data.

Open any screen under `ios/Fridgely/Views` and press Option+Cmd+Return to show its SwiftUI preview. Each onboarding step lives in `Views/Onboarding`; `OnboardingView.swift` controls the order, shared buttons and navigation.

Release uses the deployed API. Debug defaults to `http://localhost:8787`, which refers to the phone itself on a device. Override `API_BASE_URL` with an HTTPS endpoint reachable from the phone when testing network requests.

```sh
cd ios
xcodebuild test -project Fridgely.xcodeproj -scheme Fridgely \
  -destination "platform=iOS,id=${IPHONE_UDID:?Set IPHONE_UDID}" \
  -parallel-testing-enabled NO
```

## TestFlight

The **iOS** workflow builds for a generic iOS device, including compilation of the UI tests. It never starts a simulator or uploads on a push. Run the UI tests on a real phone before distributing.

1. Register `com.fridgely.app` with Push Notifications and Sign in with Apple enabled, and create its App Store Connect app record. Use an Apple Distribution certificate and an App Store provisioning profile for that ID.
2. In GitHub's `testflight` environment (or repository settings), set variables `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID`. Use a team App Store Connect API key with upload permission.
3. Add secrets `ASC_PRIVATE_KEY` (multiline `.p8` contents), `DISTRIBUTION_P12_BASE64` (Base64 of the certificate and private key), `DISTRIBUTION_P12_PASSWORD` and `APP_STORE_PROFILE_BASE64` (Base64 of the `.mobileprovision` file). Keep signing files outside the repo.
4. Select **Actions > iOS > Run workflow**, choose `main` and check **Sign and upload**. Start a new run for each build number. Complete any export compliance questions and tester selection in App Store Connect. This does not submit to the public App Store.
