#!/bin/sh
# Check if picom is running
PID=$(pidof picom)
if [ -n "$PID" ]; then
    kill "$PID"
    sleep 0.5
    echo "picom stopped" > /tmp/picom-toggle.log
else
    sleep 0.3
    nohup picom \
        --unredir-if-possible=false \
        --use-damage=false \
        --glx-no-rebind-pixmap \
        > /dev/null 2>&1 &
    echo "picom started" > /tmp/picom-toggle.log
fi
