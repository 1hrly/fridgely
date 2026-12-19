# Fridgely

Read [instructions.md](instructions.md) before starting work. Update it in the same task whenever the owner sets a new guideline or a lasting project decision, feature rule or workflow changes.

Monorepo: `backend/` (Cloudflare Worker, Hono, D1, R2, hourly cron) and `ios/` (SwiftUI, SwiftData).

## Backend (`cd backend`)
- Verify: `npm run typecheck && npm test` (typecheck regenerates `worker-configuration.d.ts` via `wrangler types`; never hand-edit it)
- Packaging check: `npx wrangler deploy --dry-run`
- Tests run in workerd via `@cloudflare/vitest-plugin`; D1 migrations in `migrations/` are applied by `test/apply-migrations.ts`
- Schema changes: add a new numbered file in `migrations/`, never edit applied ones
- Dependencies are pinned exactly; unimplemented routes return 501 via `notImplemented()`

## iOS (`cd ios`)
- Verify directly on the owner's live physical iPhone only using the cloud preview and diagnostics in instructions.md. Never require local Xcode. Optional XCTest reference command: `xcodebuild test -project Fridgely.xcodeproj -scheme Fridgely -destination "platform=iOS,id=${IPHONE_UDID:?Set IPHONE_UDID}" -parallel-testing-enabled NO` (prefix `TEST_RUNNER_SCREENSHOT_DIR=/some/dir` to save screenshots; the `-uiTesting` launch argument uses an in-memory store). Do not launch a simulator. GitHub Actions compiles with `generic/platform=iOS` without running the UI tests.
- The project uses a file-system-synchronized group: files added under `ios/Fridgely/` are picked up automatically, no pbxproj edits
- Swift 6 mode with default MainActor isolation; mark non-UI types `nonisolated`
- `Info.plist` and `Fridgely.entitlements` live in `ios/`, outside the synchronized folder, on purpose
