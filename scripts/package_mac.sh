#!/usr/bin/env bash
# Package Morroc.app for standalone macOS distribution (optional asset bundling,
# Developer ID signing, DMG creation, and notarytool hook).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG_ARG=""
APP_SRC="${RO3_APP_PATH:-}"
OUT_DIR="${RO3_DIST_DIR:-$REPO_ROOT/dist}"
BUNDLE_ASSETS=0
MAKE_DMG=0
SIGN_IDENTITY="${RO3_SIGN_IDENTITY:--}"
NOTARY_PROFILE="${RO3_NOTARY_PROFILE:-}"

usage() {
  cat <<'EOF'
Usage: scripts/package_mac.sh [options]

Options:
  --config PATH         Override client TOML config
  --app PATH            Source .app bundle (default: $RO3_APP_PATH or client.toml [paths].app_path)
  --out DIR             Output directory (default: <repo>/dist)
  --bundle-assets       Replace VFS/LocalProto symlinks with standalone copies
  --sign IDENTITY       Codesign identity ("-" for ad-hoc, default: $RO3_SIGN_IDENTITY)
  --dmg                 Build compressed .dmg via hdiutil
  --notarize PROFILE    Submit DMG via xcrun notarytool (requires Developer ID)
  -h, --help            Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --config) CONFIG_ARG="$2"; shift 2 ;;
    --app) APP_SRC="$2"; shift 2 ;;
    --out) OUT_DIR="$2"; shift 2 ;;
    --bundle-assets) BUNDLE_ASSETS=1; shift ;;
    --sign) SIGN_IDENTITY="$2"; shift 2 ;;
    --dmg) MAKE_DMG=1; shift ;;
    --notarize) NOTARY_PROFILE="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if [[ -z "$APP_SRC" ]]; then
  CFG_JSON="$(python3 "$REPO_ROOT/scripts/common.py" ${CONFIG_ARG:+"$CONFIG_ARG"})"
  APP_SRC="$(printf '%s' "$CFG_JSON" | python3 -c "import json,sys; print(json.load(sys.stdin)['app_path'])")"
fi

if [[ ! -d "$APP_SRC" ]]; then
  echo "ERROR: app bundle not found: $APP_SRC" >&2
  exit 1
fi

APP_NAME="$(basename "$APP_SRC")"
APP_STEM="${APP_NAME%.app}"
mkdir -p "$OUT_DIR"
APP_DST="$OUT_DIR/$APP_NAME"
rm -rf "$APP_DST"
echo "==> copying $APP_SRC -> $APP_DST"
ditto "$APP_SRC" "$APP_DST"

SA="$APP_DST/Contents/Resources/Data/StreamingAssets"
if [[ "$BUNDLE_ASSETS" -eq 1 ]]; then
  for sub in VFS LocalProto; do
    p="$SA/$sub"
    if [[ -L "$p" ]]; then
      target="$(readlink "$p")"
      if [[ ! -d "$target" ]]; then
        echo "ERROR: symlink target missing: $p -> $target" >&2
        exit 1
      fi
      echo "==> materializing $sub from $target"
      rm "$p"
      ditto "$target" "$p"
    fi
  done
else
  echo "==> keeping StreamingAssets symlinks (pass --bundle-assets for standalone copy)"
fi

echo "==> codesigning dylibs and app (identity=$SIGN_IDENTITY)"
SIGN_ARGS=(--force --sign "$SIGN_IDENTITY")
if [[ "$SIGN_IDENTITY" != "-" ]]; then
  SIGN_ARGS+=(--options runtime --timestamp)
fi
for lib_dir in "$APP_DST/Contents/PlugIns" "$APP_DST/Contents/Frameworks/MonoEmbedRuntime/osx"; do
  if [[ -d "$lib_dir" ]]; then
    for dylib in "$lib_dir/"*.dylib; do
      [[ -e "$dylib" ]] && codesign "${SIGN_ARGS[@]}" "$dylib"
    done
  fi
done
codesign "${SIGN_ARGS[@]}" --deep "$APP_DST"
codesign --verify --verbose=2 "$APP_DST"

if [[ "$MAKE_DMG" -eq 1 ]]; then
  DMG_PATH="$OUT_DIR/${APP_STEM}.dmg"
  rm -f "$DMG_PATH"
  STAGE="$OUT_DIR/.dmg-stage"
  rm -rf "$STAGE"
  mkdir -p "$STAGE"
  ln -s /Applications "$STAGE/Applications"
  ditto "$APP_DST" "$STAGE/$APP_NAME"
  echo "==> creating DMG: $DMG_PATH"
  hdiutil create -volname "$APP_STEM" -srcfolder "$STAGE" -ov -format UDZO "$DMG_PATH"
  rm -rf "$STAGE"
  if [[ -n "$NOTARY_PROFILE" ]]; then
    echo "==> submitting for notarization (profile=$NOTARY_PROFILE)"
    xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG_PATH"
  fi
  echo "DMG_OK: $DMG_PATH"
fi

echo "PACKAGE_MAC_OK: $APP_DST"
