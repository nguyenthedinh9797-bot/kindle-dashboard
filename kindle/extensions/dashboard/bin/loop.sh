#!/bin/sh
# Vòng lặp dashboard: thức → bật Wi-Fi → tải ảnh → hiển thị → tắt Wi-Fi → chờ chạm → ngủ sâu bằng RTC.
# Bấm nút nguồn khi đang ngủ = thoát về Kindle bình thường.
# Viết cho Kindle Paperwhite 2 (FW 5.12.2.2, màn 758x1024) – ảnh trên Pages đã đúng cỡ này.
# Đã chạy thử trên PW2: ngủ/dậy bằng rtc1, đổi Tháng/Năm bằng chạm, tự chạy khi mở máy. Log: KUAL → Dashboard → Xem log.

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
  # nút nguồn vừa bấm cũng khiến Kindle vào màn hình chờ → đánh thức lại để thấy Thư viện
  sleep 4
  [ "$(lipc-get-prop com.lab126.powerd state 2>/dev/null)" = screenSaver ] && powerd_test -p >/dev/null 2>&1
  # chế độ mặc định: khi Kindle đi ngủ lại thì tự quay về dashboard
  [ -f /mnt/us/dashboard/autostart ] && sh "$DIR/watch_sleep.sh" --spawn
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
  # chế độ thử: giữ Wi-Fi thêm 20 giây để SSH vào xem
  [ -f "$CACHE/test_sleep" ] && sleep 20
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
    # busybox trên Kindle: timeout -t GIÂY
    hit=$(timeout -t "$left" cat "$TOUCH" 2>/dev/null | od -An -t u2 | \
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
  # chế độ thử: file test_sleep chứa số giây ngủ
  [ -f "$CACHE/test_sleep" ] && { cat "$CACHE/test_sleep"; return; }
  h=$(date +%H | sed 's/^0//')
  if [ "${h:-0}" -ge "$DAY_START" ]; then echo "$DAY_EVERY"; else
    # ngủ tới mốc 4 tiếng kế tiếp nhưng không quá 8h sáng
    s=$NIGHT_EVERY; to8=$(( (DAY_START - h) * 3600 - $(date +%M | sed 's/^0//') * 60 ))
    [ "$to8" -gt 0 ] && [ "$to8" -lt "$s" ] && s=$to8
    echo "$s"
  fi
}

power_dev() {
  for e in /sys/class/input/event*; do
    case "$(cat "$e/device/name" 2>/dev/null)" in *onkey*|*[Pp]ower*) echo "/dev/input/$(basename "$e")"; return;; esac
  done
  echo /dev/input/event0
}
POWER=$(power_dev)

# Ngủ sâu tới giờ hẹn; trả 1 nếu người dùng bấm nút nguồn.
# Kernel hay bị đánh thức sớm / báo bận (EBUSY) → ngủ tiếp phần còn lại.
deep_sleep() {
  wake=$(( $(cat $RTC/since_epoch) + $1 ))
  rm -f /tmp/dash_pwr
  cat "$POWER" > /tmp/dash_pwr 2>/dev/null & cp=$!
  n=0
  while [ "$(cat $RTC/since_epoch)" -lt $(( wake - 20 )) ]; do
    echo 0 > $RTC/wakealarm
    echo "$wake" > $RTC/wakealarm
    if ! echo mem > /sys/power/state 2>/dev/null; then n=$((n+1)); sleep 3; fi
    sleep 1
    # chỉ tính phím nguồn thật (EV_KEY=1, KEY_POWER=116); lúc thức dậy kernel tự gửi 1 sự kiện rỗng
    if od -An -t u2 /tmp/dash_pwr 2>/dev/null | awk '$5==1 && $6==116 {f=1} END {exit !f}'; then
      kill $cp 2>/dev/null; return 1
    fi
  done
  kill $cp 2>/dev/null
  [ $n -gt 0 ] && log "ngủ bị báo bận $n lần"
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
  s=$(next_sleep); log "ngủ $s giây"
  deep_sleep "$s" || leave
done
