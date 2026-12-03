#!/bin/bash
# Regression test for scripts/package-release.sh.
#
# Every case builds a tiny Mach-O fixture that links an @rpath dylib the way the
# release binary links libswiftCompatibilitySpan.dylib, packages it, removes
# every directory the fixture could have loaded the dylib from, unpacks the
# archive, and checks the packaged binary still runs. Cases run in separate
# processes so one broken case does not hide the rest.
#
# Usage: scripts/test-package-release.sh
#        scripts/test-package-release.sh --case <name>   (internal)

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT="$ROOT/scripts/package-release.sh"
FAILURES=0

fail() { echo "  FAIL: $*" >&2; FAILURES=$((FAILURES + 1)); }

# --- fixtures ---------------------------------------------------------------

write_sources() {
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
  cat > "$TMP/plain.c" <<'EOF'
#include <stdio.h>
int main(void) {
  printf("ok:plain\n");
  return 0;
}
EOF
}

new_build_dir() { # dir
  mkdir -p "$1/Baguette_Baguette.bundle"
  echo marker > "$1/Baguette_Baguette.bundle/marker"
}

build_compat() { # lib-dir dylib-name [install-name]
  local dir=$1
  local name=$2
  local install_name=${3:-@rpath/$2}
  mkdir -p "$dir"
  cc -dynamiclib "$TMP/compat.c" -install_name "$install_name" -o "$dir/$name"
}

link_compat() { # out lib-dir link-name rpath...
  local out=$1
  local libdir=$2
  local linkname=$3
  shift 3
  local rpaths=()
  local rpath
  for rpath in "$@"; do
    rpaths+=(-Wl,-rpath,"$rpath")
  done
  cc "$TMP/main.c" -L"$libdir" -l"$linkname" ${rpaths[@]+"${rpaths[@]}"} -o "$out"
}

# --- packaging helpers ------------------------------------------------------

package_ok() { # log-prefix build-dir staging tarball
  local log=$1
  shift
  if ! env -u DEVELOPER_DIR "$SCRIPT" "$@" >"$log.out" 2>"$log.err"; then
    sed 's/^/    /' "$log.err" >&2
    fail "packaging failed"
    return 1
  fi
}

package_fails() { # expected-status log-prefix [args...]
  local want=$1
  local log=$2
  shift 2
  local status=0
  env -u DEVELOPER_DIR "$SCRIPT" "$@" >"$log.out" 2>"$log.err" || status=$?
  if [ "$status" -ne "$want" ]; then
    fail "expected package-release.sh to exit $want, got $status"
    sed 's/^/    /' "$log.err" >&2
    return 1
  fi
}

unpack() { # tarball dest
  mkdir -p "$2"
  if ! tar xzf "$1" -C "$2"; then
    fail "could not unpack $(basename "$1")"
    return 1
  fi
}

rpaths_of() {
  otool -l "$1" | awk '
    $1 == "cmd" && $2 == "LC_RPATH" { in_rpath = 1; next }
    in_rpath && $1 == "path" {
      sub(/^[[:space:]]*path /, "")
      sub(/ \(offset [0-9]+\)$/, "")
      print
      in_rpath = 0
    }
  '
}

assert_rpaths() { # binary expected...
  local bin=$1
  shift
  local actual expected
  actual=$(rpaths_of "$bin" | sort)
  if [ "$#" -eq 0 ]; then
    expected=""
  else
    expected=$(printf '%s\n' "$@" | sort)
  fi
  if [ "$actual" != "$expected" ]; then
    local actual_line expected_line
    actual_line=$(rpaths_of "$bin" | tr '\n' ' ')
    expected_line=$(printf '%s\n' "$@" | tr '\n' ' ')
    fail "unexpected LC_RPATH entries: $actual_line (expected: $expected_line)"
  fi
}

assert_archive_layout() { # tarball staging-name
  local tarball=$1
  local stage=$2
  local listing
  listing=$(tar tzf "$tarball")
  grep -Fqx "$stage/Baguette" <<< "$listing" || fail "archive missing Baguette executable"
  grep -Fqx "$stage/Baguette_Baguette.bundle/marker" <<< "$listing" || fail "archive missing resource bundle"
}

assert_bundled_dylib() { # packaged-dir name
  [ -f "$1/$2" ] || fail "archive missing $2"
  [ ! -L "$1/$2" ] || fail "$2 should be a regular file, not a symlink"
}

assert_no_dylibs() { # tarball
  local listing found
  if ! listing=$(tar tzf "$1"); then
    fail "could not list $(basename "$1")"
    return 1
  fi
  found=$(printf '%s\n' "$listing" | grep '\.dylib$' || true)
  [ -z "$found" ] || fail "archive unexpectedly contains: $found"
}

assert_codesign() {
  if ! codesign --verify --strict "$1" >/dev/null 2>&1; then
    fail "codesign --verify --strict failed for $(basename "$1")"
  fi
}

assert_runs() { # binary expected-output
  local out
  if ! out=$("$1" 2>"$TMP/run.err"); then
    sed 's/^/    /' "$TMP/run.err" >&2
    fail "packaged binary failed to execute"
    return 1
  fi
  [ "$out" = "$2" ] || fail "unexpected binary output: $out"
}

assert_does_not_run() { # binary
  # The inner shell reports the expected dyld abort on its own stderr; running
  # the check through it keeps that expected noise out of the test output.
  if bash -c '"$1" >/dev/null 2>&1' _ "$1" >/dev/null 2>&1; then
    fail "binary ran without its bundled dylib"
  fi
}

# --- cases ------------------------------------------------------------------

case_strong_build_host_rpath() {
  echo "case: bundles a strong @rpath dylib from a build-host LC_RPATH, strips" \
    "that LC_RPATH, and runs after the build host is gone"
  write_sources
  local build_host="$TMP/ci-runner/swift-6.2/macosx"
  local build="$TMP/build"
  new_build_dir "$build"
  # Fixture-only name: a real libswiftCompatibility*.dylib name would resolve to
  # the OS copy via /usr/lib/swift on macOS 26+ runners instead of the bundle.
  # The build-host entry is a symlink so the archive must carry the dereferenced
  # file.
  build_compat "$build_host" libbaguettePackagingCompat.1.dylib @rpath/libbaguettePackagingCompat.dylib
  ln -s libbaguettePackagingCompat.1.dylib "$build_host/libbaguettePackagingCompat.dylib"
  link_compat "$build/Baguette" "$build_host" baguettePackagingCompat \
    /usr/lib/swift @loader_path "$build_host"
  cp "$build/Baguette" "$TMP/original"

  local stage="$TMP/staging/baguette-v0.0.0-macOS-arm64"
  mkdir -p "$stage"
  echo stale > "$stage/stale.txt"
  local tarball="$TMP/release/baguette_v0.0.0_macOS_arm64.tar.gz"
  package_ok "$TMP/package" "$build" "$stage" "$tarball" || return 0

  [ ! -e "$stage/stale.txt" ] || fail "packaging kept a stale staging directory"
  cmp -s "$build/Baguette" "$TMP/original" || fail "packaging modified the binary in the build directory"

  # Delete the build-host toolchain directory so the extracted binary can only
  # succeed by loading @loader_path/libbaguettePackagingCompat.dylib from the archive.
  rm -rf "$TMP/ci-runner"
  local unpacked="$TMP/unpacked"
  unpack "$tarball" "$unpacked" || return 0
  local packaged="$unpacked/baguette-v0.0.0-macOS-arm64"
  assert_archive_layout "$tarball" baguette-v0.0.0-macOS-arm64
  assert_bundled_dylib "$packaged" libbaguettePackagingCompat.dylib
  assert_rpaths "$packaged/Baguette" /usr/lib/swift @loader_path
  assert_codesign "$packaged/Baguette"
  assert_runs "$packaged/Baguette" "ok:42" || return 0

  # Negative control: without the bundled copy nothing else can satisfy the load.
  mv "$packaged/libbaguettePackagingCompat.dylib" "$TMP/bundled.bak"
  assert_does_not_run "$packaged/Baguette"
}

case_adds_loader_path() {
  echo "case: adds @loader_path when the release binary has none, so the bundled dylib resolves"
  write_sources
  local build_host="$TMP/build-host"
  local build="$TMP/build"
  new_build_dir "$build"
  build_compat "$build_host" libbaguetteLoaderPathCompat.dylib
  link_compat "$build/Baguette" "$build_host" baguetteLoaderPathCompat \
    /usr/lib/swift "$build_host"

  local stage="$TMP/staging/baguette-v0.0.0-macOS-arm64"
  local tarball="$TMP/release/loader-path.tar.gz"
  package_ok "$TMP/package" "$build" "$stage" "$tarball" || return 0

  rm -rf "$build_host"
  local unpacked="$TMP/unpacked"
  unpack "$tarball" "$unpacked" || return 0
  local packaged="$unpacked/baguette-v0.0.0-macOS-arm64"
  assert_bundled_dylib "$packaged" libbaguetteLoaderPathCompat.dylib
  assert_rpaths "$packaged/Baguette" /usr/lib/swift @loader_path
  assert_runs "$packaged/Baguette" "ok:42"
}

case_build_dir_fallback() {
  echo "case: resolves a strong @rpath dylib from the build directory when no LC_RPATH has it"
  write_sources
  local link="$TMP/link"
  local build="$TMP/build"
  new_build_dir "$build"
  build_compat "$link" libbaguetteBuildDirCompat.dylib
  link_compat "$build/Baguette" "$link" baguetteBuildDirCompat "$link"
  mv "$link/libbaguetteBuildDirCompat.dylib" "$build/libbaguetteBuildDirCompat.dylib"

  local stage="$TMP/staging/baguette-v0.0.0-macOS-arm64"
  local tarball="$TMP/release/build-dir.tar.gz"
  package_ok "$TMP/package" "$build" "$stage" "$tarball" || return 0

  rm -rf "$link"
  local unpacked="$TMP/unpacked"
  unpack "$tarball" "$unpacked" || return 0
  local packaged="$unpacked/baguette-v0.0.0-macOS-arm64"
  assert_bundled_dylib "$packaged" libbaguetteBuildDirCompat.dylib
  assert_rpaths "$packaged/Baguette" @loader_path
  assert_runs "$packaged/Baguette" "ok:42"
}

case_developer_dir_fallback() {
  echo "case: resolves a strong @rpath dylib from the Xcode toolchain via DEVELOPER_DIR"
  write_sources
  local dev
  dev=$(env -u DEVELOPER_DIR /usr/bin/xcode-select -p)
  if [ ! -x "$dev/Toolchains/XcodeDefault.xctoolchain/usr/bin/otool" ]; then
    fail "this case needs a full Xcode install; xcode-select -p is $dev"
    return 0
  fi

  # A fake developer directory that borrows the real tool binaries but holds
  # the fixture dylib in its Swift toolchain, like libswiftCompatibilitySpan.
  local fake="$TMP/dev/Xcode.app/Contents/Developer"
  mkdir -p "$fake/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift-6.2/macosx"
  ln -s "$dev/usr" "$fake/usr"
  ln -s "$dev/Platforms" "$fake/Platforms"
  ln -s "$dev/Toolchains/XcodeDefault.xctoolchain/usr/bin" "$fake/Toolchains/XcodeDefault.xctoolchain/usr/bin"
  ln -s "$dev/../Info.plist" "$TMP/dev/Xcode.app/Contents/Info.plist"
  ln -s "$dev/../version.plist" "$TMP/dev/Xcode.app/Contents/version.plist"

  local link="$TMP/link"
  local build="$TMP/build"
  new_build_dir "$build"
  build_compat "$link" libbaguetteToolchainCompat.dylib
  link_compat "$build/Baguette" "$link" baguetteToolchainCompat "$link"
  mv "$link/libbaguetteToolchainCompat.dylib" \
    "$fake/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift-6.2/macosx/"

  local stage="$TMP/staging/baguette-v0.0.0-macOS-arm64"
  local tarball="$TMP/release/toolchain.tar.gz"
  if ! env DEVELOPER_DIR="$fake" "$SCRIPT" "$build" "$stage" "$tarball" >"$TMP/package.out" 2>"$TMP/package.err"; then
    sed 's/^/    /' "$TMP/package.err" >&2
    fail "packaging failed"
    return 0
  fi

  rm -rf "$link" "$TMP/dev"
  local unpacked="$TMP/unpacked"
  unpack "$tarball" "$unpacked" || return 0
  local packaged="$unpacked/baguette-v0.0.0-macOS-arm64"
  assert_bundled_dylib "$packaged" libbaguetteToolchainCompat.dylib
  assert_rpaths "$packaged/Baguette" @loader_path
  assert_runs "$packaged/Baguette" "ok:42"
}

case_weak_missing_dependency() {
  echo "case: leaves an unresolvable weak @rpath dependency out of the archive instead of failing"
  write_sources
  local link="$TMP/link"
  local build="$TMP/build"
  new_build_dir "$build"
  build_compat "$link" libbaguetteWeakCompat.dylib
  cc "$TMP/main.c" -L"$link" -weak-lbaguetteWeakCompat \
    -Wl,-rpath,/usr/lib/swift -Wl,-rpath,"$link" -o "$build/Baguette"
  rm "$link/libbaguetteWeakCompat.dylib"

  local stage="$TMP/staging/baguette-v0.0.0-macOS-arm64"
  local tarball="$TMP/release/weak.tar.gz"
  package_ok "$TMP/package" "$build" "$stage" "$tarball" || return 0
  assert_no_dylibs "$tarball"

  local unpacked="$TMP/unpacked"
  unpack "$tarball" "$unpacked" || return 0
  assert_rpaths "$unpacked/baguette-v0.0.0-macOS-arm64/Baguette" /usr/lib/swift
}

case_strong_missing_dependency() {
  echo "case: fails loudly when a strong @rpath dependency cannot be resolved"
  write_sources
  local link="$TMP/link"
  local build="$TMP/build"
  new_build_dir "$build"
  build_compat "$link" libbaguetteMissingCompat.dylib
  link_compat "$build/Baguette" "$link" baguetteMissingCompat /usr/lib/swift "$link"
  rm "$link/libbaguetteMissingCompat.dylib"

  local tarball="$TMP/release/missing.tar.gz"
  package_fails 1 "$TMP/package" "$build" "$TMP/staging/missing" "$tarball" || return 0
  grep -Fq "unable to locate required @rpath/libbaguetteMissingCompat.dylib" "$TMP/package.err" \
    || fail "missing-dependency error does not name the dylib: $(cat "$TMP/package.err")"
  [ ! -e "$tarball" ] || fail "packaging wrote a tarball despite the missing dependency"
}

case_unsupported_dependency_path() {
  echo "case: refuses an @rpath dependency that points outside the archive root"
  write_sources
  local link="$TMP/link"
  local build="$TMP/build"
  new_build_dir "$build"
  build_compat "$link" libbaguetteNestedCompat.dylib \
    @rpath/nested/libbaguetteNestedCompat.dylib
  link_compat "$build/Baguette" "$link" baguetteNestedCompat "$link"

  package_fails 1 "$TMP/package" "$build" "$TMP/staging/nested" "$TMP/release/nested.tar.gz" || return 0
  grep -Fq "unsupported @rpath dependency path: @rpath/nested/libbaguetteNestedCompat.dylib" "$TMP/package.err" \
    || fail "nested-dependency error does not name the path: $(cat "$TMP/package.err")"
}

case_no_rpath_dependencies() {
  echo "case: leaves a binary with no @rpath dependencies and no build-host LC_RPATHs byte-identical"
  write_sources
  local build="$TMP/build"
  new_build_dir "$build"
  cc "$TMP/plain.c" -o "$build/Baguette"
  cp "$build/Baguette" "$TMP/original"

  local stage="$TMP/staging/baguette-v0.0.0-macOS-arm64"
  local tarball="$TMP/release/plain.tar.gz"
  package_ok "$TMP/package" "$build" "$stage" "$tarball" || return 0

  cmp -s "$stage/Baguette" "$TMP/original" || fail "packaging rewrote a binary it did not need to change"
  assert_rpaths "$stage/Baguette"
  assert_no_dylibs "$tarball"
  assert_codesign "$stage/Baguette"

  local unpacked="$TMP/unpacked"
  unpack "$tarball" "$unpacked" || return 0
  assert_runs "$unpacked/baguette-v0.0.0-macOS-arm64/Baguette" "ok:plain"
}

case_input_validation() {
  echo "case: rejects a wrong argument count and a missing binary or resource bundle"
  write_sources
  local build="$TMP/build"
  new_build_dir "$build"
  cc "$TMP/plain.c" -o "$build/Baguette"

  package_fails 2 "$TMP/usage" || return 0
  grep -Fq "Usage:" "$TMP/usage.err" || fail "no usage message for a wrong argument count"

  package_fails 2 "$TMP/usage2" "$build" "$TMP/staging/usage2" || return 0

  local no_bin="$TMP/no-bin"
  mkdir -p "$no_bin/Baguette_Baguette.bundle"
  package_fails 1 "$TMP/no-bin" "$no_bin" "$TMP/staging/no-bin" "$TMP/release/no-bin.tar.gz" || return 0
  grep -Fq "missing release binary" "$TMP/no-bin.err" || fail "no missing-binary error"
  [ ! -e "$TMP/release/no-bin.tar.gz" ] || fail "tarball written without a binary"

  local no_bundle="$TMP/no-bundle"
  mkdir -p "$no_bundle"
  cp "$build/Baguette" "$no_bundle/Baguette"
  package_fails 1 "$TMP/no-bundle" "$no_bundle" "$TMP/staging/no-bundle" "$TMP/release/no-bundle.tar.gz" || return 0
  grep -Fq "missing resource bundle" "$TMP/no-bundle.err" || fail "no missing-bundle error"
  [ ! -e "$TMP/release/no-bundle.tar.gz" ] || fail "tarball written without a resource bundle"
}

# --- driver -----------------------------------------------------------------

CASES="
strong_build_host_rpath
adds_loader_path
build_dir_fallback
developer_dir_fallback
weak_missing_dependency
strong_missing_dependency
unsupported_dependency_path
no_rpath_dependencies
input_validation
"

if [ "${1:-}" = "--case" ]; then
  [ "$#" -eq 2 ] || { echo "usage: $0 --case <name>" >&2; exit 2; }
  if ! declare -F "case_$2" >/dev/null; then
    echo "unknown case: $2" >&2
    exit 2
  fi
  TMP=$(mktemp -d)
  trap 'rm -rf "$TMP"' EXIT
  trap 'echo "  ERROR: line $LINENO: $BASH_COMMAND" >&2' ERR
  "case_$2"
  [ "$FAILURES" -eq 0 ] || exit 1
  exit 0
fi

FAILED=0
for name in $CASES; do
  if "$0" --case "$name"; then
    :
  else
    FAILED=$((FAILED + 1))
  fi
done

if [ "$FAILED" -ne 0 ]; then
  echo "FAILED ($FAILED case(s))" >&2
  exit 1
fi
echo "PASS: package-release tests"
