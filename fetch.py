"""GitHub Actions: lấy JSON từ Apps Script + thời tiết Sài Gòn (Open-Meteo), gộp lại → data.json.

Biến môi trường: APPS_SCRIPT_URL, APPS_SCRIPT_TOKEN, BIRTHDAYS (tuỳ chọn)
"""
import json, os, sys, urllib.parse, urllib.request

LAT, LON, CITY = 10.78, 106.70, "Sài Gòn"

def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "kindle-dashboard"})
    with urllib.request.urlopen(req, timeout=40) as r:
        return json.loads(r.read().decode())

def weather():
    q = urllib.parse.urlencode({
        "latitude": LAT, "longitude": LON, "timezone": "Asia/Ho_Chi_Minh", "forecast_days": 1,
        "current": "temperature_2m,weather_code",
        "daily": "temperature_2m_min,temperature_2m_max,precipitation_probability_max"})
    w = get("https://api.open-meteo.com/v1/forecast?" + q)
    cur, day = w["current"], w["daily"]
    return {"city": CITY, "code": cur["weather_code"], "temp": cur["temperature_2m"],
            "tmin": day["temperature_2m_min"][0], "tmax": day["temperature_2m_max"][0],
            "rain": day["precipitation_probability_max"][0]}

def birthdays():
    """Ngày sinh nhật người nhà lấy từ GitHub Secret BIRTHDAYS (không ghi vào repo public),
    dạng "05/10 vợ; 12/12 con gái" (ngày/tháng rồi tên)."""
    out = []
    for part in os.environ.get("BIRTHDAYS", "").split(";"):
        dm, _, name = part.strip().partition(" ")
        if not dm: continue
        d, m = (int(x) for x in dm.replace("-", "/").split("/"))
        out.append({"day": d, "month": m, "name": name.strip()})
    return out

def main(out="data.json"):
    url = os.environ["APPS_SCRIPT_URL"]
    data = get(url + ("&" if "?" in url else "?") + "token=" + urllib.parse.quote(os.environ["APPS_SCRIPT_TOKEN"]))
    if not data.get("ok"):
        sys.exit(f"Apps Script trả lỗi: {data.get('error')}")
    for e in data.get("errors", []):
        print("cảnh báo:", e)
    try:
        data["weather"] = weather()
    except Exception as e:
        print("cảnh báo: thời tiết lỗi", e)
    try:
        data["birthdays"] = birthdays()
    except Exception as e:
        print("cảnh báo: BIRTHDAYS sai định dạng", e)
    with open(out, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False)
    print("ok", out)

if __name__ == "__main__":
    main(*sys.argv[1:])
