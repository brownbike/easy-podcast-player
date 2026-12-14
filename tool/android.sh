#!/usr/bin/env bash
# Android emulator / ADB helper for testing and previewing the app.
# Usage: tool/android.sh <start [avd]|install|run|shot [file]|logs|stop|status>
set -euo pipefail

SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
ADB="$SDK/platform-tools/adb"
EMU="$SDK/emulator/emulator"
# Read from Gradle so it cannot drift from the real application id.
PKG="$(sed -n 's/.*applicationId = "\(.*\)".*/\1/p' "$(dirname "$0")/../android/app/build.gradle.kts")"
DEFAULT_AVD="Pixel_7"

cmd="${1:-status}"; shift || true

wait_boot() {
  "$ADB" wait-for-device
  until [ "$("$ADB" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; do sleep 2; done
}

case "$cmd" in
  start)   # boot an AVD (default Pixel_7) and wait until it is ready
    avd="${1:-$DEFAULT_AVD}"
    if "$ADB" devices | grep -q '^emulator-.*device$'; then echo "emulator already running"; exit 0; fi
    nohup "$EMU" -avd "$avd" -no-snapshot-save >/tmp/epp-emulator.log 2>&1 &
    disown
    wait_boot; echo "booted $avd" ;;
  install) # build a debug APK, install it, launch it
    flutter build apk --debug
    "$ADB" install -r build/app/outputs/flutter-apk/app-debug.apk
    "$ADB" shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null
    echo "installed and launched $PKG" ;;
  run)     # hot-reload session on the running emulator
    serial="$("$ADB" devices | awk '/^emulator-.*device$/{print $1; exit}')"
    [ -n "$serial" ] || { echo "no emulator running; try: $0 start" >&2; exit 1; }
    flutter run -d "$serial" ;;
  shot)    # screenshot to a PNG (default: epp-shot.png in the current dir)
    "$ADB" exec-out screencap -p > "${1:-epp-shot.png}"; echo "saved ${1:-epp-shot.png}" ;;
  logs)    # app-only log stream
    "$ADB" logcat --pid="$("$ADB" shell pidof "$PKG")" ;;
  stop)    # shut the emulator down
    "$ADB" emu kill ;;
  status)
    "$ADB" devices; "$EMU" -list-avds ;;
  *) sed -n 2,3p "$0"; exit 1 ;;
esac
