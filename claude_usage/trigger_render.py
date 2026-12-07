"""Lịch dự phòng: gọi GitHub vẽ lại ảnh dashboard (lịch cron của GitHub hay trễ hoặc bỏ lượt).

Chạy bằng Task Scheduler mỗi 15 phút (:00 :15 :30 :45). Tự bỏ qua ban đêm, trừ 0h và 4h,
khớp lịch Kindle tải ảnh (config.sh: DAY_START, DAY_EVERY_MIN, NIGHT_EVERY_H, FETCH_DELAY_MIN).
Cần `gh` đã đăng nhập.
"""
import os, shutil, subprocess, sys, time
from datetime import datetime, timedelta, timezone

REPO = "nguyenthedinh9797-bot/kindle-dashboard"
DAY_START, NIGHT_EVERY_H = 8, 4
LOG = os.path.join(os.path.dirname(os.path.abspath(__file__)), "trigger_render.log")

def log(msg):
    line = f"{datetime.now():%Y-%m-%d %H:%M:%S} {msg}\n"
    with open(LOG, "a", encoding="utf-8") as f:
        f.write(line)

def main():
    now = datetime.now(timezone(timedelta(hours=7)))
    if now.hour < DAY_START and not (now.hour % NIGHT_EVERY_H == 0 and now.minute < 15) and "--force" not in sys.argv:
        return
    gh = shutil.which("gh") or r"C:\Program Files\GitHub CLI\gh.exe"
    kw = dict(capture_output=True, text=True, timeout=60, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    env = dict(os.environ)
    # chạy từ Task Scheduler, gh đôi khi không đọc kịp token trong Credential Manager → thử lại
    for i in range(4):
        r = subprocess.run([gh, "workflow", "run", "render.yml", "-R", REPO], env=env, **kw)
        if r.returncode == 0:
            log("ok" + (f" (lần {i + 1})" if i else ""))
            break
        tok = subprocess.run([gh, "auth", "token"], **kw).stdout.strip()
        if tok:
            env["GH_TOKEN"] = tok
        time.sleep(10)
    else:
        log(f"lỗi {r.returncode}: {(r.stderr or r.stdout).strip()[:300]}")
    # giữ log gọn
    try:
        with open(LOG, encoding="utf-8") as f:
            lines = f.readlines()
        if len(lines) > 2000:
            with open(LOG, "w", encoding="utf-8") as f:
                f.writelines(lines[-1000:])
    except OSError:
        pass

if __name__ == "__main__":
    try:
        main()
    except BaseException as e:  # chạy bằng pythonw: không có cửa sổ, ghi lỗi ra log
        log(f"lỗi: {e!r}")
