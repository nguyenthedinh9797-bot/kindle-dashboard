"""Chạy trên máy tính 24/7: đọc token Claude Code → gọi endpoint usage → gửi nguyên văn lên Apps Script.

Endpoint usage này CHƯA được Anthropic công bố chính thức, có thể đổi bất cứ lúc nào.
Cấu hình: tạo file config.json cạnh script này (KHÔNG đưa lên GitHub):
  {"apps_script_url": "https://script.google.com/macros/s/.../exec", "secret": "..."}
Đăng nhập riêng cho script (không đụng app Claude desktop), PowerShell:
  $env:CLAUDE_CONFIG_DIR="$HOME/.claude-kindle"; claude      → gõ /login, xong thì /exit
Chạy thử:  python push_usage.py
"""
import json, os, sys, time, urllib.request, urllib.error

HERE = os.path.dirname(os.path.abspath(__file__))
# Ưu tiên thư mục đăng nhập riêng ~/.claude-kindle, không có thì dùng ~/.claude.
_HOME = os.path.expanduser("~")
CREDS = next((p for p in (os.path.join(_HOME, ".claude-kindle", ".credentials.json"),
                          os.path.join(_HOME, ".claude", ".credentials.json"))
              if os.path.exists(p)), os.path.join(_HOME, ".claude-kindle", ".credentials.json"))
USAGE_URL = "https://api.anthropic.com/api/oauth/usage"
TOKEN_URL = "https://console.anthropic.com/v1/oauth/token"
CLIENT_ID = "9d1c250a-e61b-44d9-88ed-5944d1962f5e"   # client id công khai của Claude Code
LOG = os.path.join(HERE, "push_usage.log")

def log(msg):
    line = time.strftime("%Y-%m-%d %H:%M:%S ") + msg
    try: print(line)
    except (UnicodeEncodeError, OSError): pass
    try:
        with open(LOG, "a", encoding="utf-8") as f: f.write(line + "\n")
    except OSError:
        pass

def http(url, data=None, headers=None, method=None):
    body = json.dumps(data).encode() if data is not None else None
    req = urllib.request.Request(url, data=body, method=method or ("POST" if body else "GET"),
                                 headers={"Content-Type": "application/json", "User-Agent": "kindle-dashboard",
                                          **(headers or {})})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read().decode() or "{}")

def load_creds():
    with open(CREDS, encoding="utf-8") as f:
        c = json.load(f)
    if not (c.get("claudeAiOauth") or {}).get("refreshToken"):
        raise SystemExit(f"chưa đăng nhập: {CREDS} không có token – xem hướng dẫn đầu file")
    return c

def refresh(creds):
    """Làm mới token khi sắp hết hạn, ghi lại vào file để Claude Code dùng tiếp."""
    o = creds["claudeAiOauth"]
    r = http(TOKEN_URL, {"grant_type": "refresh_token", "refresh_token": o["refreshToken"], "client_id": CLIENT_ID})
    o["accessToken"] = r["access_token"]
    if r.get("refresh_token"): o["refreshToken"] = r["refresh_token"]
    o["expiresAt"] = int((time.time() + r.get("expires_in", 3600)) * 1000)
    tmp = CREDS + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f: json.dump(creds, f)
    os.replace(tmp, CREDS)
    log("đã làm mới token")

def get_usage():
    creds = load_creds()
    if creds["claudeAiOauth"].get("expiresAt", 0) < (time.time() + 300) * 1000:
        refresh(creds); creds = load_creds()
    tok = creds["claudeAiOauth"]["accessToken"]
    hdr = {"Authorization": f"Bearer {tok}", "anthropic-beta": "oauth-2025-04-20"}
    try:
        return http(USAGE_URL, headers=hdr)
    except urllib.error.HTTPError as e:
        if e.code != 401: raise
        refresh(creds)                       # token bị thu hồi sớm → làm mới rồi thử lại
        tok = load_creds()["claudeAiOauth"]["accessToken"]
        return http(USAGE_URL, headers={**hdr, "Authorization": f"Bearer {tok}"})

def main():
    with open(os.path.join(HERE, "config.json"), encoding="utf-8") as f:
        cfg = json.load(f)
    usage = get_usage()
    r = http(cfg["apps_script_url"], {"token": cfg["secret"], "usage": usage})
    log(f"gửi xong: ok={r.get('ok')} 5h={(usage.get('five_hour') or {}).get('utilization')} "
        f"tuần={(usage.get('seven_day') or {}).get('utilization')}")

if __name__ == "__main__":
    try:
        main()
    except BaseException as e:
        log(f"LỖI: {e}")
        sys.exit(1)
