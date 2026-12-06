#!/bin/sh
# Chạy loop.sh nền, tách khỏi KUAL.
DIR="$(cd "$(dirname "$0")" && pwd)"
[ -f /var/run/dashboard.pid ] && kill "$(cat /var/run/dashboard.pid)" 2>/dev/null
nohup sh "$DIR/loop.sh" >> /mnt/us/dashboard.log 2>&1 &
echo $! > /var/run/dashboard.pid
