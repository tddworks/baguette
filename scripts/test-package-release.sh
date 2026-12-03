#!/bin/bash
# Regression test for scripts/package-release.sh.
# Builds a tiny arm64 Mach-O fixture that links @rpath/libbaguettePackagingCompat.dylib
# via a build-host-only LC_RPATH, packages it, deletes the build-host directory,
# unpacks the archive, and verifies the packaged binary executes cleanly via
# @loader_path with no remaining build-host rpaths.
#
# Usage: scripts/test-package-release.sh

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT="$ROOT/scripts/package-release.sh"
FAILURES=0

fail() { echo "  FAIL: $*" >&2; FAILURES=$((FAILURES + 1)); }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# Case 1: strong @rpath/libbaguettePackagingCompat.dylib resolved from build-host LC_RPATH.
echo "case: bundles @rpath dylib, strips build-host LC_RPATHs, and runs after build host dir is gone"
BUILD_HOST_LIB="$TMP/ci-runner/swift-6.2/macosx"
BUILD_DIR="$TMP/build"
mkdir -p "$BUILD_HOST_LIB" "$BUILD_DIR/Baguette_Baguette.bundle"
touch "$BUILD_DIR/Baguette_Baguette.bundle/marker"

cat > "$TMP/compat.c" <<'EOF'
int baguette_compat_symbol(void) { return 42; }
EOF
cat > "$TMP/main.c" <<'EOF'
#include <stdio.h>
extern int baguette_compat_symbol(void);
int main(void) {
  printf("ok:%d\n", baguette_compat_symbol());
  return 0;
}
EOF

# Fixture-only name: a real libswiftCompatibility*.dylib name would resolve to
# the OS copy via /usr/lib/swift on macOS 26+ runners instead of the bundle.
# The build-host entry is a symlink so the archive must carry the dereferenced
# file.
cc -dynamiclib "$TMP/compat.c" \
  -install_name "@rpath/libbaguettePackagingCompat.dylib" \
  -o "$BUILD_HOST_LIB/libbaguettePackagingCompat.1.dylib"
ln -s libbaguettePackagingCompat.1.dylib "$BUILD_HOST_LIB/libbaguettePackagingCompat.dylib"

cc "$TMP/main.c" \
  -L"$BUILD_HOST_LIB" -lbaguettePackagingCompat \
  -Wl,-rpath,/usr/lib/swift \
  -Wl,-rpath,@loader_path \
  -Wl,-rpath,"$BUILD_HOST_LIB" \
  -o "$BUILD_DIR/Baguette"

STAGING="$TMP/staging/baguette-v0.0.0-macOS-arm64"
TARBALL="$TMP/release/baguette_v0.0.0_macOS_arm64.tar.gz"
"$SCRIPT" "$BUILD_DIR" "$STAGING" "$TARBALL"

# Delete the build-host toolchain directory so the extracted binary can only
# succeed by loading @loader_path/libbaguettePackagingCompat.dylib from the archive.
rm -rf "$TMP/ci-runner"

UNPACKED="$TMP/unpacked"
mkdir -p "$UNPACKED"
tar xzf "$TARBALL" -C "$UNPACKED"
PACKAGED_DIR="$UNPACKED/baguette-v0.0.0-macOS-arm64"

[ -f "$PACKAGED_DIR/Baguette" ] || fail "archive missing Baguette executable"
[ -f "$PACKAGED_DIR/Baguette_Baguette.bundle/marker" ] || fail "archive missing resource bundle"
[ -f "$PACKAGED_DIR/libbaguettePackagingCompat.dylib" ] || fail "archive missing libbaguettePackagingCompat.dylib"
[ ! -L "$PACKAGED_DIR/libbaguettePackagingCompat.dylib" ] || fail "bundled dylib should be a regular file, not a symlink"

REMAINING_RPATHS=$(otool -l "$PACKAGED_DIR/Baguette" | awk '
  $1 == "cmd" && $2 == "LC_RPATH" { in_rpath = 1; next }
  in_rpath && $1 == "path" {
    sub(/^[[:space:]]*path /, "")
    sub(/ \(offset [0-9]+\)$/, "")
    print
    in_rpath = 0
  }
')
EXPECTED_RPATHS=$(printf '/usr/lib/swift\n@loader_path')
if [ "$REMAINING_RPATHS" != "$EXPECTED_RPATHS" ]; then
  fail "unexpected LC_RPATH entries: $REMAINING_RPATHS"
fi

codesign --verify --strict "$PACKAGED_DIR/Baguette" || fail "re-signed binary failed codesign --verify"

OUT=$("$PACKAGED_DIR/Baguette") || fail "packaged binary failed to execute after deleting build-host rpath"
[ "$OUT" = "ok:42" ] || fail "unexpected binary output: $OUT"

# Case 2: fails loudly when a strong @rpath dylib cannot be resolved.
echo "case: fails when a required @rpath dylib is missing"
MISSING_LIB="$TMP/missing-runner/lib"
MISSING_DIR="$TMP/missing-build"
mkdir -p "$MISSING_LIB" "$MISSING_DIR/Baguette_Baguette.bundle"
cc -dynamiclib "$TMP/compat.c" \
  -install_name "@rpath/libbaguetteMissingCompat.dylib" \
  -o "$MISSING_LIB/libbaguetteMissingCompat.dylib"
cc "$TMP/main.c" \
  -L"$MISSING_LIB" -lbaguetteMissingCompat \
  -Wl,-rpath,/usr/lib/swift \
  -Wl,-rpath,@loader_path \
  -Wl,-rpath,"$MISSING_LIB" \
  -o "$MISSING_DIR/Baguette"
rm -rf "$TMP/missing-runner"
if "$SCRIPT" "$MISSING_DIR" "$TMP/missing-stage" "$TMP/missing.tar.gz" 2>/dev/null; then
  fail "expected packaging to fail when required @rpath dylib is missing"
fi

if [ "$FAILURES" -ne 0 ]; then
  echo "FAILED ($FAILURES failure(s))" >&2
  exit 1
fi
echo "PASS: package-release tests"
