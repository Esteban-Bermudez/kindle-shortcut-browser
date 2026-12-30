#!/bin/bash
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
LAUNCHER="$REPO/documents/shortcut_browser.sh"
ENGINE="$REPO/documents/shortcutbrowser/engine.sh"
STOPPER="$REPO/documents/shortcut_stop.sh"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

MOCK_BIN="$TMP/bin"
mkdir -p "$MOCK_BIN" "$TMP/cfg"
cp "$ENGINE" "$TMP/cfg/engine.sh"
ARGS_LOG="$TMP/browser_args.log"
GUI_LOG="$TMP/gui.log"

cat > "$MOCK_BIN/eips" <<'SH'
#!/bin/sh
exit 0
SH
cat > "$MOCK_BIN/usleep" <<'SH'
#!/bin/sh
sleep 0.05
SH
cat > "$MOCK_BIN/stop" <<SH
#!/bin/sh
echo "stop \$*" >> "$GUI_LOG"
SH
cat > "$MOCK_BIN/start" <<SH
#!/bin/sh
echo "start \$*" >> "$GUI_LOG"
SH
cat > "$MOCK_BIN/kindle_browser" <<SH
#!/bin/sh
printf '%s\n' "\$@" > "$ARGS_LOG"
sleep 30
SH
cat > "$MOCK_BIN/killall" <<SH
#!/bin/sh
echo "killall \$*" >> "$GUI_LOG"
SH
chmod +x "$MOCK_BIN"/*

export PATH="$MOCK_BIN:/usr/bin:/bin"
export INIT_TYPE="upstart"
export SHORTCUT_BROWSER_DIR="$TMP/cfg"
export CONFIG_FILE="$TMP/cfg/config.sh"
export LOG_FILE="$TMP/cfg/shortcut_browser.log"
export PID_FILE="$TMP/sb.pid"
export GUI_FLAG_FILE="$TMP/gui_stopped"
export EXIT_FLAG_FILE="$TMP/sb.exit"
export BROWSER_BIN="$MOCK_BIN/kindle_browser"
export XDG_CONFIG_HOME_DIR="$TMP/xdg"
export INPUT_DEVICES_FILE="$TMP/no_input_devices"

# Test 1: URL containing ';' and '&' survives quoting; default fullscreen stops/restarts GUI + kb and clears stale browser.
cat > "$MOCK_BIN/lipc-wait-event" <<'SH'
#!/bin/sh
sleep 0.3
echo "PowerButtonQuickPress"
SH
chmod +x "$MOCK_BIN/lipc-wait-event"

TEST_URL="https://calendar.google.com/calendar/u/0/gp?hl=en&mode=day;x=1#~calendar:view=a"
bash "$LAUNCHER" -u "$TEST_URL" -s 1.5

FIRST_ARG=$(head -n1 "$ARGS_LOG")
[ "$FIRST_ARG" = "$TEST_URL" ] || { echo "FAIL: URL mangled: $FIRST_ARG"; exit 1; }
grep -q -- '--force-device-scale-factor=1.5' "$ARGS_LOG" || { echo "FAIL: scale flag missing"; exit 1; }
grep -q -- '--content-shell-hide-toolbar' "$ARGS_LOG" || { echo "FAIL: hide toolbar missing"; exit 1; }
! grep -q -- '--content-shell-host-window-cord' "$ARGS_LOG" || { echo "FAIL: window cord passed in fullscreen"; exit 1; }
grep -q '^killall -TERM kindle_browser$' "$GUI_LOG" || { echo "FAIL: stale kindle_browser not cleared on launch"; exit 1; }
grep -q '^stop lab126_gui$' "$GUI_LOG" || { echo "FAIL: GUI not stopped"; exit 1; }
grep -q '^start kb$' "$GUI_LOG" || { echo "FAIL: keyboard not started"; exit 1; }
grep -q '^stop kb$' "$GUI_LOG" || { echo "FAIL: keyboard not stopped on exit"; exit 1; }
grep -q '^start lab126_gui$' "$GUI_LOG" || { echo "FAIL: GUI not restarted"; exit 1; }
[ ! -f "$PID_FILE" ] && [ ! -f "$GUI_FLAG_FILE" ] && [ ! -f "$EXIT_FLAG_FILE" ] || { echo "FAIL: stale state files"; exit 1; }
echo "PASS: test 1 (URL quoting + fullscreen GUI/kb + stale browser cleanup + lipc exit)"

# Test 2: Windowed mode (-w) keeps GUI running and passes window cord; toolbar flag (-t) omits hide-toolbar.
: > "$GUI_LOG"
: > "$ARGS_LOG"
bash "$LAUNCHER" -u "https://example.com" -w -t

! grep -q 'lab126_gui' "$GUI_LOG" || { echo "FAIL: GUI touched in -w mode"; exit 1; }
! grep -q -- '--content-shell-hide-toolbar' "$ARGS_LOG" || { echo "FAIL: hide toolbar still present with -t"; exit 1; }
grep -q -- '--content-shell-host-window-cord=0,215' "$ARGS_LOG" || { echo "FAIL: window cord missing in -w mode"; exit 1; }
echo "PASS: test 2 (windowed -w mode + toolbar flag)"

# Test 3: shortcut_stop.sh restores GUI when gui_stopped marker exists.
: > "$GUI_LOG"
echo "1" > "$GUI_FLAG_FILE"
bash "$STOPPER"
grep -q '^start lab126_gui$' "$GUI_LOG" || { echo "FAIL: stopper did not restart GUI"; exit 1; }
[ ! -f "$GUI_FLAG_FILE" ] || { echo "FAIL: gui_stopped flag not cleared"; exit 1; }
echo "PASS: test 3 (emergency stop restores GUI)"

# Test 4: Power button input event parsing (16-byte and 24-byte struct input_event)
python3 - <<PY
import struct, pathlib
ev16 = struct.pack('<IIHHi', 0, 0, 1, 116, 1)
assert len(ev16) == 16
pathlib.Path("$TMP/ev16").write_bytes(ev16)
ev24 = struct.pack('<QQHHi', 0, 0, 1, 116, 1)
assert len(ev24) == 24
pathlib.Path("$TMP/ev24").write_bytes(ev24)
PY
for sz_ev in "16:$TMP/ev16" "24:$TMP/ev24"; do
    sz="${sz_ev%%:*}"
    f="${sz_ev#*:}"
    tail16=$(dd if="$f" bs="$sz" count=1 2>/dev/null | hexdump -v -e '1/1 "%02x"' | tail -c 16)
    [ "$tail16" = "0100740001000000" ] || { echo "FAIL: ev$sz tail16=$tail16"; exit 1; }
done
echo "PASS: test 4 (16-byte and 24-byte KEY_POWER decoding)"

# Test 5: SIGHUP and stray SIGTERM right after stop_gui are ignored; power button still exits cleanly.
cat > "$MOCK_BIN/lipc-wait-event" <<'SH'
#!/bin/sh
sleep 1.2
echo "PowerButtonQuickPress"
SH
chmod +x "$MOCK_BIN/lipc-wait-event"
: > "$GUI_LOG"
bash "$LAUNCHER" -f -u "https://example.com" &
LPID=$!
sleep 0.35
kill -HUP "$LPID"
kill -TERM "$LPID"
sleep 0.2
kill -0 "$LPID" 2>/dev/null || { echo "FAIL: launcher died on SIGHUP/stray SIGTERM"; cat "$LOG_FILE"; exit 1; }
wait "$LPID"
grep -q 'Ignoring stray SIGTERM' "$LOG_FILE" || { echo "FAIL: stray SIGTERM log missing"; cat "$LOG_FILE"; exit 1; }
grep -q '^start lab126_gui$' "$GUI_LOG" || { echo "FAIL: GUI not restarted after lipc exit"; exit 1; }
echo "PASS: test 5 (ignores SIGHUP and stray SIGTERM during teardown)"

# Test 6: SIGTERM with EXIT_FLAG_FILE set exits cleanly immediately.
cat > "$MOCK_BIN/lipc-wait-event" <<'SH'
#!/bin/sh
sleep 30
SH
chmod +x "$MOCK_BIN/lipc-wait-event"
: > "$GUI_LOG"
bash "$LAUNCHER" -f -u "https://example.com" &
LPID=$!
sleep 0.35
echo "manual_stop" > "$EXIT_FLAG_FILE"
kill -TERM "$LPID"
wait "$LPID" || true
grep -q 'reason=manual_stop' "$LOG_FILE" || { echo "FAIL: manual_stop reason not logged"; cat "$LOG_FILE"; exit 1; }
grep -q '^start lab126_gui$' "$GUI_LOG" || { echo "FAIL: GUI not restarted on manual_stop"; exit 1; }
echo "PASS: test 6 (manual_stop + SIGTERM exits cleanly)"

# Test 7: Launching without -u/-n builds launcher.html from sites.conf and opens it.
cat > "$MOCK_BIN/lipc-wait-event" <<'SH'
#!/bin/sh
sleep 0.2
echo "PowerButtonQuickPress"
SH
chmod +x "$MOCK_BIN/lipc-wait-event"
cat > "$TMP/cfg/sites.conf" <<'EOF'
# Comment line
Calendar|https://calendar.google.com/calendar/u/0/gp?hl=en&mode=a#~calendar:view=a
Home Assistant|https://homeassistant.local:8123
EOF
: > "$ARGS_LOG"
bash "$LAUNCHER"
FIRST_ARG=$(head -n1 "$ARGS_LOG")
[ "$FIRST_ARG" = "file://$TMP/cfg/launcher.html" ] || { echo "FAIL: expected launcher.html, got: $FIRST_ARG"; exit 1; }
grep -q 'href="https://calendar.google.com/calendar/u/0/gp?hl=en&amp;mode=a#~calendar:view=a"' "$TMP/cfg/launcher.html" || { echo "FAIL: Calendar link missing/unescaped"; exit 1; }
grep -q '>Home Assistant<' "$TMP/cfg/launcher.html" || { echo "FAIL: Home Assistant card missing"; exit 1; }
echo "PASS: test 7 (sites.conf generates e-ink launcher.html picker)"

# Test 8: -n resolves site URL from sites.conf.
: > "$ARGS_LOG"
bash "$LAUNCHER" -n "Home Assistant"
FIRST_ARG=$(head -n1 "$ARGS_LOG")
[ "$FIRST_ARG" = "https://homeassistant.local:8123" ] || { echo "FAIL: -n resolved wrong URL: $FIRST_ARG"; exit 1; }
echo "PASS: test 8 (-n resolves site from sites.conf)"

echo "ALL TESTS PASSED"
