#!/bin/bash
# Build the signed release APK -> build/Sunnyside.apk  (keystore lives outside the repo)
set -e
cd /home/claude/game && mkdir -p build
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH=${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-/home/claude/keys/sunnyside.keystore}
export GODOT_ANDROID_KEYSTORE_RELEASE_USER=${GODOT_ANDROID_KEYSTORE_RELEASE_USER:-sunnyside}
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:-sunnyside123}
GODOT_TIMEOUT=1500 tools/godot.sh --headless --export-release "Android" build/Sunnyside.apk 2>&1 | grep -iE "error|warn|fail" | grep -v "Missing" | head -20
ls -la build/Sunnyside.apk
