# Link ảnh (có đoạn bí mật) nằm trong url.conf cạnh file này – file đó KHÔNG đưa lên GitHub.
# Nội dung url.conf:  BASE_URL="https://<tên>.github.io/kindle-dashboard/<PAGES_SECRET>"
. "$(dirname "$0")/url.conf"

# Kindle chạy giờ GMT: đặt giờ VN để tính lịch ngày/đêm; thêm đường dẫn cho eips, lipc-*.
export TZ=ICT-7
export PATH=/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH

DAY_START=8          # 8h–24h: tải ảnh mới mỗi DAY_EVERY_MIN phút
DAY_EVERY_MIN=15
NIGHT_EVERY_H=4      # 0h–8h: mỗi 4 tiếng (0h, 4h)
NIGHT_CLOCK_MIN=30   # ban đêm đồng hồ chỉ nhảy mỗi 30 phút (0h05, 0h35…) cho đỡ hao pin; phải chia hết 60
FETCH_DELAY_MIN=5    # tải sau mốc 5 phút (máy tính gọi GitHub vẽ đúng mốc, mất ~1–2 phút)
LISTEN_SECS=30       # sau mỗi lần làm mới, chờ chạm màn hình bao lâu để đổi Tháng/Năm
LOW_BATTERY=15       # % pin thì hiện cảnh báo
IDLE_RETURN_MIN=5    # đang đọc sách mà để yên bấy nhiêu phút (không chạm) thì tự quay lại dashboard
