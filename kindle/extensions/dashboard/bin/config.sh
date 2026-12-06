# Link ảnh (có đoạn bí mật) nằm trong url.conf cạnh file này – file đó KHÔNG đưa lên GitHub.
# Nội dung url.conf:  BASE_URL="https://<tên>.github.io/kindle-dashboard/<PAGES_SECRET>"
. "$(dirname "$0")/url.conf"

# Kindle chạy giờ GMT: đặt giờ VN để tính lịch ngày/đêm; thêm đường dẫn cho eips, lipc-*.
export TZ=ICT-7
export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH

DAY_START=8          # 8h–24h: 15 phút/lần
DAY_EVERY=900
NIGHT_EVERY=14400    # 0h–8h: 4 tiếng/lần
LISTEN_SECS=30       # sau mỗi lần làm mới, chờ chạm màn hình bao lâu để đổi Tháng/Năm
LOW_BATTERY=15       # % pin thì hiện cảnh báo
