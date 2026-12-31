#!/bin/zsh
# build.sh - fetches the jinsb engine (pinned commit) and builds Wipe for iOS (arm64e).
# Usage: TEAM=<apple team id> BID=<bundle id> ./build.sh
set -eo pipefail
cd "$(dirname "$0")"
./tools/fetch_engine.sh
xcodebuild -project jinsb.xcodeproj -target jinsb -configuration Debug -sdk iphoneos \
  CONFIGURATION_BUILD_DIR="$PWD/out" OBJROOT="$PWD/build/obj" SYMROOT="$PWD/build/sym" \
  DEVELOPMENT_TEAM=${TEAM:-76QDYF5NP6} PRODUCT_BUNDLE_IDENTIFIER=${BID:-com.example.wipe} ARCHS=arm64e ONLY_ACTIVE_ARCH=NO \
  -allowProvisioningUpdates build 2>&1 | grep -E " error:|BUILD (SUCCEEDED|FAILED)"
