#!/bin/sh
# Tắt chế độ mặc định (dashboard chỉ chạy khi bấm Bật dashboard).
export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH
rm -f /mnt/us/dashboard/autostart
[ -f /tmp/dashboard_watch.pid ] && kill "$(cat /tmp/dashboard_watch.pid)" 2>/dev/null
rm -f /tmp/dashboard_watch.pid
eips 2 38 " Dashboard mac dinh: TAT "
