#!/bin/bash
# Build the signed release APK -> build/Sunnyside.apk  (keystore lives outside the repo)
# Needs GODOT_ANDROID_KEYSTORE_RELEASE_PATH / _USER / _PASSWORD in the environment (never commit them).
set -e
cd "$(dirname "$0")/.." && mkdir -p build
: "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:?set GODOT_ANDROID_KEYSTORE_RELEASE_PATH to the release keystore}"
: "${GODOT_ANDROID_KEYSTORE_RELEASE_USER:?set GODOT_ANDROID_KEYSTORE_RELEASE_USER}"
: "${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:?set GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD}"
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH GODOT_ANDROID_KEYSTORE_RELEASE_USER GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD
GODOT_TIMEOUT=1500 tools/godot.sh --headless --export-release "Android" build/Sunnyside.apk 2>&1 | grep -iE "error|warn|fail" | grep -v "Missing" | head -20
ls -la build/Sunnyside.apk
