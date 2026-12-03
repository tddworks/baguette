#!/bin/bash
# Package the release binary, resource bundle, and any @rpath Swift
# compatibility dylibs (such as libswiftCompatibilitySpan.dylib on macOS 15),
# strip build-host-only LC_RPATH entries, re-sign ad-hoc, and archive the
# staging directory.
#
# Usage: scripts/package-release.sh <build-dir> <staging-dir> <output-tarball>

set -euo pipefail

if [ "$#" -ne 3 ]; then
  echo "Usage: $0 <build-dir> <staging-dir> <output-tarball>" >&2
  exit 2
fi

BUILD_DIR=$1
STAGING=$2
TARBALL=$3

SRC_BIN="$BUILD_DIR/Baguette"
SRC_BUNDLE="$BUILD_DIR/Baguette_Baguette.bundle"

if [ ! -f "$SRC_BIN" ]; then
  echo "error: missing release binary: $SRC_BIN" >&2
  exit 1
fi
if [ ! -d "$SRC_BUNDLE" ]; then
  echo "error: missing resource bundle: $SRC_BUNDLE" >&2
  exit 1
fi

rm -rf "$STAGING"
mkdir -p "$STAGING"
cp "$SRC_BIN" "$STAGING/Baguette"
# Resource bundle holds Sources/Baguette/Resources/Web for `serve`.
# Must sit next to the executable at runtime.
cp -R "$SRC_BUNDLE" "$STAGING/Baguette_Baguette.bundle"

BIN="$STAGING/Baguette"

OTOOL_LOAD=$(otool -l "$BIN")
OTOOL_LIBS=$(otool -L "$BIN")

RPATHS=()
while IFS= read -r line; do
  [ -n "$line" ] && RPATHS+=("$line")
done < <(
  printf '%s\n' "$OTOOL_LOAD" | awk '
    $1 == "cmd" && $2 == "LC_RPATH" { in_rpath = 1; next }
    in_rpath && $1 == "path" {
      sub(/^[[:space:]]*path /, "")
      sub(/ \(offset [0-9]+\)$/, "")
      print
      in_rpath = 0
    }
  '
)

resolve_rpath_dylib() {
  local name=$1
  local rpath
  for rpath in ${RPATHS[@]+"${RPATHS[@]}"}; do
    case "$rpath" in
      /usr/lib/swift|@loader_path|@executable_path|@loader_path/*|@executable_path/*)
        continue
        ;;
    esac
    if [ -f "$rpath/$name" ]; then
      printf '%s\n' "$rpath/$name"
      return 0
    fi
  done

  if [ -f "$BUILD_DIR/$name" ]; then
    printf '%s\n' "$BUILD_DIR/$name"
    return 0
  fi

  local dev_dir="${DEVELOPER_DIR:-}"
  if [ -z "$dev_dir" ]; then
    dev_dir=$(/usr/bin/xcode-select -p 2>/dev/null || true)
  fi
  if [ -n "$dev_dir" ]; then
    local candidate
    for candidate in \
      "$dev_dir/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift-6.2/macosx/$name" \
      "$dev_dir"/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift-*/macosx/"$name"; do
      if [ -f "$candidate" ]; then
        printf '%s\n' "$candidate"
        return 0
      fi
    done
  fi

  return 1
}

BUNDLED_ANY=0
while IFS=$'\t' read -r dep_name dep_strength; do
  [ -n "$dep_name" ] || continue
  case "$dep_name" in
    */*|.|..)
      echo "error: unsupported @rpath dependency path: @rpath/$dep_name" >&2
      exit 1
      ;;
  esac
  if found=$(resolve_rpath_dylib "$dep_name"); then
    cp -L "$found" "$STAGING/$dep_name"
    chmod 755 "$STAGING/$dep_name"
    BUNDLED_ANY=1
  elif [ "$dep_strength" = "strong" ]; then
    echo "error: unable to locate required @rpath/$dep_name for release packaging" >&2
    exit 1
  fi
done < <(
  printf '%s\n' "$OTOOL_LIBS" | awk '
    NR == 1 { next }
    /^[[:space:]]+@rpath\// {
      strength = (/, weak\)/ ? "weak" : "strong")
      sub(/^[[:space:]]+@rpath\//, "")
      sub(/ \(compatibility version .*$/, "")
      print $0 "\t" strength
    }
  '
)

MODIFIED=0
HAS_LOADER_PATH=0
for rpath in ${RPATHS[@]+"${RPATHS[@]}"}; do
  case "$rpath" in
    /usr/lib/swift)
      ;;
    @loader_path)
      HAS_LOADER_PATH=1
      ;;
    *)
      install_name_tool -delete_rpath "$rpath" "$BIN"
      MODIFIED=1
      ;;
  esac
done

if [ "$BUNDLED_ANY" -eq 1 ] && [ "$HAS_LOADER_PATH" -eq 0 ]; then
  install_name_tool -add_rpath "@loader_path" "$BIN"
  MODIFIED=1
fi

if [ "$MODIFIED" -eq 1 ]; then
  codesign --force --sign - "$BIN"
  codesign --verify --strict "$BIN"
fi

mkdir -p "$(dirname "$TARBALL")"
COPYFILE_DISABLE=1 tar czf "$TARBALL" -C "$(dirname "$STAGING")" "$(basename "$STAGING")"
