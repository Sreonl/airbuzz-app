#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
output="$root/build/core-ios"
jobs="$(sysctl -n hw.ncpu)"

mkdir -p "$root/build/tmp"
export TMPDIR="$root/build/tmp/"

flags="-O3 -DNDEBUG -g0 -ffunction-sections -fdata-sections"

args=(
    -S "$root" -B "$output" -G Ninja
    -C "$root/Vendor/golden-gate/xp/config/profiles/macOS_cmdline.cmake"
    -DGG_CONFIG_MBEDTLS_VERSION=2
    -DGG_ENABLE_UNIT_TESTS=OFF
    -DGG_ENABLE_APPS=OFF
    -DGG_ENABLE_EXAMPLES=OFF
    -DGG_BUILD_SHARED_LIBRARY=OFF
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5
    -DCMAKE_BUILD_TYPE=Release
    -DCMAKE_C_FLAGS_RELEASE="$flags"
    -DCMAKE_CXX_FLAGS_RELEASE="$flags"
    -DCMAKE_INTERPROCEDURAL_OPTIMIZATION=ON
    -DCMAKE_SYSTEM_NAME=iOS
    -DCMAKE_OSX_SYSROOT=iphoneos
    -DCMAKE_OSX_ARCHITECTURES=arm64
    -DCMAKE_OSX_DEPLOYMENT_TARGET=27.2
)

# Cache de compilation si ccache est disponible
if command -v ccache >/dev/null; then
    args+=(-DCMAKE_C_COMPILER_LAUNCHER=ccache -DCMAKE_CXX_COMPILER_LAUNCHER=ccache)
fi

cmake "${args[@]}"
cmake --build "$output" --parallel "$jobs"

libraries=()
while IFS= read -r -d '' library; do
    libraries+=("$library")
done < <(find "$output" -name '*.a' ! -name libairbuzz.a -print0)

/usr/bin/libtool -static -no_warning_for_no_symbols \
    -o "$output/libairbuzz.a" "${libraries[@]}"
cp "$root/Core/ab_session.h" "$output/ab_session.h"
