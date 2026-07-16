#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="${ROOT}/build"
APP="${BUILD_DIR}/OpenCodeSwitcher.app/Contents/MacOS/OpenCodeSwitcher"
JOBS="$(sysctl -n hw.ncpu 2>/dev/null || nproc 2>/dev/null || echo 4)"
BUILD_TYPE="${BUILD_TYPE:-Release}"

cd "$ROOT"

if [[ ! -f "${BUILD_DIR}/CMakeCache.txt" ]]; then
  echo "==> configure (${BUILD_TYPE})"
  cmake -S . -B "$BUILD_DIR" -DCMAKE_BUILD_TYPE="$BUILD_TYPE"
fi

echo "==> build (-j${JOBS})"
cmake --build "$BUILD_DIR" -j"${JOBS}"

if [[ ! -x "$APP" ]]; then
  echo "error: binary not found: $APP" >&2
  exit 1
fi

echo "==> launch"
exec "$APP" "$@"
