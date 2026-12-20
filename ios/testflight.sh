#!/bin/bash
set -euo pipefail
umask 077

[[ ${GITHUB_ACTIONS:-} == true && ${GITHUB_REF:-} == refs/heads/main && ${GITHUB_EVENT_NAME:-} == workflow_dispatch ]] || {
  echo "Run the manual iOS workflow on main." >&2
  exit 1
}
for key in APPLE_TEAM_ID ASC_KEY_ID ASC_ISSUER_ID ASC_PRIVATE_KEY \
  DISTRIBUTION_P12_BASE64 DISTRIBUTION_P12_PASSWORD APP_STORE_PROFILE_BASE64 WIDGET_PROFILE_BASE64; do
  if [[ -z ${!key:-} ]]; then
    echo "::error::Missing TestFlight configuration: $key"
    exit 1
  fi
done

work=$(mktemp -d "$RUNNER_TEMP/fridgely.XXXXXX")
keychain="$work/signing.keychain-db"
password=$(openssl rand -hex 32)
profile_dir="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
mkdir -p "$profile_dir"
install_profile() {
  local uuid app_id
  printf '%s' "$1" | base64 --decode > "$work/$2.mobileprovision"
  security cms -D -i "$work/$2.mobileprovision" > "$work/$2.plist"
  uuid=$(/usr/libexec/PlistBuddy -c 'Print :UUID' "$work/$2.plist")
  app_id=$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:application-identifier' "$work/$2.plist")
  [[ "$app_id" == "$APPLE_TEAM_ID.$2" ]] || {
    echo "::error::Provisioning profile mismatch for $2." >&2
    exit 1
  }
  cp "$work/$2.mobileprovision" "$profile_dir/$uuid.mobileprovision"
  printf '%s' "$uuid"
}
uuid=$(install_profile "$APP_STORE_PROFILE_BASE64" com.fridgely.app)
widget_uuid=$(install_profile "$WIDGET_PROFILE_BASE64" com.fridgely.app.widgets)

# The job runs on a disposable GitHub-hosted Mac, never the developer's keychain.
printf '%s' "$DISTRIBUTION_P12_BASE64" | base64 --decode > "$work/distribution.p12"
security create-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 3600 "$keychain"
security unlock-keychain -p "$password" "$keychain"
security import "$work/distribution.p12" -P "$DISTRIBUTION_P12_PASSWORD" \
  -T /usr/bin/codesign -T /usr/bin/security -k "$keychain"
security set-key-partition-list -S apple-tool:,apple: -k "$password" "$keychain" >/dev/null
security list-keychains -d user -s "$keychain"
printf '%s\n' "$ASC_PRIVATE_KEY" > "$work/AuthKey.p8"
unset ASC_PRIVATE_KEY DISTRIBUTION_P12_BASE64 DISTRIBUTION_P12_PASSWORD APP_STORE_PROFILE_BASE64 WIDGET_PROFILE_BASE64

xcodebuild -project Fridgely.xcodeproj -scheme Fridgely -configuration Release \
  -destination 'generic/platform=iOS' -onlyUsePackageVersionsFromResolvedFile \
  SENTRY_IOS_DSN="${SENTRY_IOS_DSN:-}" -archivePath "$work/Fridgely.xcarchive" CURRENT_PROJECT_VERSION="$GITHUB_RUN_NUMBER" \
  CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="$APPLE_TEAM_ID" \
  CODE_SIGN_IDENTITY="Apple Distribution" FRIDGELY_APP_PROFILE="$uuid" FRIDGELY_WIDGET_PROFILE="$widget_uuid" archive

options="$work/ExportOptions.plist"
plutil -create xml1 "$options"
plutil -insert method -string app-store-connect "$options"
plutil -insert destination -string upload "$options"
plutil -insert teamID -string "$APPLE_TEAM_ID" "$options"
plutil -insert signingStyle -string manual "$options"
plutil -insert provisioningProfiles -dictionary "$options"
/usr/libexec/PlistBuddy -c "Add :provisioningProfiles:com.fridgely.app string $uuid" "$options"
/usr/libexec/PlistBuddy -c "Add :provisioningProfiles:com.fridgely.app.widgets string $widget_uuid" "$options"
xcodebuild -exportArchive -archivePath "$work/Fridgely.xcarchive" \
  -exportOptionsPlist "$options" -exportPath "$work/upload" \
  -authenticationKeyPath "$work/AuthKey.p8" \
  -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID"
