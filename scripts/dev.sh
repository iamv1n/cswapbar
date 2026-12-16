#!/usr/bin/env bash
# Development loop: build a debug CSwapBar.app, run it, and rebuild and
# relaunch it whenever a source file is saved. Swift has no hot reload for an
# app like this, so each save costs a few seconds of build and a relaunch.
#
#   ./scripts/dev.sh           # the app only
#   ./scripts/dev.sh --site    # also serve the website (docs/) on http://127.0.0.1:8765
#
# The app's log goes to this terminal. A build that fails leaves the last good
# app running and prints the errors. Ctrl-C stops everything, and reopens the
# installed CSwapBar if this script quit it.
#
# Everything stays on this Mac: polling uses find (nothing to install) and the
# site server listens on 127.0.0.1 only.
set -euo pipefail

cd "$(dirname "$0")/.."

SITE=0
[[ "${1:-}" == "--site" ]] && SITE=1
PORT="${PORT:-8765}"
APP="build/CSwapBar.app"
STAMP="$(mktemp -t cswapbar-dev)"
LOG="$(mktemp -t cswapbar-dev-build)"
APP_PID=""
SITE_PID=""
QUIT_INSTALLED=0

watched() { find Sources Package.swift Support -type f \( -name '*.swift' -o -name '*.plist' -o -name 'Package.swift' \) "$@"; }

stop_app() {
    if [[ -n "$APP_PID" ]] && kill -0 "$APP_PID" 2>/dev/null; then
        kill "$APP_PID" 2>/dev/null || true
        wait "$APP_PID" 2>/dev/null || true
    fi
    APP_PID=""
}

cleanup() {
    echo
    echo "==> Stopping"
    stop_app
    [[ -n "$SITE_PID" ]] && kill "$SITE_PID" 2>/dev/null || true
    rm -f "$STAMP" "$LOG"
    if [[ "$QUIT_INSTALLED" == 1 && -d /Applications/CSwapBar.app ]]; then
        echo "==> Reopening the installed CSwapBar"
        open /Applications/CSwapBar.app
    fi
    exit 0
}
trap cleanup INT TERM

build_and_run() {
    touch "$STAMP"
    echo "==> Building ($(date +%H:%M:%S))"
    if CONFIG=debug ./scripts/build.sh >"$LOG" 2>&1; then
        stop_app
        "$APP/Contents/MacOS/CSwapBar" &
        APP_PID=$!
        echo "==> Running (pid $APP_PID). Save a file to rebuild; Ctrl-C to stop."
    else
        grep -E "error:|warning: unre" "$LOG" | head -20 || tail -20 "$LOG"
        echo "==> Build failed; the last good build keeps running."
    fi
}

# Two copies would both sit in the menu bar.
if pgrep -xq CSwapBar; then
    echo "==> Quitting the installed CSwapBar while dev runs"
    osascript -e 'quit app "CSwapBar"' 2>/dev/null || pkill -x CSwapBar || true
    QUIT_INSTALLED=1
    sleep 1
fi

if [[ "$SITE" == 1 ]]; then
    python3 -m http.server "$PORT" --bind 127.0.0.1 --directory docs >/dev/null 2>&1 &
    SITE_PID=$!
    echo "==> Website: http://127.0.0.1:${PORT}/ (refresh the browser after editing docs/)"
fi

build_and_run
while true; do
    sleep 1
    if [[ -n "$(watched -newer "$STAMP" -print -quit)" ]]; then
        sleep 0.3   # let an editor finish writing
        build_and_run
    fi
done
