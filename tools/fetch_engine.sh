#!/bin/zsh
# fetch_engine.sh - copies the jinsb engine (pinned commit) into the paths the Xcode project expects.
# Files already in jinsb/ (the Wipe sources) are never overwritten.
set -e
cd "$(dirname "$0")/.."
COMMIT=ef64bc1da0b5a7c4dfd2688b069d7d4484129487
URL="https://codeload.github.com/34306/jinsb/tar.gz/$COMMIT"
rm -rf .engine && mkdir -p .engine
echo "fetching jinsb engine $COMMIT"
curl -fsSL "$URL" -o .engine/jinsb.tar.gz
tar xzf .engine/jinsb.tar.gz -C .engine --strip-components=1
for f in Bridge.h Bridge.m Hook.m Inject.h Inject.m Kernel.h Kernel.m Pump.h Pump.m RLLocalClasses.h RLTweak.h TweakRT.m substrate.h; do
  cp ".engine/jinsb/$f" "jinsb/$f"
done
rm -rf jinsb/AppEngine jinsb/terminus jinsb.xcodeproj
cp -R .engine/jinsb/AppEngine jinsb/AppEngine
cp -R .engine/jinsb/terminus jinsb/terminus
cp -R .engine/jinsb.xcodeproj jinsb.xcodeproj
mkdir -p tools
cp .engine/tools/make_fat.sh tools/make_fat.sh 2>/dev/null || true
chmod +x tools/make_fat.sh 2>/dev/null || true
# Wipe has no storyboards and no asset catalog: drop those generated Info.plist keys and icon settings.
/usr/bin/sed -i '' -E '/INFOPLIST_KEY_UIMainStoryboardFile|INFOPLIST_KEY_UILaunchStoryboardName|ASSETCATALOG_COMPILER_/d' jinsb.xcodeproj/project.pbxproj
echo "engine ready ($COMMIT)"
