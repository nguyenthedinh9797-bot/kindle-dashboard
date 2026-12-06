#!/bin/sh
# Bật chế độ mặc định: dashboard tự chạy khi mở máy và khi Kindle đi ngủ.
export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH
DIR="$(cd "$(dirname "$0")" && pwd)"
mkdir -p /mnt/us/dashboard
touch /mnt/us/dashboard/autostart
if ! cmp -s "$DIR/dashboard.conf" /etc/upstart/dashboard.conf; then
  mntroot rw && cp "$DIR/dashboard.conf" /etc/upstart/dashboard.conf; mntroot ro
fi
sh "$DIR/watch_sleep.sh" --spawn
eips 2 38 " Dashboard mac dinh: BAT "
