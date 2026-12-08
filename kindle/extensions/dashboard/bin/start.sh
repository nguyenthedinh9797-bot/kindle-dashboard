#!/bin/sh
# Chạy loop.sh nền, tách khỏi KUAL.
DIR="$(cd "$(dirname "$0")" && pwd)"
[ -f /var/run/dashboard.pid ] && kill "$(cat /var/run/dashboard.pid)" 2>/dev/null
# setsid: tách hẳn khỏi KUAL/giao diện Kindle để tắt giao diện không kéo dashboard theo
S=; command -v setsid >/dev/null 2>&1 && S=setsid
nohup $S sh "$DIR/loop.sh" >> /mnt/us/dashboard.log 2>&1 &
echo $! > /var/run/dashboard.pid
