#!/bin/bash
# Name: Stop Shortcut Browser
# Author: Esteban-Bermudez
# DontUseFBInk

PID_FILE="${PID_FILE:-/tmp/shortcut_browser.pid}"
GUI_FLAG_FILE="${GUI_FLAG_FILE:-/tmp/shortcut_browser_gui_stopped}"
EXIT_FLAG_FILE="${EXIT_FLAG_FILE:-/tmp/shortcut_browser.exit}"

if [ -z "${INIT_TYPE:-}" ]; then
    if [ -d /etc/upstart ]; then
        INIT_TYPE="upstart"
    else
        INIT_TYPE="sysv"
    fi
fi

echo "manual_stop" > "$EXIT_FLAG_FILE"

if [ -f "$PID_FILE" ]; then
    pid=$(cat "$PID_FILE" 2>/dev/null)
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
        kill -TERM "$pid" 2>/dev/null || true
        sleep 1
    fi
fi

killall -TERM kindle_browser 2>/dev/null || true
sleep 1
killall -KILL kindle_browser 2>/dev/null || true

if [ -f "$GUI_FLAG_FILE" ]; then
    rm -f "$GUI_FLAG_FILE"
    if [ "$INIT_TYPE" = "upstart" ]; then
        stop kb >/dev/null 2>&1 || true
        (cd / && start lab126_gui >/dev/null 2>&1) || true
    else
        (cd / && /etc/init.d/framework start >/dev/null 2>&1) || true
    fi
fi

rm -f "$PID_FILE" "$EXIT_FLAG_FILE"
eips -c >/dev/null 2>&1 || true
exit 0
