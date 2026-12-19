#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

repo=1hrly/fridgely
branch=iphone-preview
mode=${1:-build}
tools="$PWD/ios/DerivedData/preview-tools"
installer="$PWD/ios/preview-install.py"
case "$mode" in
  --setup)
    if [[ ! -x "$tools/bin/python" ]]; then
      python3.12 -m venv "$tools"
    fi
    "$tools/bin/python" -m pip install --disable-pip-version-check -q pymobiledevice3==9.40.0
    exec "$tools/bin/python" "$installer" --setup
    ;;
  --install|--launch|--verify)
    if [[ ! -f "$tools/device" ]]; then
      echo "Connect your iPhone and run bash ios/preview.sh --setup first." >&2
      exit 1
    fi
    exec "$tools/bin/python" "$installer" "$mode"
    ;;
  build|--build-only|--check|--download) ;;
  *) echo "Usage: bash ios/preview.sh [--setup|--check|--build-only|--download|--install|--launch|--verify]" >&2; exit 2 ;;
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
    ios/Shared ios/FridgelyWidgets ios/FridgelyWidgets.entitlements ios/WidgetInfo.plist \
    ios/Fridgely.entitlements ios/Info.plist ios/preview.sh ios/preview-install.py .github/workflows/ios.yml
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
if [[ $mode == --build-only ]]; then
  echo "Build saved. Run bash ios/preview.sh --install when your iPhone is reachable."
elif [[ $mode == build && -f "$tools/device" ]]; then
  "$tools/bin/python" "$installer" --update "$ipa"
else
  echo "Option-click AltServer > Sideload .ipa, then select this file and your iPhone."
  open -R "$ipa"
fi
