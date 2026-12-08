# Dashboard Kindle – Seeson

```
Máy tính 24/7 ──(usage Claude)──▶ Apps Script ◀──(lịch + Sheet Seeson)
                                       │ JSON (?token=)
                              GitHub Actions: fetch.py + render.py
                                       │ month.png / year.png
                              GitHub Pages /<đoạn-bí-mật>/
                                       │
                                    Kindle (loop.sh)
```

## Bước 1 – Apps Script
1. Vào https://script.google.com → **New project**, đặt tên `Kindle Dashboard`.
2. Dán toàn bộ `apps_script/Code.gs`.
3. **Project Settings → Script Properties → Add**:
   - `SECRET` = một chuỗi ngẫu nhiên dài (giữ kín)
   - `SHEET_ID` = ID sheet doanh số (đoạn giữa `/d/` và `/edit` trong link)
4. Chạy hàm `testGet` một lần → cấp quyền Calendar + Sheets → xem Log có ngày show và doanh số Seeson.
5. **Deploy → New deployment → Web app**: *Execute as: Me*, *Who has access: Anyone*. Chép link `/exec`.
6. Khi sửa code: **Deploy → Manage deployments → ✏️ → Version: New version → Deploy** (giữ nguyên link).

## Bước 2 – Máy tính 24/7 lấy mức dùng Claude
1. Cài Claude Code CLI rồi đăng nhập **vào thư mục riêng** (app Claude desktop không để token ở `~/.claude`). Trong PowerShell:
   ```powershell
   $env:CLAUDE_CONFIG_DIR="$HOME\.claude-kindle"; claude
   ```
   Đăng nhập xong gõ `/exit`. Script tự đọc `~/.claude-kindle/.credentials.json` và tự làm mới token. Đừng dùng thư mục này cho việc khác, nếu không token có thể bị đá nhau.
2. Tạo `claude_usage/config.json` (file này bị .gitignore, không lên GitHub):
   ```json
   {"apps_script_url": "https://script.google.com/macros/s/XXX/exec", "secret": "SECRET-ở-bước-1"}
   ```
3. Chạy thử: `python claude_usage/push_usage.py` → thấy `gửi xong: ok=True`.
4. Cho chạy 5 phút/lần (PowerShell, đã cài trên máy này với tên `KindleClaudeUsage`):
   ```powershell
   $a = New-ScheduledTaskAction -Execute (Get-Command pythonw).Source -Argument '"F:\VĂN PHÒNG AI\KINDLE BÁO CÁO\claude_usage\push_usage.py"'
   $t = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 5)
   Register-ScheduledTask -TaskName KindleClaudeUsage -Action $a -Trigger $t -Force
   ```
   Xem kết quả trong `claude_usage/push_usage.log`.
5. Lịch dự phòng vẽ ảnh (cron của GitHub hay trễ/bỏ lượt) – máy tính gọi workflow lúc :00 :15 :30 :45, ban đêm chỉ 0h và 4h:
   ```powershell
   $a = New-ScheduledTaskAction -Execute (Get-Command pythonw).Source -Argument '"F:\VĂN PHÒNG AI\KINDLE BÁO CÁO\claude_usage\trigger_render.py"'
   $t = New-ScheduledTaskTrigger -Once -At (Get-Date -Minute 0 -Second 0).AddHours(1) -RepetitionInterval (New-TimeSpan -Minutes 15)
   Register-ScheduledTask -TaskName KindleRenderTrigger -Action $a -Trigger $t -Force
   ```
   Cần `gh` đã đăng nhập. Log: `claude_usage/trigger_render.log`.
> Endpoint usage chưa được công bố chính thức, có thể đổi. Token hết hạn thì script tự làm mới và ghi lại vào file credentials.

## Bước 3 – GitHub
1. Tạo repo public, đẩy thư mục này lên (không có `config.json`, không có `demo/`).
2. **Settings → Pages → Source: GitHub Actions**.
3. **Settings → Secrets and variables → Actions**, thêm:
   - `APPS_SCRIPT_URL` = link `/exec`
   - `APPS_SCRIPT_TOKEN` = SECRET ở bước 1
   - `PAGES_SECRET` = một chuỗi ngẫu nhiên khác (vd `k7Qz2...`), là đoạn bí mật trong đường dẫn ảnh
   - `BIRTHDAYS` (tuỳ chọn) = sinh nhật người nhà, dạng `ngày/tháng tên; …` (vd `01/01 bố; 15/08 mẹ`).
     Kindle vẽ 🎂 vào đúng ngày và nhắc trước 14 ngày ở dòng trên thanh tuần. Để trong Secret vì repo public.
4. **Actions → Vẽ dashboard Kindle → Run workflow** để chạy thử.
5. Ảnh: `https://<tên-github>.github.io/<tên-repo>/<PAGES_SECRET>/month.png` (và `year.png`).

Lịch chạy (giờ VN): 8h–24h 15 phút/lần, 0h và 4h. GitHub có thể trễ vài phút, và repo không có commit 60 ngày thì GitHub tắt lịch – vào Actions bật lại.

## Bước 4 – Kindle
1. Jailbreak theo đúng firmware (Cài đặt → Tùy chọn thiết bị → Thông tin thiết bị), xem hướng dẫn hiện hành tại https://kindlemodding.org, rồi cài **KUAL**.
2. Tạo `kindle/extensions/dashboard/bin/url.conf` (không lên GitHub) với 1 dòng: `BASE_URL="https://<tên>.github.io/kindle-dashboard/<PAGES_SECRET>"`.
3. Cắm Kindle vào máy, chép thư mục `kindle/extensions/dashboard` vào `extensions/` trên Kindle.
4. Mở **KUAL** trong Thư viện → **Dashboard → Bật dashboard**.
   - Chạm màn hình trong 30 giây sau mỗi lần làm mới = đổi **Tháng ↔ Năm**.
   - Bấm nút nguồn 1 lần = thoát về Kindle bình thường.
   - Pin dưới 15% hiện cảnh báo ở góc trên.

## Chạy thử ở máy
```powershell
python render.py --input sample.json --view month --out demo/thang.png
```
