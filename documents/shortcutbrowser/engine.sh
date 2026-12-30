#!/bin/bash
# Author: Esteban-Bermudez (based on slyhype/mitchellurgero)
# DontUseFBInk


## DEFAULTS (override in /mnt/us/shortcutbrowser/config.sh or via flags)
GO_FULLSCREEN=true
ENABLE_KEYBOARD=true
FULLSCREEN_SITE="https://example.com"
BROWSERSCALING=2
HIDE_TOOLBAR=true
WINDOW_CORD="0,215"
WINDOW_SIZE=""
JITLESS=true
EXIT_ON_SCREENSAVER=false
USERAGENT="Mozilla/5.0 (X11; U; Linux armv7l like Android; en-us) AppleWebKit/531.2+ (KHTML, like Gecko) Version/5.0 Safari/533.2+ Kindle/3.0+"
EXTRACHROMEARGS=""

CONFIG_DIR="${SHORTCUT_BROWSER_DIR:-/mnt/us/shortcutbrowser}"
CONFIG_FILE="${CONFIG_FILE:-$CONFIG_DIR/config.sh}"
SITES_FILE="${SITES_FILE:-$CONFIG_DIR/sites.conf}"
LAUNCHER_HTML="${LAUNCHER_HTML:-$CONFIG_DIR/launcher.html}"
LOG_FILE="${LOG_FILE:-$CONFIG_DIR/shortcut_browser.log}"
PID_FILE="${PID_FILE:-/tmp/shortcut_browser.pid}"
GUI_FLAG_FILE="${GUI_FLAG_FILE:-/tmp/shortcut_browser_gui_stopped}"
EXIT_FLAG_FILE="${EXIT_FLAG_FILE:-/tmp/shortcut_browser.exit}"
BROWSER_BIN="${BROWSER_BIN:-/usr/bin/chromium/bin/kindle_browser}"
XDG_CONFIG_HOME_DIR="${XDG_CONFIG_HOME_DIR:-/mnt/us/system/browser/}"
INPUT_DEVICES_FILE="${INPUT_DEVICES_FILE:-/proc/bus/input/devices}"

[ -f "$CONFIG_FILE" ] && . "$CONFIG_FILE"

usage() {
    echo "Usage: $0 [-u url | -n site_name] [-s scale] [-f|-w] [-t] [-h]"
}

SITE_NAME=""
URL_SET=false

while getopts ":u:n:s:fwth" opt; do
    case "$opt" in
        u) FULLSCREEN_SITE="$OPTARG"; URL_SET=true ;;
        n) SITE_NAME="$OPTARG" ;;
        s) BROWSERSCALING="$OPTARG" ;;
        f) GO_FULLSCREEN=true ;;
        w) GO_FULLSCREEN=false ;;
        t) HIDE_TOOLBAR=false ;;
        h) usage; exit 0 ;;
        \?) echo "Invalid option -$OPTARG" >&2; usage >&2; exit 1 ;;
    esac
done

html_escape() {
    printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g'
}

lookup_site() {
    target="$1"
    [ -f "$SITES_FILE" ] || return 1
    awk -F'|' -v t="$target" '
        /^[[:space:]]*#/ || /^[[:space:]]*$/ { next }
        {
            name = $1
            sub(/^[[:space:]]+/, "", name); sub(/[[:space:]]+$/, "", name)
            if (name == t) {
                url = substr($0, index($0, "|") + 1)
                sub(/^[[:space:]]+/, "", url); sub(/[[:space:]]+$/, "", url)
                print url
                exit 0
            }
        }
        END { exit 1 }
    ' "$SITES_FILE"
}

build_launcher_html() {
    [ -f "$SITES_FILE" ] || return 1
    count=0
    cards=""
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in
            ""|\#*) continue ;;
            *"|"*) ;;
            *) continue ;;
        esac
        name=$(printf '%s' "${line%%|*}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
        url=$(printf '%s' "${line#*|}" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
        [ -n "$name" ] && [ -n "$url" ] || continue
        esc_name=$(html_escape "$name")
        esc_url=$(html_escape "$url")
        host=$(printf '%s' "$url" | sed -e 's|^[a-zA-Z0-9+.-]*://||' -e 's|/.*$||')
        esc_host=$(html_escape "$host")
        cards="${cards}<a class=\"card\" href=\"${esc_url}\"><div class=\"title\">${esc_name}</div><div class=\"host\">${esc_host}</div></a>
"
        count=$((count + 1))
    done < "$SITES_FILE"
    [ "$count" -gt 0 ] || return 1
    mkdir -p "$(dirname "$LAUNCHER_HTML")" 2>/dev/null || true
    cat > "$LAUNCHER_HTML" <<EOF
<!doctype html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Shortcut Browser</title>
<style>
  * { box-sizing: border-box; }
  body { margin: 0; padding: 20px; background: #fff; color: #111; font-family: sans-serif; }
  h1 { margin: 0 0 18px; font-size: 26px; border-bottom: 3px solid #111; padding-bottom: 10px; }
  .grid { display: block; }
  .card { display: block; text-decoration: none; color: #111; border: 3px solid #111; border-radius: 14px; padding: 18px 20px; margin-bottom: 14px; background: #fff; }
  .card:active { background: #111; color: #fff; }
  .title { font-size: 22px; font-weight: bold; }
  .host { font-size: 13px; color: #555; margin-top: 4px; word-break: break-all; }
  .hint { margin-top: 20px; font-size: 13px; color: #555; text-align: center; }
</style>
</head>
<body>
<h1>Shortcut Browser</h1>
<div class="grid">
${cards}</div>
<div class="hint">Short-press power button to exit</div>
</body>
</html>
EOF
    return 0
}

mkdir -p "$CONFIG_DIR" 2>/dev/null || true
: > "$LOG_FILE" 2>/dev/null || true
exec </dev/null >>"$LOG_FILE" 2>&1
log() {
    printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG_FILE" 2>/dev/null || true
}

if [ -n "$SITE_NAME" ]; then
    resolved=$(lookup_site "$SITE_NAME" || true)
    if [ -n "$resolved" ]; then
        FULLSCREEN_SITE="$resolved"
    else
        log "Site '$SITE_NAME' not found in $SITES_FILE"
        eips 1 1 "Site not found: $SITE_NAME" 2>/dev/null || true
        sleep 3
        exit 1
    fi
elif [ "$URL_SET" = false ] && build_launcher_html; then
    FULLSCREEN_SITE="file://$LAUNCHER_HTML"
fi

log "Starting Shortcut Browser: url=$FULLSCREEN_SITE scale=$BROWSERSCALING fullscreen=$GO_FULLSCREEN hide_toolbar=$HIDE_TOOLBAR"

if [ -z "${INIT_TYPE:-}" ]; then
    if [ -d /etc/upstart ]; then
        INIT_TYPE="upstart"
        [ -f /etc/upstart/functions ] && . /etc/upstart/functions
    else
        INIT_TYPE="sysv"
        [ -f /etc/rc.d/functions ] && . /etc/rc.d/functions
    fi
fi

if [ ! -f "$BROWSER_BIN" ] || [ ! -x "$BROWSER_BIN" ]; then
    log "Browser binary missing or not executable: $BROWSER_BIN"
    eips 1 1 "This Kindle does not support kindle_browser" 2>/dev/null || true
    sleep 5
    exit 1
fi

refresh_screen() {
    eips -c >/dev/null 2>&1 || true
    eips -c >/dev/null 2>&1 || true
}

kill_tree() {
    pid="$1"
    [ -n "$pid" ] || return 0
    kill -0 "$pid" 2>/dev/null || return 0
    kill -TERM "$pid" 2>/dev/null || true
    i=0
    while kill -0 "$pid" 2>/dev/null && [ "$i" -lt 10 ]; do
        usleep 100000 2>/dev/null || sleep 1
        i=$((i + 1))
    done
    kill -KILL "$pid" 2>/dev/null || true
}

stop_gui() {
    [ "$GO_FULLSCREEN" = true ] || return 0
    log "Stopping GUI ($INIT_TYPE)"
    echo "1" > "$GUI_FLAG_FILE"
    if [ "$INIT_TYPE" = "sysv" ]; then
        /etc/init.d/framework stop >/dev/null 2>&1 || true
    else
        trap "" TERM
        stop lab126_gui >/dev/null 2>&1 || true
        usleep 1250000 2>/dev/null || sleep 2
        trap - TERM
        if [ "$ENABLE_KEYBOARD" = true ]; then
            i=0
            while [ "$i" -lt 10 ]; do
                case "$(status kb 2>/dev/null || true)" in
                    *stop/waiting*|*unknown*|"") break ;;
                esac
                usleep 500000 2>/dev/null || sleep 1
                i=$((i + 1))
            done
            log "Starting keyboard (kb)"
            start kb >/dev/null 2>&1 || true
        fi
    fi
    refresh_screen
}

start_gui() {
    [ -f "$GUI_FLAG_FILE" ] || return 0
    rm -f "$GUI_FLAG_FILE"
    log "Starting GUI ($INIT_TYPE)"
    if [ "$INIT_TYPE" = "sysv" ]; then
        (cd / && /etc/init.d/framework start >/dev/null 2>&1) || true
    else
        stop kb >/dev/null 2>&1 || true
        (cd / && start lab126_gui >/dev/null 2>&1) || true
        usleep 1250000 2>/dev/null || sleep 2
    fi
    refresh_screen
    eips 1 1 "Please wait while UI is reset" 2>/dev/null || true
}

find_power_input_dev() {
    [ -r "$INPUT_DEVICES_FILE" ] || return 1
    case "$(uname -m)" in
        aarch64|x86_64|ppc64*|mips64*) word_bits=64 ;;
        *) word_bits=32 ;;
    esac
    awk -v wb="$word_bits" '
        function hexval(s,   i,c,v,pos) {
            v = 0
            for (i = 1; i <= length(s); i++) {
                c = tolower(substr(s, i, 1))
                pos = index("0123456789abcdef", c)
                if (pos == 0) return -1
                v = v * 16 + (pos - 1)
            }
            return v
        }
        function has_key_power(keyline,   n,parts,idx,bit,word_hex,val,i) {
            n = split(keyline, parts, /[ \t]+/)
            idx = int(116 / wb)
            bit = 116 % wb
            if (idx >= n) return 0
            word_hex = parts[n - idx]
            # Check low/high 32-bit chunk without overflowing 53-bit awk doubles.
            if (wb == 64 && bit >= 32) {
                if (length(word_hex) <= 8) return 0
                word_hex = substr(word_hex, 1, length(word_hex) - 8)
                bit -= 32
            } else if (length(word_hex) > 8) {
                word_hex = substr(word_hex, length(word_hex) - 7)
            }
            val = hexval(word_hex)
            if (val < 0) return 0
            for (i = 0; i < bit; i++) val = int(val / 2)
            return (val % 2) == 1
        }
        /^$/ { handler=""; keyline=""; name="" }
        /^N: Name=/ { name = tolower($0) }
        /^H: Handlers=/ {
            if (match($0, /event[0-9]+/)) handler = substr($0, RSTART, RLENGTH)
        }
        /^B: KEY=/ {
            sub(/^B: KEY=/, "")
            keyline = $0
            if (handler != "" && has_key_power(keyline)) {
                print "/dev/input/" handler
                exit
            }
        }
    ' "$INPUT_DEVICES_FILE"
}

watch_power_input() {
    dev="$1"
    case "$(uname -m)" in
        aarch64|x86_64|ppc64*|mips64*) ev_size=24 ;;
        *) ev_size=16 ;;
    esac
    while true; do
        if command -v hexdump >/dev/null 2>&1; then
            hex=$(dd if="$dev" bs="$ev_size" count=1 2>/dev/null | hexdump -v -e '1/1 "%02x"')
        else
            hex=$(dd if="$dev" bs="$ev_size" count=1 2>/dev/null | od -An -tx1 | tr -d ' \n')
        fi
        [ -n "$hex" ] || return 1
        tail16=$(printf '%s' "$hex" | tail -c 16)
        if [ "$tail16" = "0100740001000000" ]; then
            echo "power_input" > "$EXIT_FLAG_FILE"
            return 0
        fi
    done
}

watch_lipc_events() {
    events="PowerButtonQuickPress"
    [ "$EXIT_ON_SCREENSAVER" = true ] && events="$events goingToScreenSaver"
    while [ ! -f "$EXIT_FLAG_FILE" ]; do
        line=$(lipc-wait-event -s 0 com.lab126.powerd $events 2>/dev/null) || return 1
        for ev in $events; do
            case "$line" in
                *"$ev"*)
                    echo "lipc:$ev" > "$EXIT_FLAG_FILE"
                    return 0
                    ;;
            esac
        done
    done
}

CLEANED_UP=0
BROWSER_PID=""
LIPC_PID=""
INPUT_PID=""
GUI_STOPPED_AT=0

cleanup() {
    [ "$CLEANED_UP" -eq 0 ] || return 0
    CLEANED_UP=1
    reason="unknown"
    [ -f "$EXIT_FLAG_FILE" ] && reason=$(cat "$EXIT_FLAG_FILE" 2>/dev/null)
    log "Cleaning up (reason=$reason)"
    kill_tree "$LIPC_PID"
    kill_tree "$INPUT_PID"
    kill_tree "$BROWSER_PID"
    rm -f "$PID_FILE" "$EXIT_FLAG_FILE"
    start_gui
    log "Shutdown complete"
}

on_int() {
    log "Received SIGINT"
    [ -f "$EXIT_FLAG_FILE" ] || echo "sig:INT" > "$EXIT_FLAG_FILE"
    cleanup
    exit 130
}

on_term() {
    now=$(date +%s)
    if [ ! -f "$EXIT_FLAG_FILE" ] && [ "$GUI_STOPPED_AT" -gt 0 ] && [ $((now - GUI_STOPPED_AT)) -lt 5 ]; then
        log "Ignoring stray SIGTERM during GUI teardown (${now}-${GUI_STOPPED_AT}s)"
        return 0
    fi
    log "Received SIGTERM"
    [ -f "$EXIT_FLAG_FILE" ] || echo "sig:TERM" > "$EXIT_FLAG_FILE"
    cleanup
    exit 143
}

# Prevent duplicate instances and clear any stale kindle_browser holding the profile lock.
if [ -f "$PID_FILE" ]; then
    old_pid=$(cat "$PID_FILE" 2>/dev/null)
    if [ -n "$old_pid" ] && kill -0 "$old_pid" 2>/dev/null; then
        log "Existing instance $old_pid detected, stopping it first"
        echo "replaced" > "$EXIT_FLAG_FILE"
        kill -TERM "$old_pid" 2>/dev/null || true
        sleep 1
    fi
fi

if command -v killall >/dev/null 2>&1; then
    killall -TERM kindle_browser >/dev/null 2>&1 || true
    usleep 300000 2>/dev/null || sleep 1
    killall -KILL kindle_browser >/dev/null 2>&1 || true
fi

# Ignore SIGHUP so closing the scriptlet launcher pipe during stop_gui does not kill us.
trap "" HUP
rm -f "$EXIT_FLAG_FILE"
echo "$$" > "$PID_FILE"
stop_gui
GUI_STOPPED_AT=$(date +%s)
trap on_int INT
trap on_term TERM
trap cleanup EXIT

refresh_screen

export XDG_CONFIG_HOME="$XDG_CONFIG_HOME_DIR"
export LD_LIBRARY_PATH="/usr/bin/chromium/lib:/usr/bin/chromium/usr/lib:/usr/lib/"

set -- "$FULLSCREEN_SITE" \
    --no-zygote \
    --no-sandbox \
    --single-process \
    --skia-resource-cache-limit-mb=64 \
    --disable-gpu \
    --in-process-gpu \
    --disable-gpu-sandbox \
    --disable-gpu-compositing \
    --enable-dom-distiller \
    --enable-distillability-service \
    --force-device-scale-factor="$BROWSERSCALING" \
    --force-gpu-mem-available-mb=40 \
    --enable-grayscale-mode \
    --enable-low-end-device-mode \
    --enable-low-res-tiling \
    --disable-site-isolation-trials \
    --user-agent="$USERAGENT"

[ "$JITLESS" = true ] && set -- "$@" --js-flags=jitless
[ "$HIDE_TOOLBAR" = true ] && set -- "$@" --content-shell-hide-toolbar
[ "$GO_FULLSCREEN" = false ] && [ -n "$WINDOW_CORD" ] && set -- "$@" --content-shell-host-window-cord="$WINDOW_CORD"
[ "$GO_FULLSCREEN" = false ] && [ -n "$WINDOW_SIZE" ] && set -- "$@" --content-shell-host-window-size="$WINDOW_SIZE"

# shellcheck disable=SC2086
"$BROWSER_BIN" "$@" $EXTRACHROMEARGS >> "$LOG_FILE" 2>&1 &
BROWSER_PID=$!
log "Launched browser pid=$BROWSER_PID"

unset LD_LIBRARY_PATH

if command -v lipc-wait-event >/dev/null 2>&1; then
    watch_lipc_events &
    LIPC_PID=$!
    log "Started lipc watcher pid=$LIPC_PID"
fi

POWER_DEV=$(find_power_input_dev 2>/dev/null || true)
if [ -n "$POWER_DEV" ] && [ -r "$POWER_DEV" ]; then
    dev_name=$(awk -v ev="${POWER_DEV##*/}" '/^N: Name=/{n=$0} $0~ev{print n; exit}' "$INPUT_DEVICES_FILE" 2>/dev/null || true)
    watch_power_input "$POWER_DEV" &
    INPUT_PID=$!
    log "Started power input watcher pid=$INPUT_PID dev=$POWER_DEV ($dev_name)"
else
    log "No readable power button input device found"
fi

# Wait until either the browser exits or an exit watcher sets EXIT_FLAG_FILE.
while true; do
    if [ -f "$EXIT_FLAG_FILE" ]; then
        break
    fi
    if ! kill -0 "$BROWSER_PID" 2>/dev/null; then
        echo "browser_exit" > "$EXIT_FLAG_FILE"
        break
    fi
    usleep 250000 2>/dev/null || sleep 1
done

exit 0
