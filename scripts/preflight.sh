#!/bin/sh
# Checks what App Store Connect rejects a build for, before any upload: icon, privacy manifest,
# export compliance, usage strings and version numbers.
#   scripts/preflight.sh                  builds an unsigned iOS Release app, then checks it
#   PLATFORM=macos scripts/preflight.sh   the same for the Mac app
#   scripts/preflight.sh Some.xcarchive   checks an archive (or a .app) you already have, iOS or Mac
# BUILD_NUMBER sets CURRENT_PROJECT_VERSION for the build, so no file is edited.
set -eu
cd "$(dirname "$0")/.."

fail=0
bad() { echo "FAIL: $1"; fail=1; }
ok() { echo "ok:   $1"; }

target="${1:-}"
if [ -z "$target" ]; then
  DD="${DERIVED_DATA:-build/dd-preflight}"
  if [ "${PLATFORM:-ios}" = macos ]; then
    destination='generic/platform=macOS'; products=Release
  else
    destination='generic/platform=iOS'; products=Release-iphoneos
  fi
  echo "== Building $destination Release (unsigned)"
  xcodebuild -quiet -project ShowRecorder.xcodeproj -scheme ShowRecorder -configuration Release \
    -destination "$destination" -derivedDataPath "$DD" CODE_SIGNING_ALLOWED=NO \
    ${BUILD_NUMBER:+CURRENT_PROJECT_VERSION="$BUILD_NUMBER"} build
  target="$DD/Build/Products/$products/ShowRecorder.app"
fi
case "$target" in
  *.xcarchive) app=$(ls -d "$target"/Products/Applications/*.app | head -n 1) ;;
  *) app="$target" ;;
esac
[ -d "$app" ] || { echo "No app found at $target"; exit 2; }
echo "== Checking $app"

# A Mac app keeps its Info.plist and resources under Contents/.
if [ -f "$app/Contents/Info.plist" ]; then
  mac=1; plist="$app/Contents/Info.plist"; resources="$app/Contents/Resources"
else
  mac=0; plist="$app/Info.plist"; resources="$app"
fi
read_key() { /usr/libexec/PlistBuddy -c "Print :$1" "$plist" 2>/dev/null || true; }

version=$(read_key CFBundleShortVersionString)
build=$(read_key CFBundleVersion)
case "$version" in ''|*'$('*) bad "CFBundleShortVersionString is '$version'" ;; *) ok "version $version" ;; esac
if echo "$build" | grep -Eq '^[0-9]+(\.[0-9]+){0,2}$'; then ok "build number $build"; else bad "CFBundleVersion is '$build' (must be 1 to 3 dot-separated whole numbers)"; fi

compliance=$(read_key ITSAppUsesNonExemptEncryption)
if [ "$compliance" = "false" ] || [ "$compliance" = "true" ]; then
  ok "ITSAppUsesNonExemptEncryption = $compliance"
else
  bad "ITSAppUsesNonExemptEncryption is missing from Info.plist"
fi

for key in NSMicrophoneUsageDescription NSLocalNetworkUsageDescription; do
  [ -n "$(read_key $key)" ] && ok "$key present" || bad "$key is missing"
done

# The link to and from SoundcheckPlayer: our own URL scheme, and the one scheme we may ask canOpenURL about.
/usr/libexec/PlistBuddy -c 'Print :CFBundleURLTypes' "$plist" 2>/dev/null | grep -q 'showrecorder' \
  && ok "CFBundleURLTypes registers showrecorder" || bad "CFBundleURLTypes does not register the showrecorder scheme"
/usr/libexec/PlistBuddy -c 'Print :LSApplicationQueriesSchemes' "$plist" 2>/dev/null | grep -q 'soundcheckplayer' \
  && ok "LSApplicationQueriesSchemes lists soundcheckplayer" || bad "LSApplicationQueriesSchemes does not list soundcheckplayer"

manifest="$resources/PrivacyInfo.xcprivacy"
if [ -f "$manifest" ]; then
  plutil -lint "$manifest" >/dev/null && ok "privacy manifest is valid" || bad "privacy manifest is not a valid plist"
  [ "$(/usr/libexec/PlistBuddy -c 'Print :NSPrivacyAccessedAPITypes' "$manifest" 2>/dev/null | grep -c NSPrivacyAccessedAPIType)" -gt 0 ] \
    && ok "privacy manifest declares required-reason APIs" || bad "privacy manifest declares no required-reason APIs"
else
  bad "PrivacyInfo.xcprivacy is not in the app bundle"
fi

if [ $mac = 1 ]; then
  if [ -n "$(read_key CFBundleIconName)" ] && [ -f "$resources/Assets.car" ]; then
    ok "Mac app icon compiled into Assets.car"
  else
    bad "no compiled Mac app icon (CFBundleIconName or Assets.car missing)"
  fi
  # The Mac App Store refuses an upload without a category or without the App Sandbox.
  [ -n "$(read_key LSApplicationCategoryType)" ] && ok "LSApplicationCategoryType = $(read_key LSApplicationCategoryType)" \
    || bad "LSApplicationCategoryType is missing (the Mac App Store needs it)"
  # Every @rpath framework must resolve from the main binary's LC_RPATH entries; the iOS layout's
  # @executable_path/Frameworks found nothing in a Mac app, which crashed at launch (Sentry.framework, #1354).
  if python3 scripts/check_rpaths.py "$app"; then ok "every @rpath framework resolves from the app's LC_RPATH entries"; else bad "the Mac app can't find its frameworks at launch (see above)"; fi
  # An unsigned build is still ad hoc (linker) signed on Apple silicon, with no entitlements.
  if codesign -dvv "$app" 2>&1 | grep -q '^Authority='; then
    codesign -d --entitlements - --xml "$app" 2>/dev/null | grep -q 'com.apple.security.app-sandbox</key><true/>' \
      && ok "signed with the App Sandbox" || bad "signed without com.apple.security.app-sandbox"
    # The Find Mixers scan receives mixer replies on a UDP socket; the sandbox blocks that without network.server (#1471).
    codesign -d --entitlements - --xml "$app" 2>/dev/null | grep -q 'com.apple.security.network.server</key><true/>' \
      && ok "signed with network.server (Find Mixers can receive)" || bad "signed without com.apple.security.network.server"
  else
    echo "skip: App Sandbox check (the app is not signed)"
  fi
elif /usr/libexec/PlistBuddy -c 'Print :CFBundleIcons:CFBundlePrimaryIcon' "$plist" >/dev/null 2>&1 && [ -f "$app/Assets.car" ]; then
  ok "app icon compiled into Assets.car"
else
  bad "no compiled app icon (CFBundleIcons or Assets.car missing)"
fi

# The iPhone app embeds the Live Activity extension (#136): App Store Connect refuses an extension whose
# version or build number differs from the app's, or one without its extension point.
if [ $mac = 0 ]; then
  appex="$app/PlugIns/ShowRecorderLiveActivity.appex"
  if [ -d "$appex" ]; then
    read_appex() { /usr/libexec/PlistBuddy -c "Print :$1" "$appex/Info.plist" 2>/dev/null || true; }
    [ "$(read_appex CFBundleShortVersionString)" = "$version" ] && [ "$(read_appex CFBundleVersion)" = "$build" ] \
      && ok "Live Activity extension version matches the app" \
      || bad "Live Activity extension is $(read_appex CFBundleShortVersionString) ($(read_appex CFBundleVersion)), the app $version ($build)"
    [ "$(read_appex NSExtension:NSExtensionPointIdentifier)" = com.apple.widgetkit-extension ] \
      && ok "Live Activity extension is a WidgetKit extension" || bad "Live Activity extension has no WidgetKit extension point"
    [ "$(read_key NSSupportsLiveActivities)" = true ] && ok "NSSupportsLiveActivities = true" || bad "NSSupportsLiveActivities is missing from Info.plist"
  else
    bad "the Live Activity extension is not in the app (PlugIns/ShowRecorderLiveActivity.appex)"
  fi
elif [ -d "$app/Contents/PlugIns/ShowRecorderLiveActivity.appex" ]; then
  bad "the Mac app embeds the Live Activity extension (it's iPhone only)"
fi

# The iPhone app embeds the Apple Watch remote (#100): App Store Connect refuses a watch app whose version or build
# differs from the app's, or one that doesn't name the iPhone app as its companion.
if [ $mac = 0 ]; then
  watch="$app/Watch/ShowRecorderWatch.app"
  if [ -d "$watch" ]; then
    read_watch() { /usr/libexec/PlistBuddy -c "Print :$1" "$watch/Info.plist" 2>/dev/null || true; }
    [ "$(read_watch CFBundleShortVersionString)" = "$version" ] && [ "$(read_watch CFBundleVersion)" = "$build" ] \
      && ok "watch app version matches the app" \
      || bad "watch app is $(read_watch CFBundleShortVersionString) ($(read_watch CFBundleVersion)), the app $version ($build)"
    [ "$(read_watch WKCompanionAppBundleIdentifier)" = "$(read_key CFBundleIdentifier)" ] \
      && ok "watch app's companion is this app" || bad "watch app's WKCompanionAppBundleIdentifier isn't $(read_key CFBundleIdentifier)"
    [ "$(read_watch WKApplication)" = true ] && ok "watch app is a single-target watch app (WKApplication)" \
      || bad "watch app has no WKApplication = true"
  else
    bad "the watch app is not in the app (Watch/ShowRecorderWatch.app)"
  fi
elif [ -d "$app/Contents/Watch" ]; then
  bad "the Mac app embeds a watch app (it's iPhone only)"
fi

# Every framework in an archive needs its dSYM, matched by UUID, or App Store Connect warns "Upload Symbols
# Failed" and crashes inside it can't be symbolicated (Sentry.framework, v1.3.2). Only an archive has dSYMs.
case "$target" in
  *.xcarchive)
    if [ "$mac" = 1 ]; then frameworks="$app/Contents/Frameworks"; else frameworks="$app/Frameworks"; fi
    dsym_uuids=$(find "$target/dSYMs" -name '*.dSYM' -exec dwarfdump --uuid {} \; 2>/dev/null | awk '{print $2}')
    for fw in "$frameworks"/*.framework; do
      [ -d "$fw" ] || continue
      name=$(basename "$fw" .framework)
      binary="$fw/$name"; [ -f "$binary" ] || binary="$fw/Versions/A/$name"
      missing=""
      for uuid in $(dwarfdump --uuid "$binary" 2>/dev/null | awk '{print $2}'); do
        echo "$dsym_uuids" | grep -qx "$uuid" || missing="$missing $uuid"
      done
      [ -z "$missing" ] && ok "$name.framework has its dSYM" || bad "$name.framework has no dSYM in the archive for:$missing"
    done
    ;;
esac

# The 1024 px App Store icons (the app's, and the watch app's) must be square and have no transparency.
for icon in App/Assets.xcassets/AppIcon.appiconset/icon-ios-1024.png Watch/Assets.xcassets/AppIcon.appiconset/icon-watch-1024.png; do
  name=$(basename "$icon")
  w=$(sips -g pixelWidth "$icon" | awk '/pixelWidth/ {print $2}')
  h=$(sips -g pixelHeight "$icon" | awk '/pixelHeight/ {print $2}')
  alpha=$(sips -g hasAlpha "$icon" | awk '/hasAlpha/ {print $2}')
  [ "$w" = 1024 ] && [ "$h" = 1024 ] && ok "$name is 1024x1024" || bad "$name is ${w}x${h}, needs 1024x1024"
  [ "$alpha" = "no" ] && ok "$name has no transparency" || bad "$name has an alpha channel"
done

[ "$fail" = 0 ] && echo "== Preflight passed" || { echo "== Preflight failed"; exit 1; }
