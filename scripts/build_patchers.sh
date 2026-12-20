#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG_ARG="${1:-}"
if [ -n "$CONFIG_ARG" ]; then
  DOTNET_ROOT="$(python3 "$REPO_ROOT/scripts/common.py" "$CONFIG_ARG" | python3 -c "import json,sys; print(json.load(sys.stdin)['dotnet_root'])")"
else
  DOTNET_ROOT="$(python3 "$REPO_ROOT/scripts/common.py" | python3 -c "import json,sys; print(json.load(sys.stdin)['dotnet_root'])")"
fi

export DOTNET_ROOT
export PATH="$DOTNET_ROOT:$PATH"

for p in dnpatcher noop patcher2 strpatch vtablefix; do
  echo "==> building $p (Release)"
  dotnet build "$REPO_ROOT/tools/patchers/$p/$p.csproj" -c Release --nologo
done
echo "PATCHERS_BUILD_OK"
