#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

repo=1hrly/fridgely
branch=iphone-preview
mode=${1:-build}
case "$mode" in
  build|--check|--download) ;;
  *) echo "Usage: bash ios/preview.sh [--check|--download]" >&2; exit 2 ;;
esac

if [[ -z ${GH_CONFIG_DIR:-} && -d "$HOME/.config/gh-fridgely" ]]; then
  export GH_CONFIG_DIR="$HOME/.config/gh-fridgely"
fi
case "$(git remote get-url --push origin)" in
  "https://github.com/$repo.git"|"https://github.com/$repo"|"git@github.com:$repo.git") ;;
  *) echo "Expected origin to point to $repo." >&2; exit 1 ;;
esac

remote=$(git -c http.sslVerify=true ls-remote --heads origin "refs/heads/$branch")
base=$branch
if [[ -z $remote ]]; then
  if [[ $mode == --download ]]; then echo "No preview has been pushed yet." >&2; exit 1; fi
  base=main
fi
git -c http.sslVerify=true fetch -q --no-tags origin "$base"
commit=$(git rev-parse FETCH_HEAD)

if [[ $mode != --download ]]; then
  # Build a snapshot without switching branches or touching the user's staging area.
  tmp=$(mktemp -d "$PWD/ios/.preview.XXXXXXXX")
  trap 'rm -f "$tmp/index" "$tmp/index.lock"; rmdir "$tmp"' EXIT
  export GIT_INDEX_FILE="$tmp/index"
  git read-tree "$commit"
  git add -A -- ios/Fridgely ios/FridgelyUITests ios/Fridgely.xcodeproj \
    ios/Fridgely.entitlements ios/Info.plist ios/preview.sh .github/workflows/ios.yml
  git diff --cached --check "$commit"
  git diff --cached --stat "$commit"
  if [[ $mode == --check ]]; then exit 0; fi

  if ! git diff --cached --quiet "$commit"; then
    tree=$(git write-tree)
    commit=$(git commit-tree "$tree" -p "$commit" -m "Build Fridgely iPhone preview ${tree:0:8}")
    git -c http.sslVerify=true push origin "$commit:refs/heads/$branch"
  elif [[ $base == main ]]; then
    echo "No iOS changes to preview." >&2
    exit 1
  else
    echo "No iOS changes. Reusing the existing preview."
  fi
  unset GIT_INDEX_FILE
fi

echo "Looking up the build for ${commit:0:8} on https://github.com/$repo/actions/workflows/ios.yml"
for attempt in {1..15}; do
  run=$(gh run list -R "$repo" --workflow ios.yml --branch "$branch" --commit "$commit" \
    --limit 1 --json databaseId --jq '.[0].databaseId // empty')
  if [[ -n $run ]]; then break; fi
  sleep 4
done
if [[ -z $run ]]; then
  echo "Build not visible yet. Retry with bash ios/preview.sh --download." >&2
  exit 1
fi
echo "https://github.com/$repo/actions/runs/$run"
if ! gh run watch "$run" -R "$repo" --compact --interval 10 --exit-status; then
  gh run view "$run" -R "$repo" --log-failed
  exit 1
fi

dest="$PWD/ios/DerivedData/Previews/$run"
ipa="$dest/Fridgely-Preview.ipa"
if [[ ! -f $ipa ]]; then
  gh run download "$run" -R "$repo" --name Fridgely-Preview --dir "$dest"
fi
unzip -tqq "$ipa"
unzip -p "$ipa" Payload/Fridgely.app/Info.plist | plutil -extract CFBundleVersion raw - | \
  awk '{print "Fridgely Preview build " $0}'
echo "$ipa"
echo "Option-click AltServer > Sideload .ipa, then select this file and your iPhone."
open -R "$ipa"
