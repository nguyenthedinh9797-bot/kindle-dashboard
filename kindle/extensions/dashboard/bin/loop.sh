#!/bin/sh
# Vòng lặp dashboard: thức → bật Wi-Fi → tải ảnh → hiển thị → tắt Wi-Fi → chờ chạm → ngủ sâu bằng RTC.
# Bấm nút nguồn khi đang ngủ = thoát về Kindle bình thường.
# Viết cho Kindle Paperwhite 2 (FW 5.12.2.2, màn 758x1024) – ảnh trên Pages đã đúng cỡ này.
# CHƯA thử trên máy thật: lần đầu chạy xem log (KUAL → Dashboard → Xem log).

DIR="$(cd "$(dirname "$0")" && pwd)"
. "$DIR/config.sh"
CACHE=/mnt/us/dashboard
mkdir -p "$CACHE"
VIEW=month
# Paperwhite 2 (và đa số Kindle đời i.MX6) đánh thức bằng rtc1; máy cũ hơn chỉ có rtc0.
RTC=/sys/class/rtc/rtc1
[ -e "$RTC/wakealarm" ] || RTC=/sys/class/rtc/rtc0

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*"; }

ui_stop()  { stop lab126_gui 2>/dev/null || /etc/init.d/framework stop 2>/dev/null; }
ui_start() { start lab126_gui 2>/dev/null || /etc/init.d/framework start 2>/dev/null; }

leave() {
  log "thoát dashboard"
  lipc-set-prop com.lab126.powerd preventScreenSaver 0 2>/dev/null
  lipc-set-prop com.lab126.cmd wirelessEnable 1 2>/dev/null
  eips -c
  ui_start
  rm -f /var/run/dashboard.pid
  exit 0
}
trap leave INT TERM

wifi_on() {
  lipc-set-prop com.lab126.cmd wirelessEnable 1
  i=0
  while [ $i -lt 30 ]; do
    [ "$(lipc-get-prop com.lab126.wifid cmState 2>/dev/null)" = "CONNECTED" ] && return 0
    sleep 1; i=$((i+1))
  done
  log "Wi-Fi không kết nối được"; return 1
}
wifi_off() { lipc-set-prop com.lab126.cmd wirelessEnable 0; }

battery() {
  b=$(gasgauge-info -c 2>/dev/null | tr -dc '0-9')
  [ -z "$b" ] && b=$(lipc-get-prop com.lab126.powerd battLevel 2>/dev/null)
  echo "${b:-100}"
}

show() {
  f="$CACHE/$VIEW.png"
  [ -f "$f" ] || return
  eips -c; eips -f -g "$f"
  b=$(battery)
  [ "$b" -lt "$LOW_BATTERY" ] 2>/dev/null && eips 2 1 " PIN YEU ${b}% - HAY SAC "
}

fetch() {
  wifi_on || return 1
  for v in month year; do
    curl -fsS --max-time 40 -o "$CACHE/$v.tmp" "$BASE_URL/$v.png?t=$(date +%s)" \
      && mv "$CACHE/$v.tmp" "$CACHE/$v.png" || log "tải $v lỗi"
  done
  # đồng bộ giờ cho đúng lịch ngủ
  ntpdate -s pool.ntp.org 2>/dev/null
  wifi_off
}

touch_dev() {
  for e in /sys/class/input/event*; do
    n=$(cat "$e/device/name" 2>/dev/null)
    case "$n" in *[Tt]ouch*|*cyttsp*|*zforce*|*pt_mt*|*elan*) echo "/dev/input/$(basename "$e")"; return;; esac
  done
  echo /dev/input/event1
}
TOUCH=$(touch_dev)

# Chờ chạm trong $1 giây: chạm 1 lần = đổi Tháng ↔ Năm.
listen() {
  end=$(( $(date +%s) + $1 ))
  while [ "$(date +%s)" -lt "$end" ]; do
    left=$(( end - $(date +%s) ))
    hit=$(timeout "$left" cat "$TOUCH" 2>/dev/null | od -An -t u2 | \
          while read a b c d typ code vlo vhi; do
            # BTN_TOUCH (1,330) nhả tay, hoặc ABS_MT_TRACKING_ID = -1 (3,57,65535)
            if { [ "$typ" = 1 ] && [ "$code" = 330 ] && [ "$vlo" = 0 ]; } || \
               { [ "$typ" = 3 ] && [ "$code" = 57 ] && [ "$vlo" = 65535 ]; }; then echo tap; break; fi
          done)
    [ "$hit" = tap ] || break
    [ "$VIEW" = month ] && VIEW=year || VIEW=month
    log "đổi sang $VIEW"; show
  done
}

next_sleep() {
  h=$(date +%H | sed 's/^0//')
  if [ "${h:-0}" -ge "$DAY_START" ]; then echo "$DAY_EVERY"; else
    # ngủ tới mốc 4 tiếng kế tiếp nhưng không quá 8h sáng
    s=$NIGHT_EVERY; to8=$(( (DAY_START - h) * 3600 - $(date +%M | sed 's/^0//') * 60 ))
    [ "$to8" -gt 0 ] && [ "$to8" -lt "$s" ] && s=$to8
    echo "$s"
  fi
}

# Ngủ sâu; trả 1 nếu bị đánh thức sớm (nút nguồn).
deep_sleep() {
  secs=$1
  wake=$(( $(cat $RTC/since_epoch) + secs ))
  echo 0 > $RTC/wakealarm
  echo "$wake" > $RTC/wakealarm
  echo mem > /sys/power/state
  now=$(cat $RTC/since_epoch)
  [ "$now" -lt $(( wake - 20 )) ] && return 1
  return 0
}

log "bắt đầu dashboard, cảm ứng: $TOUCH"
lipc-set-prop com.lab126.powerd preventScreenSaver 1
ui_stop
sleep 2

while true; do
  fetch
  show
  listen "$LISTEN_SECS"
  deep_sleep "$(next_sleep)" || leave
done
