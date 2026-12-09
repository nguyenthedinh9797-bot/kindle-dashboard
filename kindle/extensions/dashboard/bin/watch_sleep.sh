#!/bin/sh
# Đang ở chế độ đọc sách: quay lại dashboard khi Kindle đi ngủ (bấm nút nguồn / tự ngủ)
# hoặc khi để yên IDLE_RETURN_MIN phút không chạm màn hình.
# Gọi với --spawn để chạy nền (chỉ giữ một bản).
DIR="$(cd "$(dirname "$0")" && pwd)"
. "$DIR/config.sh"
PIDF=/tmp/dashboard_watch.pid
IDLE_RETURN_MIN=${IDLE_RETURN_MIN:-5}

if [ "$1" = "--spawn" ]; then
  [ -f "$PIDF" ] && kill -0 "$(cat "$PIDF")" 2>/dev/null && exit 0
  S=; command -v setsid >/dev/null 2>&1 && S=setsid
  nohup $S sh "$0" >> /mnt/us/dashboard.log 2>&1 &
  echo $! > "$PIDF"
  exit 0
fi

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*"; }
state() { lipc-get-prop com.lab126.powerd state 2>/dev/null; }
[ -f /mnt/us/dashboard/autostart ] || exit 0

touch_dev() {
  for e in /sys/class/input/event*; do
    n=$(cat "$e/device/name" 2>/dev/null)
    case "$n" in *[Tt]ouch*|*cyttsp*|*zforce*|*pt_mt*|*elan*) echo "/dev/input/$(basename "$e")"; return;; esac
  done
  echo /dev/input/event1
}
TOUCH=$(touch_dev)

# Quay lại dashboard. Hai nhánh (đi ngủ / để yên) tranh nhau khoá thư mục, nhánh nào giữ được khoá mới chạy.
lock() { mkdir /tmp/dash_back 2>/dev/null; }
go_back() {  # go_back <lý do> [press]  – gọi sau khi đã giữ khoá
  rm -f "$PIDF"
  [ -f /mnt/us/dashboard/autostart ] || exit 0
  log "$1 → quay lại dashboard"
  sleep 2
  # đánh thức khỏi màn hình chờ rồi bật dashboard (dashboard tự lo việc ngủ sâu)
  if [ "$2" = press ] || [ "$(state)" = screenSaver ]; then powerd_test -p >/dev/null 2>&1; fi
  sleep 3
  sh "$DIR/start.sh"
}

sleep 5
rmdir /tmp/dash_back 2>/dev/null   # khoá cũ của lần quay lại trước
log "chờ Kindle ngủ hoặc để yên $IDLE_RETURN_MIN phút để quay lại dashboard"
if [ "$(state)" = screenSaver ]; then lock && go_back "Kindle đang ngủ" press; exit 0; fi

# nhánh 1: Kindle đi ngủ
(
  if lipc-wait-event com.lab126.powerd goingToScreenSaver >/dev/null 2>&1; then
    lock && go_back "Kindle đi ngủ" press
  else
    log "không chờ được sự kiện Kindle ngủ (lipc-wait-event lỗi $?)"
  fi
) &
EV=$!

# nhánh 2: không chạm màn hình đủ IDLE_RETURN_MIN phút (đếm theo từng 30 giây)
idle=0
while kill -0 $EV 2>/dev/null; do
  n=$(timeout -t 30 cat "$TOUCH" 2>/dev/null | dd bs=16 count=1 2>/dev/null | wc -c)
  kill -0 $EV 2>/dev/null || break
  if [ "${n:-0}" -gt 0 ]; then idle=0; else idle=$((idle + 30)); fi
  if [ $idle -ge $((IDLE_RETURN_MIN * 60)) ]; then
    lock || exit 0                      # nhánh đi ngủ đang lo rồi
    # tắt nhánh 1 cùng lipc-wait-event con của nó (trường 2 sau "(tên)" trong stat là tiến trình cha)
    for p in /proc/[0-9]*; do
      [ "$(sed 's/.*) //' "$p/stat" 2>/dev/null | cut -d' ' -f2)" = "$EV" ] && kill "${p#/proc/}" 2>/dev/null
    done
    kill $EV 2>/dev/null
    go_back "để yên $IDLE_RETURN_MIN phút"
    exit 0
  fi
done
