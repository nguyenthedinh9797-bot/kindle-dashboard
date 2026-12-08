#!/bin/sh
# Đang ở chế độ đọc sách: chờ Kindle đi ngủ (bấm nút nguồn / tự ngủ) rồi quay lại dashboard.
# Gọi với --spawn để chạy nền (chỉ giữ một bản).
export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH
export TZ=ICT-7
DIR="$(cd "$(dirname "$0")" && pwd)"
PIDF=/tmp/dashboard_watch.pid

if [ "$1" = "--spawn" ]; then
  [ -f "$PIDF" ] && kill -0 "$(cat "$PIDF")" 2>/dev/null && exit 0
  S=; command -v setsid >/dev/null 2>&1 && S=setsid
  nohup $S sh "$0" >> /mnt/us/dashboard.log 2>&1 &
  echo $! > "$PIDF"
  exit 0
fi

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*"; }
[ -f /mnt/us/dashboard/autostart ] || exit 0
sleep 5
log "chờ Kindle ngủ để quay lại dashboard"
[ "$(lipc-get-prop com.lab126.powerd state 2>/dev/null)" = screenSaver ] ||   lipc-wait-event com.lab126.powerd goingToScreenSaver >/dev/null 2>&1
rm -f "$PIDF"
[ -f /mnt/us/dashboard/autostart ] || exit 0
log "Kindle đi ngủ → quay lại dashboard"
# đánh thức khỏi màn hình chờ rồi bật dashboard (dashboard tự lo việc ngủ sâu)
sleep 2
powerd_test -p >/dev/null 2>&1
sleep 3
sh "$DIR/start.sh"
