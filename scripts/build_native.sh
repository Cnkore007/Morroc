#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODE="all"
CONFIG_ARG=""

while [ $# -gt 0 ]; do
  case "$1" in
    --launcher-only) MODE="launcher"; shift ;;
    --stubs-only) MODE="stubs"; shift ;;
    --xlua) MODE="xlua"; shift ;;
    --config) CONFIG_ARG="$2"; shift 2 ;;
    *) echo "Unknown arg: $1" >&2; exit 2 ;;
  esac
done

CFG_JSON="$(python3 "$REPO_ROOT/scripts/common.py" ${CONFIG_ARG:+"$CONFIG_ARG"})"
NATIVE_DIR="$(printf '%s' "$CFG_JSON" | python3 -c "import json,sys; print(json.load(sys.stdin)['native_build_dir'])")"
mkdir -p "$NATIVE_DIR"

build_universal_dylib() {
  local name="$1"
  shift
  local tmpdir
  tmpdir="$(mktemp -d)"
  trap 'rm -rf "$tmpdir"' RETURN
  clang -arch arm64 -dynamiclib -O2 -install_name "@rpath/${name}.dylib" "$@" -o "$tmpdir/${name}-arm64.dylib"
  clang -arch x86_64 -dynamiclib -O2 -install_name "@rpath/${name}.dylib" "$@" -o "$tmpdir/${name}-x86_64.dylib"
  lipo -create "$tmpdir/${name}-arm64.dylib" "$tmpdir/${name}-x86_64.dylib" -output "$NATIVE_DIR/${name}.dylib"
  echo "built $NATIVE_DIR/${name}.dylib"
}

if [ "$MODE" = "all" ] || [ "$MODE" = "launcher" ]; then
  echo "==> building ro3-launcher (Rust)"
  (
    cd "$REPO_ROOT/launcher"
    cargo build --release --offline 2>/dev/null || cargo build --release
  )
  cp "$REPO_ROOT/launcher/target/release/ro3-launcher" "$NATIVE_DIR/ro3-launcher"
  chmod +x "$NATIVE_DIR/ro3-launcher"
  echo "built $NATIVE_DIR/ro3-launcher"
  echo "==> building legacy ro3launch (fallback)"
  clang -O2 -Wall -Wextra "$REPO_ROOT/native/common/ro3launch.c" -o "$NATIVE_DIR/ro3launch"
  chmod +x "$NATIVE_DIR/ro3launch"
  echo "built $NATIVE_DIR/ro3launch"
fi

if [ "$MODE" = "all" ] || [ "$MODE" = "stubs" ]; then
  echo "==> building macOS native bridge & stubs"
  UNITY_PATH="$(printf '%s' "$CFG_JSON" | python3 -c "import json,sys; print(json.load(sys.stdin)['unity_path'])")"
  UNITY_PLUGIN_API="$(cd "$(dirname "$UNITY_PATH")/.." && pwd)/PluginAPI"
  if [ ! -f "$UNITY_PLUGIN_API/IUnityGraphicsMetal.h" ]; then
    echo "Missing Unity PluginAPI headers at $UNITY_PLUGIN_API" >&2
    exit 1
  fi
  build_universal_dylib libfsni "$REPO_ROOT/native/macos/fsni.c"
  build_universal_dylib libAkUnitySoundEngine "$REPO_ROOT/native/macos/ak_stub.c"
  build_universal_dylib libAVProVideo -fobjc-arc -I"$UNITY_PLUGIN_API" \
    -framework AVFoundation -framework CoreMedia -framework CoreVideo -framework Foundation -framework Metal -framework QuartzCore \
    "$REPO_ROOT/native/macos/avpro_avfoundation.m"
  for s in CrashSight64 ImSDK NetworkDiagnosis TXFFmpeg TXSoundTouch gmesdk httpdnsplugin libvlc native-lib windowsplugin winuiplugin; do
    build_universal_dylib "lib${s}" "$REPO_ROOT/native/macos/stubs/stub_${s}.c"
  done
  if [ -f "$REPO_ROOT/native/macos/tests/avpro_selftest.c" ]; then
    clang -O2 -Wall -Wextra "$REPO_ROOT/native/macos/tests/avpro_selftest.c" \
      -L"$NATIVE_DIR" -lAVProVideo -Wl,-rpath,"$NATIVE_DIR" \
      -framework CoreFoundation -o "$NATIVE_DIR/avpro_selftest"
    echo "built $NATIVE_DIR/avpro_selftest"
  fi
fi

if [ "$MODE" = "xlua" ]; then
  echo "==> building libxlua.dylib (requires external repos per native/deps.lock.json)"
  for dep in xLua lua-protobuf lua-cmsgpack lpeg lua-rapidjson; do
    if [ ! -d "$NATIVE_DIR/$dep" ]; then
      echo "Missing dependency directory: $NATIVE_DIR/$dep (see native/deps.lock.json)" >&2
      exit 1
    fi
  done
  TMP_HDR="$(mktemp -d)"
  trap 'rm -rf "$TMP_HDR"' EXIT
  cd "$NATIVE_DIR/xLua/build"
  sed "s/#cmakedefine LUA_IDSIZE.*/#define LUA_IDSIZE 120/" lua-5.4.1/src/luaconf.h.in > "$TMP_HDR/luaconf.h"
  SRCS="$(ls lua-5.4.1/src/*.c | grep -vE "/lua\.c|/luac\.c")"
  # shellcheck disable=SC2086
  clang -dynamiclib -arch arm64 -arch x86_64 -O2 -DLUA_USE_MACOSX -DLUA_COMPAT_5_3 \
    -I"$TMP_HDR" -I. -Ilua-5.4.1/src -I"$NATIVE_DIR/lua-rapidjson/rapidjson/include" \
    $SRCS i64lib.c xlua.c \
    luasocket/auxiliar.c luasocket/buffer.c luasocket/except.c luasocket/inet.c luasocket/io.c \
    luasocket/luasocket.c luasocket/mime.c luasocket/options.c luasocket/select.c luasocket/tcp.c \
    luasocket/timeout.c luasocket/udp.c luasocket/usocket.c \
    "$NATIVE_DIR/lua-protobuf/pb.c" "$NATIVE_DIR/lua-cmsgpack/lua_cmsgpack.c" \
    "$NATIVE_DIR/lpeg/lpcap.c" "$NATIVE_DIR/lpeg/lpcode.c" "$NATIVE_DIR/lpeg/lpcset.c" \
    "$NATIVE_DIR/lpeg/lpprint.c" "$NATIVE_DIR/lpeg/lptree.c" "$NATIVE_DIR/lpeg/lpvm.c" \
    "$NATIVE_DIR/lua-rapidjson/src/rapidjson.cpp" "$NATIVE_DIR/lua-rapidjson/src/Document.cpp" \
    "$NATIVE_DIR/lua-rapidjson/src/Schema.cpp" "$NATIVE_DIR/lua-rapidjson/src/values.cpp" \
    -lc++ -o "$NATIVE_DIR/libxlua.dylib"
  echo "built $NATIVE_DIR/libxlua.dylib"
fi

echo "NATIVE_BUILD_OK mode=$MODE"
