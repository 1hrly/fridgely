# Fridgely

A native kitchen assistant for tracking groceries, planning meals, cooking and shopping together.

Agents: start with [instructions.md](instructions.md) for shared guidelines and the physical iPhone workflow.

See [App Review](APP_REVIEW.md) for the design companion, reviewer walkthrough, data disclosures and outstanding release checks.

- `backend/` — Cloudflare Worker (Hono REST API + hourly cron), D1, R2
- `ios/` — SwiftUI app and WidgetKit extension (local inventory and reminders, optional Sign in with Apple for AI and household sharing)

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
cp -n .dev.vars.example .dev.vars   # set a local-only JWT_SECRET and MISTRAL_API_KEY
npm run db:migrate:local
npm run dev -- --local              # http://localhost:8787
```

Trigger the cron locally: `curl "http://localhost:8787/cdn-cgi/handler/scheduled"`.

Routes (`501` = stub):

| Route | Status |
| --- | --- |
| `GET /health` | done |
| `GET /privacy`, `GET/POST /support` | public policy and contact form |
| `POST /auth/preview` | Legacy assistant sessions for older previews |
| `POST /guest/tour` | Both builds request short DeepSeek Flash reactions via Mistral for fixed option groups with permission for this tour only. Uses guest limits. No selected answers are sent. |
| `POST /guest/{assistant,scans,recipes/optimize,reports}` | Rate-limited preview access |
| `POST /auth/apple` | Apple identity token to assistant session by default, `inventory`, `household` with `terms: 1`, or a five-minute `delete` session |
| `GET`, `POST /v1/household` | shared list, invites, claims, shopping status, reports and blocking; household session only |
| `POST /v1/reports` | report a generated result; assistant session only |
| `DELETE /v1/me` | purge the verified account and invalidate sessions; deletion session only |
| `GET /v1/items` | active batches with effective dates, printed labels and zones |
| `POST /v1/events/batch` | atomically apply 1-40 stock events; identical retries are safe, stale writes return 409 |
| `GET /v1/events?after=0` | authenticated ledger page with `owner`, `events`, `cursor` and `more` |
| `POST /v1/items`, `PATCH/DELETE /v1/items/:id`, `POST /v1/items/:id/logs` | stub |
| `POST /v1/assistant`, `POST /v1/scans` | Mistral text, fridge imports and plate estimates; edits apply on the phone |
| `POST /v1/recipes/optimize` | Mistral meal ideas for the submitted local date and inventory |
| `GET /v1/recipes` | meal ideas from the caller's active D1 inventory (full session only) |
| `POST /v1/replies` | stub |
| `GET/PATCH /v1/me`, `PUT /v1/me/device` | stub |
| `POST /webhooks/sms` | stub |

`/v1/*` requires `Authorization: Bearer <HS256 session JWT signed with JWT_SECRET, sub = user id>`.

## Ask Fridgely

Tap the bottom-right **Ask** mascot and type a message. Try "What should I use first?" followed by "How would that fit my goal?" The upper-left Help button opens the separate offline guide. Opening chat doesn't send anything. The first send asks for AI consent and, in the full app, Sign in with Apple if needed. **Not Now** returns to local use. Revoke in **Profile > Turn off AI processing**.

Chat answers general questions and follows topic changes. For regular requests, both builds send the current message, local date, groceries, reply style, age and gender if supplied, check-in and reminder settings, kitchen preferences and up to six recent exchanges to Mistral via the Worker. The app refreshes the snapshot on every send. For recognized short greetings and declines the Worker omits the snapshot and requests text only. Use Chat options to start, switch or delete conversations. Chats and drafts stay on this iPhone with your profile until deleted. Reopening a chat restores its messages. Pending changes expire when the sheet closes. Deleting a chat leaves applied changes in place. The greeting uses the saved first name locally. **Search fridge** looks up chat-visible groceries on the phone. Chat uses the Balanced default. Bubbles fit the message and wrap long replies. Ask to log forgotten groceries, correct amounts or dates, record use or waste, change the daily check-in hour or update saved kitchen preferences. Chat edits require **Apply changes** and support **Undo changes**. Changing the check-in time reschedules enabled reminders but never grants permission.

Current questions can use Mistral web search for predefined news categories and Open-Meteo for current conditions in supported cities. Search receives a public category and server time, and weather requests use fixed city-center coordinates. Neither lookup receives chat text, the saved city, or fridge data. News lookups can incur additional charges. Moderated public news snippets may be reused for ten minutes. Source names appear as plain text.

**Scan fridge** offers an auto-capture camera or single-photo selection. Tap **Start scanning**, point at a shelf and hold still for about a second: the camera scans by itself (or tap the shutter). If the fridge is too dark, it asks for more light first. The Worker forwards only the compressed JPEG and date to the vision models, not inventory or chat context. Each real fridge scan uses two concurrent vision calls. xAI Grok identifies foods (falling back to Mistral Medium if xAI fails) and DeepSeek Flash on Mistral cross-checks counts, matched by food family and shelf position, so a tray of eggs gets DeepSeek's count. If they differ, compare the photo and tap the alternate count or adjust it manually before applying. Mistral calls request input guardrails, and the Worker checks all generated text using `mistral-moderation-2603` before caching or returning it. Verify model access and pricing before deployment.

**Scan review** collects the new grocery illustrations into a basket and opens a grid with all items selected. Tap **Review groceries** to skip the animation. Check the estimated quantities. Use + and − for visible counts and tap an illustration to include or exclude a grocery. Then choose **Apply changes**. Tap the thumbnail to compare with the complete photo and toggle the same selections using numbered markers. Locations are approximate and optional. The app doesn't save the fridge photo to inventory.

**Dinner Deck** sends `{ today, inventory, kitchen, includeNutrition: true }` to `POST /v1/recipes/optimize` with the assistant session. Older clients can omit `kitchen` and `includeNutrition`. The kitchen brief includes preferences, equipment, pantry, servings, taste, weather, usual amounts and any ingredient or time constraints. The Worker validates up to three suggestions against eligible stock without writing to D1. The time slider requests a new deck on release. Protein and lighter options steer suggestions, not guaranteed nutritional targets. Swaps request a new recipe with the chosen replacement.

**Meals > Snap plate** sends a compressed JPEG, local date and eligible groceries through `POST /v1/scans` with `purpose: "plate"` to Mistral. Review amounts or turn off deductions entirely. Ingredients from a recipe marked cooked in the last two hours start unchecked. **Log plate** saves the meal, an optional small photo and selected deductions locally. Undo before leaving the sheet to reverse the whole save. Later removing a diary entry does not change stock. Plate nutrition covers selected, recognized portions only. Recipe estimates are per serving. Both are rough estimates, not medical advice.

- Set `MISTRAL_API_KEY` and `XAI_API_KEY` only in the ignored backend `.dev.vars` for development and as Worker secrets before deploying. Never put them in the app. Tests mock both providers. Without `XAI_API_KEY`, photos use Mistral only.
- Stable system prompts and separate `prompt_cache_key` values allow Mistral to reuse text or vision prefixes. Provider cache hits are not guaranteed.
- Chat replies bypass caching. Repeated answers can trigger one additional text-only request. The Worker caches validated scan and recipe plans in a separate named cache for up to 15 minutes per Cloudflare location. The key hashes the authenticated user and exact model request. Text changes, date changes, model changes and inventory changes invalidate text matches. Repeated photos are checked against current stock before suggesting edits. No raw photo, bearer token or prompt is stored in that cache.
- There is no app usage quota. Cache misses and simultaneous requests can still incur charges. Mistral's own limits apply; failures are not cached or automatically retried.

## Kitchen engine

`KitchenStore` commits stock and the append-only event ledger in one SwiftData save, then publishes a `KitchenSnapshot`. `KitchenCalculationEngine` uses an explicit clock and calendar. Cards, restocks, recipe coverage and rescue ranking are derived, not additional records. `IngredientCatalog.json` is bundled with iOS and imported by the Worker. Its initial six ingredients use example weights, storage hours, nutrition and USD prices. Unknown packages still work as stock but don't contribute guessed nutrition or money.

Set optional daily goals and choose staples under **Profile > My kitchen**. A staple appears at its threshold or under 36 hours of predicted supply. A confirmed scan checks off matching groceries; undo restores the changes. **Mark opened** and moving between fridge, pantry and freezer affect estimated life only. An entered or scanned label always wins.

**Profile > Account > Inventory sync** is optional and separate from AI and Shared kitchen. It uploads the local stock history, not photos, recipes, targets or reservations. The device keeps unacknowledged events across restarts and refuses a different cloud owner. A simultaneous edit to the same batch stops sync with a conflict instead of overwriting either copy. There is no automatic conflict resolution. Local notifications and WidgetKit refresh after commit, independently of D1. The server cron checks dated stock and consumption pace, but message delivery is not implemented.

### Whole fruit quality estimates

Open a fruit’s amount sheet and expand **Whole fruit storage**. The app assumes a 4 °C fridge or a room-temperature pantry. It cannot measure temperature or know when you bought the fruit. It counts from addition, including after a shelf move. A label overrides this estimate. For fruit that needs to ripen first, the fridge time assumes ripe fruit. The visible ripeness score can prompt a check at 0.8 or above. This is a UI threshold, not a measured spoilage rate.

`FruitStorage.swift` contains reviewed day and week ranges from the [USDA FSIS FoodKeeper dataset](https://catalog.data.gov/dataset/fsis-foodkeeper-data), [archived v128 export](https://github.com/Shashank1775/FoodSec/blob/d9c16e9255e1d5ba1d87241cae8c70219d45df5d/FoodSecApp/assets/data/foodkeeper.json) (2018). To refresh, compare the Product IDs against the new English export, including DOP fields, ripe-only tips and preparation. Prefer specific rows over group keywords. Exclude ambiguous, processed and month-only rows from this guide. Rows 266–268 use the after-ripening pantry tips. The 2–3 day banana pantry range comes from [Texas HHS, page 2](https://www.hhs.texas.gov/sites/default/files/documents/food-safety-tips.pdf). [UC Davis](https://postharvest.ucdavis.edu/produce-facts-sheets/banana) describes chilling below 13 °C. Chilling and ripening do not establish a date of rot.

From `ios/`, run the standalone checks on a Swift 6 toolchain:

```sh
swiftc -swift-version 6 -O Fridgely/Models/KitchenCalculationEngine.swift Fridgely/Models/FruitStorage.swift KitchenEngineChecks.swift -o "$TMPDIR/KitchenEngineChecks"
"$TMPDIR/KitchenEngineChecks"
```

The reported mean is for pure calculation with 150 batches, 600 events and 30 recipes. It is not end-to-end iPhone timing or a SwiftData migration test.

## Daily fridge controls

- Tap a grocery on the dashboard to adjust its remaining amount. **My shelves** opens the illustrated fridge. Swipe left to use one, drag onto the freezer, or hold to save an item for tonight on this phone. Freezing pauses reminders but does not extend expiry. Tap the inventory count for the searchable list.
- Drag one ingredient onto another or select up to three and tap **Cook with**. Frozen, reserved and expired items stay out of suggestions, plate matches and Pulse.
- **Fridge Pulse** checks up to three items, nearest dates first. Swipe left for Finished or right for Still here. Tap the card to report half left when divisible, or one used for odd counts above one. Undo is available in the same session.
- In **Dinner Deck**, swipe left to skip, up to save or right to start guided cooking. Review quantities and tap **I cooked this** to deduct stock. **Undo changes** restores quantities and reverses the matching learning events before leaving the sheet.
- **Hands-free cooking** reads the current step and listens on supported iPhones in English. Try "next step", "previous step", "repeat step", "swap spinach", "start a six minute timer for onions", "cancel onions timer" or "stop listening". Speech processing is on-device only. Swap ideas are ingredient groups, not verified substitutions; go back to ingredients to remix. Speech stops in the background and never confirms a stock change.
- Start up to three timers. Enable local alerts for sound while locked. The full app shows the step and timers in a Live Activity, with **I cooked this** only at the final step of an active session. Leaving Cook mode cancels timers; an interrupted app session cannot be resumed from a stale activity. A timer alone never deducts stock.
- **Use first** is a medium Home Screen widget. **Finished** means the entire displayed amount, not one piece. The app checks the item revision before saving and offers undo on the dashboard for the latest widget change in the current app process. **Next dinner** cycles through available local and saved ideas when there are multiple choices.
- **Grocery list > Store check** reads package text live or from a selected cart screenshot with Apple Vision. Type a product to correct a label or use the tester preview. Name matches show dates, amounts and reservations. Meal options come from local, saved and previously cooked recipes. Check exact ingredients and package size: this isn't barcode identification or an allergy check. Nothing is bought or deducted.

### Shared kitchen

Open **Profile > Shared kitchen** or go through **Grocery list**. Sign in separately, choose a nickname and create or join one household. Share a single-use invite privately; it lasts 24 hours or until its creator issues another. Up to 12 members can share 150 entries, including claims. Swipe a personal list entry to share a copy. Checking off a shared entry doesn't add it to anyone's inventory.

**I'm shopping now** lasts 45 minutes or until stopped. The dashboard shows who is shopping and refreshes while active every 12 seconds. Tap **Follow** beside an active shopper to start Lock Screen updates for that trip, then request eggs or milk. This uses local ActivityKit updates, not remote push-to-start. An expired status or a shopper who has already stopped can't accept a Lock Screen request.

Hold a shelf item and choose **Claim for household tonight**. Unlike local **Save for tonight**, claims share the name and block matching items once synced, including on the claiming phone until released. Claims use case-insensitive names, not a shared inventory ID; different spellings, offline edits and not-yet-refreshed claims can diverge. Only the claimant can release a claim before their local midnight. Members see nicknames, shared requests, claims and status, not personal fridge contents or the diary. **Leave kitchen** ends membership; the last departing member clears the shared list. Resetting the local profile only disconnects this phone.

The Worker needs migrations through `0005_guest_usage.sql`. Existing scoped sessions without a generation must sign in again. Leaving removes the member's posts. Member and item menus offer reports; blocking hides both parties' contributions from one another. The private `review_inbox` also receives the support form. Local tests apply migrations automatically. Remote migration, deployment and signed app installation are separate release steps.

## Cloud and releases

- Logins on the owner's Mac (GitHub `1hrly`, Wrangler profile `fridgely`, Worker and Actions secrets, the paired iPhone) and the command that checks each are listed under [Access and logins](instructions.md#access-and-logins).
- Devin Cloud: `.devin/environment.yaml` is the repo-specific blueprint for `1hrly/fridgely`. It installs dependencies and initializes local D1. Changes to this copy must also be applied in Devin's environment settings. Never load production credentials into the development snapshot.
- Production: [fridgely-api](https://fridgely-api.1hrly.workers.dev/health) also serves [1hrl.com](https://1hrl.com) (homepage, privacy, support) and the private app-health dashboard [stats.1hrl.com](https://stats.1hrl.com). It uses D1 `fridgely`, private R2 `fridgely-photos` (7-day object expiry) and an hourly cron. `JWT_SECRET` lives on the Worker. Add the remaining example variables to `secrets.required` and configure them on Cloudflare when implementing the corresponding integrations. The cron does not send messages yet.
- Backend pull requests and pushes to `main` run typechecking, tests and a packaging dry run. Set the **repository Actions secret** `CLOUDFLARE_API_TOKEN` to enable deployment. Scope the token to the Fridgely account with Workers Scripts and D1 edit access. Do not use a Wrangler login token. Without the secret, pushes run checks only.
- After checks pass, backend pushes to `main` and manual **Backend** runs on `main` apply pending remote migrations and deploy. Use backward-compatible migrations: a failed deployment does not undo an applied migration.

### Sentry

Use the separate projects `1-horizon-line/fridgely-server` and `1-horizon-line/fridgely-ios`. Set the server DSN in the Worker secret `SENTRY_DSN` before deploying. For local monitoring set it in `backend/.dev.vars`, or leave it blank to disable reporting. The iOS workflow reads the repository Actions secret `SENTRY_IOS_DSN` and passes it to the app through Info.plist. A DSN is visible in a distributed app. Never use a Sentry authentication token in either field.

Errors and fixed diagnostic logs are enabled when configured. Tracing samples all development and preview requests and 10% in production. Unit and UI tests run without reporting. For preview crashes, download the matching `Fridgely-Symbols` artifact within one day and run `sentry debug-file upload 1-horizon-line/fridgely-ios <extracted-directory>`. For TestFlight use the archive's dSYMs. A different build's symbols cannot decode an earlier crash.

For a deployed Worker, download the matching Backend run's `Worker-Symbols` artifact within one day. Run `SENTRY_ORG=1-horizon-line SENTRY_PROJECT=fridgely-server sentry sourcemap upload --release <full-deployed-commit-sha> <extracted-directory>`. The workflow uses the commit SHA as the production release. Uploading requires a signed-in CLI.

## iOS

### Personal kitchen

On the welcome screen, tap **Get Started** for the fridge tour or **Skip tour** to open the dashboard without entering personal details. Neither path requires an account or permissions.

Start with **Add item** on the Fridge tab or use **Scan fridge** for a photo. Pull down on Fridge to refresh local stock and reminders. The full app also syncs connected inventory. With motion enabled, the mascot catches groceries after onboarding and on refresh. Open **List** for shopping, **Scan** for camera and practice scans, **Meals** for recipes and the meal diary, or **Ask** for chat.

Before choosing a check-in time, set portions and a meal goal, choose a diet and foods to avoid, then select cooking skill and appliances. **Skip remaining kitchen questions** keeps your choices and jumps to check-in. Review portions, goal, diet and appliances under **Personalize my kitchen** on the last page. **Go to Dashboard** saves everything together. Edit these choices and add pantry staples under **Profile > My kitchen**. Confirm oils and spices from previous additions with **Remember**. Select a craving or effort level on the dashboard. **Save recipe**, **Skip** and cooking shape future ideas. Saved recipes are available for reference under **Profile > Saved recipes**.

The **List** tab shows shopping suggestions, frequent waste and an estimated three-day fridge score. It uses logged quantities, rough portions and food-name groups, not a nutrition database or an assessment of what you actually ate. Check food labels and allergen cross-contact yourself. Suggestions do not change stock. **Away mode** highlights groceries dated through your return and suggests what to use or freeze before leaving.

Preferences, bookmarks, the personal grocery list and recent activity are stored on the phone. AI recipes send the brief described above, not the raw history. Optional weather sends the entered city to [Open-Meteo](https://open-meteo.com/) for geocoding and uses the first result's current conditions. Clear the city to disable. Review [Open-Meteo licensing and commercial plans](https://open-meteo.com/en/pricing) before commercial distribution. Optional Apple Health access reads today's workouts and prioritizes protein recipes locally after 45 minutes; no workout information is uploaded. Missing context falls back to your usual preferences.

### Expiry reminders

Choose **Check-in > Expiry reminders** on the dashboard or enable reminders in the full tour. Both builds use local notifications, not APNs, the Worker cron or `/v1/replies`. No account or network is required. Smart timing uses a recurring decision window after three days of observations; picking an hour restores fixed timing. **My kitchen** offers Strict (3 days early), Standard (1 day early) and Low-waste (on the date), 2 additional days for repeat waste, and optional recipe nudges. A slow consumption rate can prompt an earlier check. No mode extends expiry. Reminders pause while away. The app queues up to 60 upcoming requests and refreshes on saves and when active. Frozen and expired items get no expiry requests.

Fridge scans can flag possible bruising, crushing, visible pressure or pooling liquid on produce. Review these suggestions before applying. For a grocery already on your shelf, **Check only** keeps the original quantity and date. A flag moves an eligible item up in Fridge Pulse and requests the next available check-in when reminders are enabled, even without a date. Open the grocery and tap **I've checked it** to clear the flag. A photo cannot confirm spoilage or safety.

Press and hold the notification for **Finished**, **Still there** or **Tossed**. Even counts and measured quantities also offer **Used half**. Odd counts above one offer **Used one** instead. Actions for groceries edited since the notification was created are ignored. **Still there** does not extend the expiry date. In-memory UI tests do not schedule notifications.

### Try the native app without installing Xcode

The tester preview is a separate iPhone app (`com.fridgely.app.preview`, iOS 18+). GitHub Actions builds it without signing credentials and omits the widget extension from the preview package. Widgets, Live Activities, household sharing, live Store check, weather, HealthKit and sync require the full app.

**Cloud access** After explicit AI consent, the tester preview calls the Worker's guest routes directly for cloud chat, scans, recipes and reports. No Mac, pairing code, API key or Apple sign-in is needed to use these features. Installation and signing still require the developer setup. Guest calls use only submitted data and cannot access accounts, households or saved cloud inventory. The Worker limits guest requests to 10 per minute per IP and 250 total per UTC day, including failed attempts after admission. Guest responses bypass the Worker cache. Full builds retain Apple authorization.

Each real fridge scan sends the compressed image through the Worker to xAI's `XAI_VISION_MODEL` first, falling back to the configured FRIDGE_MODEL on Mistral. Keep plate analysis and chat independently configured. Do not suggest foods from an example list or include inventory in the vision prompt. Match duplicates against stock after recognition. Only reviewed changes may be saved.

Tap **Scan > Demo scan** to [preview the scan animation](artwork/Fridgely-Demo-Scan.gif) with a randomly stocked illustration. **Show results** skips to the end, **Scan another fridge** restocks all nine positions, and **Done** closes the demo. It works offline in both builds without the camera and never changes your inventory. Reduce Motion shows the results immediately.

**Try Sample Fridge** under Scan or in Saved recipes offers a separate real-photo example with two approaching dates and sample recipes. [Open refrigerator with food at night](https://commons.wikimedia.org/wiki/File:Open_refrigerator_with_food_at_night.jpg) by W.carter, resized for the app and cropped for the layout study. The photo and adaptations are licensed under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).

From the repository root with Git and GitHub CLI signed in to `1hrly/fridgely`:

```sh
bash ios/preview.sh --check     # inspect the iOS-only diff without pushing
bash ios/preview.sh --build-only # publish and download without contacting an iPhone
bash ios/preview.sh             # publish, wait for CI, then update the configured phone or reveal the IPA
bash ios/preview.sh --download  # resume an existing build without publishing changes
```

The script sends the saved app, UI tests, Xcode project, plists, preview script and iOS workflow to `iphone-preview`, including new untracked source files. It doesn't switch branches, change your staging area or push backend changes. It uses `GH_CONFIG_DIR`, otherwise `~/.config/gh-fridgely` if present, otherwise the default GitHub CLI profile. Unchanged snapshots reuse the existing build. If the artifact expires after seven days, run **Actions > iOS > Run workflow** on `iphone-preview` with **Sign and upload** unchecked, then use `--download`.

1. Install [AltServer for macOS](https://altstore.io/) (third-party). Connect your unlocked iPhone by USB and trust the Mac.
2. [Option-click the AltServer menu icon](https://faq.altstore.io/release-notes/altserver), select **Sideload .ipa**, choose your phone and `Fridgely-Preview.ipa` from Finder. Complete Apple sign-in locally in AltServer, never in CI or chat.
3. On the iPhone, enable **Settings > Privacy & Security > Developer Mode** and trust your developer profile under **Settings > General > VPN & Device Management** if prompted. Free profiles expire after seven days; re-sign and reinstall to keep testing.
4. Open **Fridgely Preview**. Add two eggs expiring tomorrow, tap **Use one**, then reopen the app to check that one remains. Try moving the expiry a week out and switching between **Soon** and **Fresh**.

### One-command updates on this Mac

After the first AltServer install, run `bash ios/preview.sh --setup` once with the paired iPhone unlocked, Python 3.12 and Apple's `devicectl` available. If the device isn't named `iPhone`, set `IPHONE_UDID` for setup. This creates a local Python environment in ignored `ios/DerivedData`, checks the preview's provisioning profile against the Mac's Apple Development signing identities and remembers the selected device ID. The helper caches the matching profile in `~/Library/Caches/FridgelyPreview/` with owner-only permissions. If the profile service is unreachable, it rechecks the cached profile against the connected device, app, team, expiry and Keychain identity before signing. It doesn't import private keys or save Apple passwords. If no identity matches, use the manual AltServer method instead.

For wireless updates, [enable Wi-Fi connections once](https://support.apple.com/en-us/102471): with the cable attached, choose **Finder > iPhone > General > Show this iPhone when on Wi-Fi > Apply**. Unplug, keep the iPhone unlocked on the same Wi-Fi network as the Mac, and try `bash ios/preview.sh --launch`. USB still works when connected. If the phone is away, use `--build-only` now and `--install` later; no second build is needed.

```sh
bash ios/preview.sh            # future edits: cloud build, sign locally, update and launch
bash ios/preview.sh --launch   # reopen the app, no build or signing
bash ios/preview.sh --install  # install the newest cached build, no GitHub push
bash ios/preview.sh --verify   # test local signing on a temporary copy, no install
```

The installer uses the existing signed preview bundle identifier. It skips reinstalling the same build during normal runs and refuses downgrades. macOS may ask you to allow `codesign` to use your development key in Keychain. Signing stays on this Mac; the original downloaded IPA is untouched.

When the free profile expires (about seven days), use `bash ios/preview.sh --download` to reveal the latest build and install it over the existing app with AltServer and the same Apple account. After renewal, the command reads the new profile directly from the phone. Don't uninstall the preview if you want to keep local data. Check **Profile > Tester preview** for the build number. CI compiles the UI tests but does not run them.

### Live device tests

Use the paired iPhone and the cloud-built preview. No local Xcode installation is required. Launch the preview with `-uiTesting -screenCheck` for screen captures or, when live API spending is requested, `-uiTesting -liveMistralCheck` for real Mistral calls using in-memory test data. Read `tmp/MistralCheck.txt` through Finished and inspect `tmp/ChatCheck` in the app container. Restore a normal launch afterwards.

### Optional XCTest reference

Use a physical iPhone (iOS 18+, Developer Mode enabled) with Xcode 26+. Select the development team and the connected iPhone in Xcode. To start at onboarding, add `-uiTesting` under Edit Scheme > Run > Arguments. This uses a fresh in-memory store on each launch; disable it to return to your saved data.

Open any screen under `ios/Fridgely/Views` and press Option+Cmd+Return to show its SwiftUI preview. Each onboarding step lives in `Views/Onboarding`; `OnboardingView.swift` controls the order, shared buttons and navigation.

Release uses the deployed API. Debug defaults to `http://localhost:8787`, which refers to the phone itself on a device. Override `API_BASE_URL` with an HTTPS endpoint reachable from the phone when testing network requests.

```sh
cd ios
xcodebuild test -project Fridgely.xcodeproj -scheme Fridgely \
  -destination "platform=iOS,id=${IPHONE_UDID:?Set IPHONE_UDID}" \
  -parallel-testing-enabled NO
```

For layout review, open the UI test result in Xcode and export the named screenshot attachments. These include onboarding, kitchen preferences, check-in, scan review, shelves, expiry filters, Fridge Pulse, Dinner Deck, cooking, store check and plate review. The scan test uses a bundled illustration and fixture detections, not a live camera or model call. Check the on-screen keyboard, the largest text sizes, scrolling past a tall recipe, and the bottom actions on the physical iPhone. A generic CI build does not produce device screenshots.

## TestFlight

The **iOS** workflow builds for a generic iOS device, including compilation of the UI tests. It never starts a simulator or uploads to TestFlight on a push. Run the UI tests on a real phone before distributing.

1. Register `com.fridgely.app` with Push Notifications, HealthKit and Sign in with Apple enabled, and create its App Store Connect app record. Register `com.fridgely.app.widgets` for the extension. Enable App Groups with `group.com.fridgely.app` on both and generate separate App Store profiles with the same Apple Distribution certificate. The app explicitly keeps SwiftData in the existing private container. Only a small shelf snapshot and dinner index use the group.
2. In GitHub's `testflight` environment (or repository settings), set variables `APPLE_TEAM_ID`, `ASC_KEY_ID`, `ASC_ISSUER_ID`. Use a team App Store Connect API key with upload permission.
3. Add secrets `ASC_PRIVATE_KEY` (multiline `.p8` contents), `DISTRIBUTION_P12_BASE64` (Base64 of the certificate and private key), `DISTRIBUTION_P12_PASSWORD`, `APP_STORE_PROFILE_BASE64` and `WIDGET_PROFILE_BASE64` (Base64 of each `.mobileprovision` file). Keep signing files outside the repo.
4. Select **Actions > iOS > Run workflow**, choose `main` and check **Sign and upload**. Start a new run for each build number. Complete any export compliance questions and tester selection in App Store Connect. This does not submit to the public App Store.
