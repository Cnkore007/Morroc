#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG_ARG=""
RELEASE_MODE=0

while [ $# -gt 0 ]; do
  case "$1" in
    --config) CONFIG_ARG="$2"; shift 2 ;;
    --release) RELEASE_MODE=1; shift ;;
    *) echo "Unknown arg: $1" >&2; exit 2 ;;
  esac
done

CFG_JSON="$(python3 "$REPO_ROOT/scripts/common.py" ${CONFIG_ARG:+"$CONFIG_ARG"})"
get_field() {
  printf '%s' "$CFG_JSON" | python3 -c "import json,sys; print(json.load(sys.stdin)['$1'])"
}

UNITY="$(get_field unity_path)"
PROJ="$(get_field unity_project_dir)"
APP="$(get_field app_path)"
LOG_DIR="$(get_field log_dir)"
PRODUCT="$(get_field product_name)"

mkdir -p "$LOG_DIR" "$PROJ/Assets/Editor" "$PROJ/Assets/MacFix" "$PROJ/Assets/Resources/MacShaders" "$PROJ/Assets/Resources/shader" "$PROJ/Assets/ComputeShader"

echo "==> syncing repo overlays into $PROJ (release=$RELEASE_MODE)"
rm -f "$PROJ/Assets/Editor/M0Build.cs" "$PROJ/Assets/Editor/M0Build.cs.meta"
cp "$REPO_ROOT/unity/Editor/ClientBuild.cs" "$PROJ/Assets/Editor/ClientBuild.cs"

# Sync MacFix recursively while preserving Unity-generated .meta files
RSYNC_MACFIX_ARGS=(-a --delete --exclude='*.meta')
if [ "$RELEASE_MODE" -eq 1 ]; then
  RSYNC_MACFIX_ARGS+=(--exclude='Diagnostics' --exclude='Diagnostics/**')
  # --exclude also protects existing receiver files from --delete, so remove Diagnostics explicitly.
  rm -rf "$PROJ/Assets/MacFix/Diagnostics" "$PROJ/Assets/MacFix/Diagnostics.meta"
fi
rsync "${RSYNC_MACFIX_ARGS[@]}" "$REPO_ROOT/unity/MacFix/" "$PROJ/Assets/MacFix/"

# Sync MacShaders recursively (UI/Scene/Character/PostFX/URP)
rsync -a --delete --exclude='*.meta' "$REPO_ROOT/unity/MacShaders/" "$PROJ/Assets/Resources/MacShaders/"

# Prune orphaned .meta files left behind after moves/deletions or --release exclusion
python3 - <<PY
from pathlib import Path
for root in (Path("$PROJ/Assets/MacFix"), Path("$PROJ/Assets/Resources/MacShaders")):
    if not root.exists():
        continue
    for meta in sorted(root.rglob("*.meta"), reverse=True):
        target = meta.with_name(meta.name[:-5])
        if not target.exists():
            meta.unlink()
    for d in sorted((p for p in root.rglob("*") if p.is_dir()), reverse=True):
        if not any(d.iterdir()):
            d.rmdir()
PY
# Replace AssetRipper DXBC-only dummy compute shaders with real Metal compute shaders
rm -f "$PROJ/Assets/Resources/shader/UploadBuffer.asset" "$PROJ/Assets/Resources/shader/UploadBuffer.asset.meta"
cp "$REPO_ROOT/unity/Resources/shader/UploadBuffer.compute" "$PROJ/Assets/Resources/shader/UploadBuffer.compute"
rm -f "$PROJ/Assets/ComputeShader/TerrainColliderBake.asset" "$PROJ/Assets/ComputeShader/TerrainColliderBake.asset.meta"
cp "$REPO_ROOT/unity/ComputeShader/TerrainColliderBake.compute" "$PROJ/Assets/ComputeShader/TerrainColliderBake.compute"
cp "$REPO_ROOT/unity/ComputeShader/TerrainColliderBake.compute.meta" "$PROJ/Assets/ComputeShader/TerrainColliderBake.compute.meta"
# Also ship under Resources/shader/ so MetalShaderPatcher can override VFS DXBC-only ComputeShader delegates at runtime
cp "$REPO_ROOT/unity/ComputeShader/TerrainColliderBake.compute" "$PROJ/Assets/Resources/shader/TerrainColliderBake.compute"
# ComputeShaderImporter (.compute) requires YAML type: 3 instead of NativeFormatImporter type: 2
python3 - <<PY
from pathlib import Path
p = Path("$PROJ/Assets/MonoBehaviour/TerrainColliderBakeRenderFeature.asset")
if p.exists():
    s = p.read_text()
    ns = s.replace("guid: 8f57f2c5b0c1fbf4797932cdebbcb044, type: 2", "guid: 8f57f2c5b0c1fbf4797932cdebbcb044, type: 3")
    if ns != s:
        p.write_text(ns)
        print("==> updated TerrainColliderBakeRenderFeature.asset ref type 2 -> 3")
PY

# Remove external symlinks and stale Unity assembly manifests (prevents --release <-> dev
# incremental builds from leaving MacFix.Diagnostics.dll omitted from ScriptingAssemblies.json).
for link in "$APP/Contents/Resources/Data/StreamingAssets/VFS" "$APP/Contents/Resources/Data/StreamingAssets/LocalProto"; do
  if [ -L "$link" ]; then
    rm -f "$link"
  fi
done
rm -f "$APP/Contents/Resources/Data/ScriptingAssemblies.json" "$APP/Contents/Resources/Data/RuntimeInitializeOnLoads.json"

BUILD_LOG="$LOG_DIR/unity-build.log"
rm -f "$BUILD_LOG"

echo "==> running Unity batchmode build -> $APP"
RO3_OUT_APP="$APP" RO3_PRODUCT_NAME="$PRODUCT" \
  "$UNITY" -batchmode -nographics -quit \
  -projectPath "$PROJ" \
  -executeMethod ClientBuild.BuildMac \
  -logFile "$BUILD_LOG" &
PID=$!

for _ in $(seq 1 900); do
  if grep -q "Batchmode quit successfully invoked" "$BUILD_LOG" 2>/dev/null; then
    sleep 3
    kill -9 "$PID" 2>/dev/null || true
    break
  fi
  kill -0 "$PID" 2>/dev/null || break
  sleep 1
done
wait "$PID" 2>/dev/null || true

grep -E "\[morroc\]" "$BUILD_LOG" || {
  echo "Unity build did not emit completion line; tail of $BUILD_LOG:" >&2
  tail -n 40 "$BUILD_LOG" >&2
  exit 1
}

if ! grep -q "\[morroc\] build result: Succeeded" "$BUILD_LOG"; then
  echo "Unity build failed! Inspect $BUILD_LOG" >&2
  tail -n 50 "$BUILD_LOG" >&2
  exit 1
fi
if grep -qE "^(Shader error in|Compute shader error|error CS)" "$BUILD_LOG"; then
  echo "Unity build reported shader/script compile errors:" >&2
  grep -E "^(Shader error in|Compute shader error|error CS)" "$BUILD_LOG" >&2
  exit 1
fi

if [ "$RELEASE_MODE" -eq 0 ]; then
  if ! grep -q '"MacFix.Diagnostics.dll"' "$APP/Contents/Resources/Data/ScriptingAssemblies.json" 2>/dev/null; then
    echo "ERROR: ScriptingAssemblies.json is missing MacFix.Diagnostics.dll in dev build!" >&2
    exit 1
  fi
fi

python3 "$REPO_ROOT/scripts/patch_app.py" ${CONFIG_ARG:+--config "$CONFIG_ARG"} --skip-copy-recovery
echo "BUILD_MAC_OK"
