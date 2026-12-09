#!/bin/sh
# Vòng lặp dashboard: ban ngày mỗi phút, ban đêm mỗi 30 phút thức dậy (RTC) cập nhật đồng hồ;
# tới mốc thì bật Wi-Fi → tải ảnh → hiển thị
# → tắt Wi-Fi → chờ chạm đổi Tháng/Năm; còn lại ngủ sâu.
# Nút nguồn: bấm 1 lần = làm mới ngay; bấm nhanh 2 lần = thoát về Kindle đọc sách.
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
  kill $PWR_PID 2>/dev/null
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

# Đồng hồ: Kindle tự ghép giờ hiện tại từ ảnh từng chữ số (render.py --clock-dir), mỗi phút một lần.
CLOCK="$CACHE/clock"
LAST_T=
draw_clock() {
  [ -f "$CLOCK/clock.conf" ] || return
  . "$CLOCK/clock.conf"
  t=$(date +%H%M)
  x=$CLOCK_X
  for i in 1 2 c 3 4; do
    if [ $i = c ]; then
      g=colon; w=$CLOCK_CC
    else
      g=$(echo "$t" | cut -c$i); w=$CLOCK_CW
      [ -n "$LAST_T" ] && [ "$g" = "$(echo "$LAST_T" | cut -c$i)" ] && { x=$((x+w)); continue; }
    fi
    [ -n "$LAST_T" ] && [ $i = c ] || eips -g "$CLOCK/$g.png" -x "$x" -y "$CLOCK_Y" >/dev/null 2>&1
    x=$((x+w))
  done
  LAST_T=$t
}

show() {
  f="$CACHE/$VIEW.png"
  [ -f "$f" ] || return
  eips -c >/dev/null; eips -f -g "$f" >/dev/null
  LAST_T=; draw_clock
  b=$(battery)
  [ "$b" -lt "$LOW_BATTERY" ] 2>/dev/null && eips 2 1 " PIN YEU ${b}% - HAY SAC " >/dev/null
}

get() {  # get <tên file trên Pages> <đích>
  curl -fsS --max-time 40 -o "$2.tmp" "$BASE_URL/$1?t=$(date +%s)" && mv "$2.tmp" "$2"
}

fetch() {
  wifi_on || return 1
  for v in month year; do get "$v.png" "$CACHE/$v.png" || log "tải $v lỗi"; done
  # chữ số đồng hồ: chỉ tải lại khi vị trí/cỡ đổi
  mkdir -p "$CLOCK"
  if get clock/clock.conf "$CLOCK/new.conf" && ! cmp -s "$CLOCK/new.conf" "$CLOCK/clock.conf"; then
    ok=1
    for g in 0 1 2 3 4 5 6 7 8 9 colon; do get "clock/$g.png" "$CLOCK/$g.png" || ok=; done
    [ -n "$ok" ] && mv "$CLOCK/new.conf" "$CLOCK/clock.conf" && log "đã tải chữ số đồng hồ"
  fi
  # đồng bộ giờ
  ntpdate -s pool.ntp.org 2>/dev/null || ntpdate -s time.google.com 2>/dev/null
  # chế độ thử: giữ Wi-Fi thêm 20 giây để SSH vào xem
  [ -f "$CACHE/test" ] && sleep 20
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

# Mốc tải ảnh hiện tại: in "<khoá mốc> <số phút đã qua kể từ mốc>".
# Ban ngày cứ DAY_EVERY_MIN phút, ban đêm cứ NIGHT_EVERY_H tiếng (0h, 4h…); tải sau mốc FETCH_DELAY_MIN phút
# để GitHub kịp vẽ ảnh. Chế độ thử (file $CACHE/test chứa số phút): mỗi N phút.
slot() {
  if [ -f "$CACHE/test" ]; then n=$(cat "$CACHE/test"); echo "T$(( $(date +%s) / (60 * ${n:-2}) )) 99"; return; fi
  h=$(date +%H | sed 's/^0//'); m=$(date +%M | sed 's/^0//'); h=${h:-0}; m=${m:-0}
  if [ "$h" -ge "$DAY_START" ]; then
    echo "D$(date +%d)-$h-$((m / DAY_EVERY_MIN)) $((m % DAY_EVERY_MIN))"
  else
    echo "N$(date +%d)-$((h / NIGHT_EVERY_H)) $(( (h % NIGHT_EVERY_H) * 60 + m ))"
  fi
}

power_dev() {
  for e in /sys/class/input/event*; do
    case "$(cat "$e/device/name" 2>/dev/null)" in *onkey*|*[Pp]ower*) echo "/dev/input/$(basename "$e")"; return;; esac
  done
  echo /dev/input/event0
}
POWER=$(power_dev)

# Lần chạy trước bị giết ngang (kill -9) thì tiến trình đọc phím nguồn còn sót lại và ghi trùng
# từng lần bấm → dọn hết trước khi mở cái mới.
for p in /proc/[0-9]*; do
  case "$(tr '\0' ' ' < "$p/cmdline" 2>/dev/null)" in "cat $POWER ") kill "${p#/proc/}" 2>/dev/null;; esac
done
# Phím nguồn: đọc liên tục vào /tmp/dash_pwr (chế độ nối thêm để xoá được giữa chừng).
: > /tmp/dash_pwr
cat "$POWER" >> /tmp/dash_pwr 2>/dev/null & PWR_PID=$!
# chỉ tính phím nguồn thật (EV_KEY=1, KEY_POWER=116); lúc thức dậy kernel tự gửi 1 sự kiện rỗng
pressed() { od -An -t u2 /tmp/dash_pwr 2>/dev/null | awk '$5==1 && $6==116 {f=1} END {exit !f}'; }
# Bấm nhanh 2 lần = có 2 lần nhấn xuống (value=1) cách nhau ≤ 2 giây, theo giờ kernel ghi trong sự kiện
# (bỏ bản ghi trùng giờ; 2 lần bấm cách xa nhau, ví dụ lúc đang tải ảnh, không tính là bấm đôi).
double_press() {
  od -An -t u2 /tmp/dash_pwr 2>/dev/null |
    awk '$5==1 && $6==116 && $7==1 {printf "%d.%06d\n", $1 + $2 * 65536, $3 + $4 * 65536}' | sort -n | uniq |
    awk 'NR > 1 && $1 - p <= 2 {f=1} {p = $1} END {exit !f}'
}

# Nút nguồn: bấm 1 lần = làm mới ngay (vẫn ở dashboard); bấm nhanh 2 lần (trong 2 giây) = về Kindle đọc sách.
on_power() {
  t=0
  while [ $t -lt 2 ]; do
    double_press && leave
    sleep 1; t=$((t+1))
  done
  double_press && leave
  # bấm 1 lần thì powerd tưởng đi ngủ (màn hình chờ) → kéo về, kẻo nó tự cho máy ngủ giữa chừng
  [ "$(lipc-get-prop com.lab126.powerd state 2>/dev/null)" = screenSaver ] && powerd_test -p >/dev/null 2>&1
  sleep 1; : > /tmp/dash_pwr
  log "bấm nút nguồn → làm mới"
  set -- $(slot); LAST_SLOT=$1
  refresh
}

# Ngủ sâu $1 giây; trả 1 nếu người dùng bấm nút nguồn.
# Kernel hay bị đánh thức sớm / báo bận (EBUSY) → ngủ tiếp phần còn lại.
deep_sleep() {
  wake=$(( $(cat $RTC/since_epoch) + $1 ))
  pressed && return 1
  : > /tmp/dash_pwr
  n=0
  while [ "$(cat $RTC/since_epoch)" -lt "$wake" ]; do
    # còn quá ít giây thì chờ thường: đặt báo thức sát giờ, máy ngủ xong thì giờ báo đã qua → ngủ mãi tới khi bấm nút
    left=$(( wake - $(cat $RTC/since_epoch) ))
    if [ "$left" -le 4 ]; then sleep "$left"; break; fi
    echo 0 > $RTC/wakealarm
    echo "$wake" > $RTC/wakealarm
    if ! echo mem > /sys/power/state 2>/dev/null; then n=$((n+1)); sleep 2; fi
    sleep 1
    pressed && return 1
  done
  [ $n -gt 3 ] && log "ngủ bị báo bận $n lần"
  over=$(( $(cat $RTC/since_epoch) - wake ))
  [ "$over" -gt 90 ] && log "ngủ quá giờ hẹn $over giây"
  return 0
}

refresh() {
  [ "$(wc -c < /mnt/us/dashboard.log)" -gt 300000 ] 2>/dev/null &&     { tail -n 500 /mnt/us/dashboard.log > /tmp/dash_log; cat /tmp/dash_log > /mnt/us/dashboard.log; }
  fetch
  log "làm mới, pin $(battery)%"
  show
  listen "$LISTEN_SECS"
}

log "bắt đầu dashboard, cảm ứng: $TOUCH"
# Bật tay (KUAL) trong lúc trình chờ quay lại (watch_sleep.sh) còn chạy → tắt nó cùng các tiến trình con,
# kẻo nó thấy "Kindle đi ngủ / để yên" rồi bật lại dashboard giữa chừng.
w=$(cat /tmp/dashboard_watch.pid 2>/dev/null); rm -f /tmp/dashboard_watch.pid
if [ -n "$w" ]; then
  for p in /proc/[0-9]*; do
    # trường thứ 3 sau "(tên)" trong stat là nhóm tiến trình
    [ "$(sed 's/.*) //' "$p/stat" 2>/dev/null | cut -d' ' -f3)" = "$w" ] && kill "${p#/proc/}" 2>/dev/null
  done
  kill "$w" 2>/dev/null
fi
lipc-set-prop com.lab126.powerd preventScreenSaver 1
# Bật từ KUAL thì dashboard nằm chung nhóm tiến trình với giao diện Kindle: tắt giao diện sẽ gửi TERM
# cho cả nhóm → bỏ qua TERM lúc này, kẻo vừa bật đã thoát.
trap '' TERM
ui_stop
sleep 2
trap leave INT TERM

# Số giây tới lần dậy kế tiếp: ban ngày đầu phút kế tiếp; ban đêm cứ NIGHT_CLOCK_MIN phút,
# lệch FETCH_DELAY_MIN để trùng mốc tải ảnh (0h05, 0h35, 1h05…), và dậy đúng DAY_START giờ để về nhịp ban ngày.
NIGHT_CLOCK_MIN=${NIGHT_CLOCK_MIN:-30}
next_wait() {
  h=$(date +%H | sed 's/^0//'); m=$(date +%M | sed 's/^0//'); s=$(date +%S | sed 's/^0//')
  h=${h:-0}; m=${m:-0}; s=${s:-0}
  if [ "$h" -ge "$DAY_START" ] || [ -f "$CACHE/test" ]; then echo $(( 60 - s )); return; fi
  k=$(( (m + 60 - FETCH_DELAY_MIN) % NIGHT_CLOCK_MIN ))
  w=$(( (NIGHT_CLOCK_MIN - k) * 60 - s ))
  d=$(( ((DAY_START - h) * 60 - m) * 60 - s ))
  [ "$d" -lt "$w" ] && w=$d
  echo "$w"
}

refresh; set -- $(slot); LAST_SLOT=$1
while true; do
  # ngủ tới lần dậy kế tiếp rồi cập nhật đồng hồ; tới mốc thì tải ảnh mới
  deep_sleep "$(next_wait)" || { on_power; continue; }
  set -- $(slot)
  if [ "$1" != "$LAST_SLOT" ] && [ "$2" -ge "$FETCH_DELAY_MIN" ]; then
    LAST_SLOT=$1; refresh
  else
    draw_clock
  fi
done
