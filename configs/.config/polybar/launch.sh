#!/bin/bash
# Start polybar on every connected monitor: "main" on the primary one, "secondary" elsewhere.

polybar-msg cmd quit >/dev/null 2>&1
killall -q polybar
while pgrep -u "$UID" -x polybar >/dev/null; do sleep 0.2; done

PRIMARY=$(polybar --list-monitors | grep "(primary)" | cut -d":" -f1)

for m in $(polybar --list-monitors | cut -d":" -f1); do
    if [ "$m" = "$PRIMARY" ]; then
        MONITOR=$m polybar --reload main &
    else
        MONITOR=$m polybar --reload secondary &
    fi
done
