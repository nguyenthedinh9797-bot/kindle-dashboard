# Jailbreak Kindle Paperwhite 2 – firmware 5.12.2.2 (WatchThis)

Máy: Kindle Paperwhite 2 (serial 90F2…), FW 5.12.2.2, màn 758×1024.
Nguồn: https://kindlemodding.gitbook.io/kindlemodding/jailbreak-software/watchthis-5.12.2.2-5.13.4-5.14.2

> ⚠️ Bắt buộc **khôi phục cài đặt gốc** → mất hết sách trên máy.
> Đã sao lưu: `F:\VĂN PHÒNG AI\KINDLE BACKUP\2026-12-06` (665MB, 45 file).
> Không bật Wi-Fi / không cập nhật firmware trong lúc làm – bản mới (5.14.3+) chặn cách này.

## A. Tải về (tự tải trên MobileRead, cần tài khoản)
1. Gói WatchThis: thread https://www.mobileread.com/forums/showthread.php?t=346037
   – lấy đúng file zip cho **PW2 + 5.12.2.2**, cùng `demo.json`, và `update_hotfix_watchthis_custom.bin`.
2. KUAL + MRPI: thread https://www.mobileread.com/forums/showthread.php?t=225030
   – `KUALBooklet_<mã>_install.bin` (bản *coplate*) và gói **MRPI** (có thư mục `extensions`, `mrpackages`).
3. (Nên có) chặn cập nhật: `renameotabin` – https://www.mobileread.com/forums/showpost.php?p=4076733&postcount=25

## B. Jailbreak
1. Cài đặt → Tùy chọn thiết bị → Đặt lại (Reset). Chọn ngôn ngữ **English (United Kingdom)**. Khi hỏi Wi-Fi: chọn mạng bất kỳ rồi bấm quay lại (bỏ qua).
2. Ô tìm kiếm gõ `;enter_demo` → khởi động lại máy → vào chế độ demo.
3. Bỏ qua Wi-Fi, điền đăng ký cửa hàng tuỳ ý, bỏ qua tìm payload, chọn **standard**, bấm **Done**.
4. Gặp màn khóa: chạm **2 ngón góc dưới phải rồi vuốt sang trái** (có thể phải thử vài lần – video: https://www.youtube.com/watch?v=JzuIGbGPpig).
5. Gõ `;demo` → chọn **Sideload Content**.
6. Cắm máy tính, ở gốc ổ KINDLE tạo thư mục `.demo`, chép vào đó: file zip PW2-5.12.2.2, `demo.json`, và tạo thư mục rỗng `.demo/goodreads`.
7. Rút cáp, bấm **Done**. (Báo lỗi ứng dụng → giữ nút nguồn 15 giây, vào lại `;demo` → Sideload Content → Done, không cắm cáp.)
8. Thoát menu demo, bấm **nút Cửa hàng (Store)** (PW2 dùng nút này) → **Help & User Guides** → **Get started** → máy tự khởi động lại và chạy jailbreak.

## C. Sau jailbreak
1. Gõ `;uzb`, cắm máy tính, chép `update_hotfix_watchthis_custom.bin` vào gốc ổ KINDLE.
2. Rút cáp → Cài đặt → **Update Your Kindle** (thoát demo, dọn file).
3. Giải nén MRPI: chép `extensions` và `mrpackages` vào gốc ổ KINDLE; bỏ `KUALBooklet_*_install.bin` vào `mrpackages`.
4. Rút cáp, ô tìm kiếm gõ `;log mrpi` → thấy chữ "Hush, little baby…" là đang cài. Xong sẽ có **KUAL** trong Thư viện.
5. (Nên làm) chép thư mục `renameotabin` vào `extensions` → KUAL → Rename OTA Binaries → **Rename**.

## D. Dashboard (Claude làm tiếp)
Cắm Kindle vào máy tính và báo Claude: chép `kindle/extensions/dashboard` (kèm `url.conf`) vào `extensions/`,
rồi KUAL → **Dashboard → Bật dashboard**. Chép lại sách từ bản sao lưu nếu muốn.

### Dashboard mặc định
KUAL → Dashboard → **Mặc định: BẬT** (cài `/etc/upstart/dashboard.conf`, tạo cờ `/mnt/us/dashboard/autostart`):
- Mở máy / khởi động lại → ~40 giây sau dashboard tự chạy.
- Đang xem dashboard, bấm nút nguồn **1 lần** → tải ảnh mới ngay, vẫn ở dashboard.
- Bấm nhanh **2 lần** (trong 2 giây) → về Kindle đọc sách.
- Đang đọc sách mà Kindle đi ngủ (bấm nút nguồn hoặc tự ngủ), hoặc để yên không chạm
  `IDLE_RETURN_MIN` phút (mặc định 5, trong `config.sh`) → tự quay về dashboard.
- **Mặc định: TẮT** để thôi (job upstart vẫn nằm đó nhưng không làm gì khi thiếu cờ).

### Lịch chạy
- Kindle tự dậy cập nhật **đồng hồ** (ghép từ `clock/0.png…` tải trên Pages), không bật Wi-Fi:
  ban ngày mỗi phút; ban đêm (0h–8h) mỗi 30 phút — 0h05, 0h35… — cho đỡ hao pin (`NIGHT_CLOCK_MIN` trong `config.sh`).
- Tải ảnh mới: ban ngày (8h–24h) lúc :05 :20 :35 :50; ban đêm lúc 0h05 và 4h05.
- Máy tính 24/7 có task `KindleRenderTrigger` gọi GitHub vẽ ảnh lúc :00 :15 :30 :45 (lịch của GitHub hay trễ).
  Log: `claude_usage/trigger_render.log`.

Thử nhanh qua SSH: `echo 2 > /mnt/us/dashboard/test` → cứ 2 phút tải ảnh một lần và giữ Wi-Fi thêm 20 giây
sau mỗi lần tải để SSH vào được. Xoá file đó để về lịch thật.
