#!/bin/bash
# Rebuild PhononCore.xcframework with on-device Core ML export (ptts_export_coreml):
# Gradium's xn-ptts v0.10.2 plus 0001-ptts-ffi-export-coreml.patch, built with their own script.
# Needs Rust (rustup) and Xcode. Output: PhononCore.xcframework.zip and its SwiftPM checksum.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
git clone --depth 1 --branch v0.10.2 https://github.com/gradium-ai/xn-ptts.git "$WORK/xn-ptts"
cd "$WORK/xn-ptts"
git apply "$HERE/0001-ptts-ffi-export-coreml.patch"
# Only the platforms the app ships on, without the speech-to-text kernels (`accelerate`, `kai`):
# the app does not use Graphon. Only those kernels need the deployment targets, and with
# MACOSX_DEPLOYMENT_TARGET set the procedural macros failed to load on macOS 27.
perl -0pi -e 's/TARGETS=\(.*?\)/TARGETS=(aarch64-apple-ios aarch64-apple-ios-sim aarch64-apple-darwin)/s;
  s/ --features "\$FEATURES"//; s/^export IPHONEOS_DEPLOYMENT_TARGET=.*\n//m' ios/build-xcframework.sh
grep -q '^TARGETS=(aarch64-apple-ios aarch64-apple-ios-sim aarch64-apple-darwin)$' ios/build-xcframework.sh
# Upstream's script builds for each platform's default CPU (`RUSTFLAGS=""`), never for the Mac
# running it: 0.4.1 did, and its LDAPUR instructions crashed Phonon on an A12X iPad (build 80).
grep -q '^export RUSTFLAGS=""$' ios/build-xcframework.sh
./ios/build-xcframework.sh
"$HERE/check-ios-instructions.sh" ios/PhononTTS/PhononCore.xcframework/ios-arm64/libptts_ffi.a
cp ios/PhononTTS/PhononCore.xcframework.zip "$HERE/"
echo "checksum: $(swift package compute-checksum "$HERE/PhononCore.xcframework.zip")"
