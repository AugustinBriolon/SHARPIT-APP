#!/usr/bin/env bash
# The checks that gate main. The pre-push hook (scripts/pre-push.sh) runs all four; CI
# (.github/workflows/ci.yml) runs the build only, its runner being too small for a simulator:
#
#   scripts/check.sh build <udid> <derived-data>   one signed build for the tests and the launch
#   scripts/check.sh release <udid> <derived-data> the app compiled as Release, unsigned
#   scripts/check.sh launch <udid> <derived-data>  cold-launch the app five times
#   scripts/check.sh test <udid> <derived-data>    the whole unit suite, serial
#
# Run them in that order. The launch comes before the tests: xcodebuild shuts the simulator down
# some time after a test run, and a launch caught in that shutdown failed a push with
# « Unable to lookup in current state: Shutting Down ».
set -euo pipefail

step=$1
udid=$2
derived=$3
cd "$(git rev-parse --show-toplevel)"

case "$step" in
  build)
    # An unsigned app dies at launch on Clerk's Keychain (-34018): the simulator reads the
    # entitlements linked into the binary, so a signature added afterwards is not enough. Sign to
    # run locally, as Xcode does. The compilation cache is content-addressed: an output is reused
    # only for the exact inputs that produced it.
    set -o pipefail
    xcodebuild build-for-testing \
      -project SHARPIT-APP.xcodeproj -scheme SHARPIT-APP \
      -destination "id=$udid" -derivedDataPath "$derived" \
      -showBuildTimingSummary \
      COMPILATION_CACHE_ENABLE_CACHING=YES COMPILER_INDEX_STORE_ENABLE=NO \
      CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= PROVISIONING_PROFILE_SPECIFIER= \
      | tee xcodebuild.log | grep -E "error:|TEST BUILD (SUCCEEDED|FAILED)"
    sed -n '/Build Timing Summary/,/TEST BUILD/p' xcodebuild.log | head -25
    ;;
  release)
    # The build above is Debug: code a `#if DEBUG` leaves out of a Release archive — a demo screen
    # placed after the gallery's `#endif` — compiled here and broke the TestFlight archive of
    # 3fefcfe (2026-12-04). Compile only, unoptimised, into its own products: what is checked is
    # what the Release configuration includes, not how fast it runs.
    set -o pipefail
    xcodebuild build \
      -project SHARPIT-APP.xcodeproj -scheme SHARPIT-APP -configuration Release \
      -destination "id=$udid" -derivedDataPath "$derived-release" \
      COMPILATION_CACHE_ENABLE_CACHING=YES COMPILER_INDEX_STORE_ENABLE=NO \
      SWIFT_OPTIMIZATION_LEVEL=-Onone SWIFT_COMPILATION_MODE=singlefile ONLY_ACTIVE_ARCH=YES \
      CODE_SIGNING_ALLOWED=NO \
      | tee xcodebuild-release.log | grep -E "error:|BUILD (SUCCEEDED|FAILED)"
    ;;
  launch)
    # Unit tests never cold-launch the app: a crash at launch only shows when it is opened.
    scripts/smoke-launch.sh "$udid" "$derived/Build/Products/Debug-iphonesimulator/SharpIt.app"
    ;;
  test)
    # Serial: parallel runners once killed the simulator mid-suite.
    set -o pipefail
    xcodebuild test-without-building \
      -project SHARPIT-APP.xcodeproj -scheme SHARPIT-APP \
      -destination "id=$udid" -derivedDataPath "$derived" \
      -parallel-testing-enabled NO \
      | perl -MPOSIX -pe 'BEGIN { $| = 1 } print strftime("%H:%M:%S ", gmtime)' \
      | tee tests.log | grep -E "error:|✘|Test run with|TEST EXECUTE (SUCCEEDED|FAILED)"
    ;;
  *)
    echo "usage: scripts/check.sh build|release|launch|test <udid> <derived-data>" >&2
    exit 2
    ;;
esac
