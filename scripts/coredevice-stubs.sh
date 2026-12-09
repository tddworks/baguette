#!/usr/bin/env bash
# Regenerates the text stubs baguette links CoreDevice and UniversalHID
# against (Sources/CoreDevice/Stubs), so a Mac without them builds the same
# binary as one with them (issue #206). Run it on a Mac that has CoreDevice
# after binding a new symbol with @_silgen_name: the link fails on an
# unlisted one, everywhere.
#
# A stub lists every @_silgen_name in Sources/CoreDevice, plus the async
# function pointer (…Tu) of each one the framework exports, under the
# framework's real install name, so dyld loads the real one at run time.
set -euo pipefail

cd "$(dirname "$0")/.."
home=/Library/Developer/PrivateFrameworks/CoreDevice.framework/Versions/A
stubs=Sources/CoreDevice/Stubs
targets='[ arm64-macos, arm64e-macos, x86_64-macos ]'

names=$(grep -rhoE '@_silgen_name\("[^"]+"\)' Sources/CoreDevice \
    | sed -E 's/@_silgen_name\("(.*)"\)/\1/' | sort -u)

stub() { # module, install name, output
    local module=$1 install=$2 out=$3 exports symbols=()
    exports=$(xcrun nm -gU "$install" | awk '{print $NF}')
    for name in $(grep -E "^\\\$s[0-9]+$module" <<<"$names"); do
        grep -qxF "_$name" <<<"$exports" \
            || { echo "error: $module doesn't export $name" >&2; exit 1; }
        symbols+=("_$name")
        grep -qxF "_${name}Tu" <<<"$exports" && symbols+=("_${name}Tu")
    done
    mkdir -p "$(dirname "$out")"
    {
        echo '--- !tapi-tbd'
        echo 'tbd-version: 4'
        echo "targets: $targets"
        echo "install-name: '$install'"
        echo 'exports:'
        echo "  - targets: $targets"
        echo '    symbols: ['
        printf "      '%s',\n" "${symbols[@]}" | sed '$ s/,$//'
        echo '    ]'
        echo '...'
    } >"$out"
    echo "$out: ${#symbols[@]} symbols"
}

stub CoreDevice "$home/CoreDevice" \
    "$stubs/CoreDevice.framework/CoreDevice.tbd"
stub UniversalHID "$home/Frameworks/UniversalHID.framework/Versions/A/UniversalHID" \
    "$stubs/UniversalHID.framework/UniversalHID.tbd"
