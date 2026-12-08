"""Vẽ ảnh dashboard xám cho Kindle (bố cục A đã chốt).

python render.py --input sample.json --out dashboard.png
"""
import argparse, json, math, os
from datetime import date, datetime, timedelta
from PIL import Image, ImageDraw, ImageFont

W = int(os.environ.get("KINDLE_W", 1236))   # Paperwhite 11th gen: 1236x1648
H = int(os.environ.get("KINDLE_H", 1648))
M = 64
BLACK, DARK, MID, LIGHT, WHITE = 0, 70, 150, 215, 255

HERE = os.path.dirname(os.path.abspath(__file__))
LOGO = os.path.join(HERE, "assets", "logo_black.png")
FONT_CANDIDATES = {
    True:  [os.path.join(HERE, "fonts", "BeVietnamPro-Bold.ttf"), "C:/Windows/Fonts/segoeuib.ttf",
            "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"],
    False: [os.path.join(HERE, "fonts", "BeVietnamPro-Medium.ttf"), "C:/Windows/Fonts/segoeui.ttf",
            "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"],
}
FONT_ITALIC = [os.path.join(HERE, "fonts", "verse-italic.ttf"), "C:/Windows/Fonts/palai.ttf", "C:/Windows/Fonts/segoeuii.ttf",
               "/usr/share/fonts/truetype/dejavu/DejaVuSans-Oblique.ttf"]
_cache = {}
def F(size, bold=False, italic=False):
    k = (size, bold, italic)
    if k not in _cache:
        for p in (FONT_ITALIC if italic else FONT_CANDIDATES[bold]):
            if os.path.exists(p):
                _cache[k] = ImageFont.truetype(p, size); break
        else:
            _cache[k] = ImageFont.load_default(size)
    return _cache[k]

THU = ["T2", "T3", "T4", "T5", "T6", "T7", "Chúa Nhật"]

# ---------- dữ liệu ----------
def parse_t(s):
    return datetime.fromisoformat(s.replace("Z", "+00:00")) if s else None

def normalize_claude(raw, now):
    """Nhận nguyên văn JSON endpoint usage → số liệu gọn."""
    def pct(x):
        v = (x or {}).get("utilization", (x or {}).get("percent"))
        return None if v is None else float(v)
    def at(s):                                   # giờ đặt lại theo giờ VN (giờ của "now")
        t = parse_t(s)
        return t.astimezone(now.tzinfo) if t and now.tzinfo else t
    out = {}
    for key, name in (("five_hour", "h5"), ("seven_day", "week")):
        x = raw.get(key) or {}
        out[name] = {"pct": pct(x), "reset": at(x.get("resets_at"))}
    out["fable"] = {"pct": None, "reset": None}
    for it in raw.get("limits", []) or []:
        dn = (((it.get("scope") or {}).get("model") or {}).get("display_name") or "")
        if it.get("kind") == "weekly_scoped" and dn.lower() == "fable":
            out["fable"] = {"pct": pct(it), "reset": at(it.get("resets_at"))}
    wk = out["week"]
    if wk["reset"]:
        wk["start"] = wk["reset"] - timedelta(days=7)
        wk["elapsed"] = max(0.0, min(1.0, (now - wk["start"]) / timedelta(days=7)))
        wk["left"] = wk["reset"] - now
    return out

def money(v):
    if v is None: return "–"
    a = abs(v)
    def trim(x): return x.rstrip("0").rstrip(".") if "." in x else x
    if a >= 1e9: s = trim(f"{v/1e9:.1f}") + " tỷ"
    elif a >= 1e6: s = trim(f"{v/1e6:.1f}" if a < 1e8 else f"{v/1e6:.0f}") + "tr"
    elif a >= 1e3: s = f"{v/1e3:.0f}K"
    else: s = f"{v:.0f}"
    return s.replace(".", ",")

def delta(cur, prev):
    if not prev: return None
    return (cur - prev) / prev * 100

def left_str(td):
    if td is None: return ""
    h = int(td.total_seconds() // 3600); d, h = divmod(h, 24)
    if d: return f"còn {d} ngày {h} giờ"
    m = int(td.total_seconds() // 60) % 60
    return f"còn {h} giờ {m} phút" if h else f"còn {m} phút"

def reset_str(t, with_day=True):
    if not t: return ""
    return (f"{THU[t.weekday()]} " if with_day else "") + t.strftime("%H:%M")

# ---------- vẽ cơ bản ----------
def tw(d, s, f): return d.textlength(s, font=f)

def text(d, xy, s, size, bold=False, fill=BLACK, anchor="la"):
    d.text(xy, s, font=F(size, bold), fill=fill, anchor=anchor)

def tri(d, x, y, up, size=22, fill=BLACK):
    if up: pts = [(x, y + size), (x + size, y + size), (x + size / 2, y + size * 0.1)]
    else:  pts = [(x, y), (x + size, y), (x + size / 2, y + size * 0.9)]
    d.polygon(pts, fill=fill)

def delta_tag(d, x, y, dp, size=30, fill=BLACK, anchor_right=False):
    """▲ 28% — trả về bề rộng."""
    if dp is None: return 0
    ts = int(size * 0.72); s = f"{abs(dp):.0f}%"
    w = ts + 8 + tw(d, s, F(size, True))
    if anchor_right: x -= w
    tri(d, x, y + (size - ts) * 0.55, dp >= 0, ts, fill)
    text(d, (x + ts + 8, y), s, size, True, fill)
    return w

def bar(d, x, y, w, h, pct, ghost=None, ticks=0, border=4):
    r = h // 2
    d.rounded_rectangle([x, y, x + w, y + h], r, fill=WHITE)
    if ghost and w * ghost > h:
        d.rounded_rectangle([x, y, x + w * ghost, y + h], r, fill=LIGHT)
    if pct:
        d.rounded_rectangle([x, y, x + max(h, w * min(pct, 100) / 100), y + h], r, fill=BLACK)
    d.rounded_rectangle([x, y, x + w, y + h], r, outline=BLACK, width=border)
    if ghost:  # ▼ "bây giờ"
        gx = x + w * ghost
        k = min(13, h * 0.5)
        d.polygon([(gx - k, y - 2 * k - 4), (gx + k, y - 2 * k - 4), (gx, y - 4)], fill=BLACK)
    for i in range(1, ticks):
        tx = x + w * i / ticks
        col = WHITE if pct and tx < x + w * pct / 100 else MID
        d.line([tx, y + h * 0.15, tx, y + h * 0.85], fill=col, width=3)

def chip(d, x, y, s, size, inv=True, anchor_right=False):
    f = F(size, True); pw = tw(d, s, f) + size; ph = size * 1.4
    if anchor_right: x -= pw
    d.rounded_rectangle([x, y, x + pw, y + ph], ph / 2, fill=BLACK if inv else WHITE, outline=BLACK, width=3)
    d.text((x + pw / 2, y + ph / 2), s, font=f, fill=WHITE if inv else BLACK, anchor="mm")
    return pw

def rule(d, y, w=4, fill=BLACK): d.rectangle([M, y, W - M, y + w - 1], fill=fill)

# ---------- biểu tượng ----------
def camera(d, cx, cy, s, fg, bg):
    """Máy ảnh nhỏ, tâm (cx,cy), rộng s."""
    w, h = s, s * 0.68
    x0, y0 = cx - w / 2, cy - h / 2 + s * 0.06
    d.rounded_rectangle([x0 + w * 0.3, y0 - h * 0.22, x0 + w * 0.62, y0 + 2], 3, fill=fg)   # gù
    d.rounded_rectangle([x0, y0, x0 + w, y0 + h], s * 0.12, fill=fg)                       # thân
    r = h * 0.3; ly = y0 + h * 0.52
    d.ellipse([cx - r, ly - r, cx + r, ly + r], fill=bg)                                   # ống kính
    r2 = r * 0.55
    d.ellipse([cx - r2, ly - r2, cx + r2, ly + r2], fill=fg)
    d.ellipse([x0 + w * 0.78, y0 + h * 0.14, x0 + w * 0.88, y0 + h * 0.28], fill=bg)       # đèn

def cake(d, cx, cy, s, fg, bg):
    """Bánh kem 1 nến nhỏ, tâm (cx,cy), rộng s – đánh dấu ngày sinh nhật."""
    w, h = s, s * 0.5
    x0, y0 = cx - w / 2, cy - h / 2 + s * 0.18
    d.rounded_rectangle([x0, y0, x0 + w, y0 + h], s * 0.08, fill=fg)                       # thân bánh
    k = max(2, int(s * 0.06))
    for i in range(3):                                                                    # lớp kem gợn sóng
        a = x0 + w * i / 3
        d.ellipse([a + 2, y0 + h * 0.28 - k, a + w / 3 - 2, y0 + h * 0.28 + k], fill=bg)
    cw = max(3, s * 0.1)
    d.rectangle([cx - cw / 2, y0 - s * 0.28, cx + cw / 2, y0], fill=fg)                    # nến
    fy = y0 - s * 0.28
    d.polygon([(cx, fy - s * 0.24), (cx - s * 0.09, fy - s * 0.06), (cx + s * 0.09, fy - s * 0.06)], fill=fg)  # lửa

def sun(d, cx, cy, r, fill=BLACK):
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=fill)
    for i in range(8):
        a = i * math.pi / 4
        d.line([cx + math.cos(a) * r * 1.35, cy + math.sin(a) * r * 1.35,
                cx + math.cos(a) * r * 1.8, cy + math.sin(a) * r * 1.8], fill=fill, width=max(3, int(r * 0.22)))

def cloud(d, x, y, w, fill=DARK, outline=None):
    h = w * 0.55
    parts = [(x, y + h * 0.35, x + w * 0.5, y + h), (x + w * 0.2, y, x + w * 0.7, y + h * 0.8),
             (x + w * 0.45, y + h * 0.2, x + w, y + h)]
    if outline is not None:
        for (a, b, c, e) in parts: d.ellipse([a - 5, b - 5, c + 5, e + 5], fill=outline)
    for p in parts: d.ellipse(p, fill=fill)
    d.rectangle([x + w * 0.25, y + h * 0.6, x + w * 0.75, y + h], fill=fill)

def weather_icon(d, x, y, s, code):
    """WMO weather code → hình vẽ trong ô s×s."""
    c = code or 0
    if c <= 1:
        sun(d, x + s / 2, y + s / 2, s * 0.24)
    elif c == 2:
        sun(d, x + s * 0.36, y + s * 0.34, s * 0.17)
        cloud(d, x + s * 0.22, y + s * 0.42, s * 0.78, DARK, WHITE)
    elif c in (45, 48) or c == 3:
        cloud(d, x + s * 0.05, y + s * 0.2, s * 0.9, DARK)
        if c in (45, 48):
            for i in range(3): d.line([x + s * 0.1, y + s * (0.78 + i * 0.09), x + s * 0.9, y + s * (0.78 + i * 0.09)], fill=MID, width=4)
    else:
        cloud(d, x + s * 0.05, y + s * 0.08, s * 0.9, DARK)
        for i in range(3):
            lx = x + s * (0.28 + i * 0.22)
            d.line([lx, y + s * 0.68, lx - s * 0.08, y + s * 0.95], fill=BLACK, width=5)
        if c >= 95:
            d.polygon([(x + s * .5, y + s * .55), (x + s * .38, y + s * .8), (x + s * .5, y + s * .8), (x + s * .42, y + s), (x + s * .64, y + s * .72), (x + s * .52, y + s * .72)], fill=BLACK)

WMO_VI = {0: "Trời quang", 1: "Nắng", 2: "Nắng, ít mây", 3: "Nhiều mây", 45: "Sương mù", 48: "Sương mù",
          51: "Mưa phùn", 53: "Mưa phùn", 55: "Mưa phùn", 61: "Mưa nhỏ", 63: "Mưa", 65: "Mưa to",
          80: "Mưa rào", 81: "Mưa rào", 82: "Mưa rào to", 95: "Dông", 96: "Dông", 99: "Dông"}

def paste_logo(img, x, y, h):
    if not os.path.exists(LOGO): return 0
    lg = Image.open(LOGO).convert("L")
    w = int(lg.width * h / lg.height)
    lg = lg.resize((w, h), Image.LANCZOS)
    img.paste(lg, (int(x), int(y)))
    return w

# ---------- đồng hồ ----------
# Chữ số đặt trong ô rộng bằng nhau để Kindle tự ghép giờ hiện tại từ ảnh từng chữ số (clock/0.png …).
CLOCK_SIZE, CLOCK_Y = 72, 30                   # cỡ chữ, mép trên dòng chữ (ở ảnh gốc)
CLOCK_GLYPHS = "0123456789:"

def clock_layout(k=1.0):
    f = F(round(CLOCK_SIZE * k), True)
    cw = math.ceil(max(f.getlength(ch) for ch in "0123456789"))
    cc = math.ceil(f.getlength(":"))
    x0, top, x1, bot = f.getbbox("0123456789:", anchor="la")
    return {"f": f, "cw": cw, "cc": cc, "top": top, "h": bot - top + 1, "w": 4 * cw + cc}

def clock_glyph(ch, cl):
    w = cl["cc"] if ch == ":" else cl["cw"]
    g = Image.new("L", (w, cl["h"]), WHITE)
    ImageDraw.Draw(g).text((w / 2, -cl["top"]), ch, font=cl["f"], fill=BLACK, anchor="ma")
    return g

def paste_clock(img, s, x, y, cl):
    for ch in s:
        g = clock_glyph(ch, cl)
        img.paste(g, (int(x), int(y)))
        x += g.width

# ---------- các khối ----------
BRAND_LINE = "THEDINH - SEESONWEDDING"

def top_band(img, d, c, data, now):
    y0 = 36
    # trên cùng bên trái: tên thương hiệu, chữ in giãn nhẹ
    x = M
    for ch in BRAND_LINE:
        text(d, (x, y0 + 4), ch, 30, True, BLACK)
        x += tw(d, ch, F(30, True)) + 3
    # trái: tuần này
    wk = c["week"]; p = wk["pct"]
    big = "–" if p is None else f"{p:.0f}%"
    l1 = f"đặt lại {reset_str(wk['reset'])}" if wk["reset"] else ""
    l2 = left_str(wk.get("left"))
    def need(fs): return max(tw(d, l1, F(fs, True)), tw(d, l2, F(fs)))
    def room_for(bs): return (W - M - 450 - 20) - (M + tw(d, big, F(bs, True)) + 18)   # chừa chỗ cho khối thời tiết
    # số % thu nhỏ dần (không dưới 150) tới khi 2 dòng bên cạnh vừa ở cỡ chữ 24 mà không đè vạch kẻ
    bs = 210
    while bs > 150 and room_for(bs) < need(24): bs -= 6
    text(d, (M - 8, y0 + 222), big, bs, True, BLACK, "ls")
    bx = M + tw(d, big, F(bs, True)) + 18
    room = room_for(bs)
    fs = 30
    while fs > 18 and need(fs) > room: fs -= 1
    text(d, (bx, y0 + 120), l1, fs, True, BLACK)
    text(d, (bx, y0 + 120 + fs + 12), l2, fs, False, DARK)
    # phải: logo · giờ · thời tiết
    rx = W - M
    d.line([rx - 450, y0 + 8, rx - 450, y0 + 222], fill=LIGHT, width=3)
    lx = rx - 420
    paste_logo(img, lx, y0 + 10, 66)
    cl = clock_layout()
    paste_clock(img, now.strftime("%H:%M"), rx - cl["w"], y0 - 6 + cl["top"], cl)
    wt = data.get("weather") or {}
    text(d, (rx, y0 + 80), f"{THU[now.weekday()]} {now.day}/{now.month} · {wt.get('city', '')}".rstrip(" ·"), 28, False, DARK, "ra")
    if wt:
        weather_icon(d, lx - 4, y0 + 128, 88, wt.get("code"))
        text(d, (lx + 98, y0 + 120), f"{wt.get('temp', 0):.0f}°", 68, True)
        tx = lx + 98 + tw(d, f"{wt.get('temp', 0):.0f}°", F(68, True)) + 12
        text(d, (tx, y0 + 132), WMO_VI.get(wt.get("code"), ""), 26, True, BLACK)
        sub = f"{wt.get('tmin', 0):.0f}–{wt.get('tmax', 0):.0f}°"
        if wt.get("rain") is not None: sub += f" · mưa {wt['rain']:.0f}%"
        text(d, (tx, y0 + 168), sub, 24, False, DARK)
    rule(d, y0 + 244, 6)
    return y0 + 250

VERSES = os.path.join(HERE, "verses.json")

def verse_of_day(now):
    try:
        with open(VERSES, encoding="utf-8") as f: vs = json.load(f)
    except Exception:
        return None
    return vs[now.timetuple().tm_yday % len(vs)] if vs else None

def wrap(d, s, f, maxw):
    lines, cur = [], ""
    for wd in s.split():
        t = (cur + " " + wd).strip()
        if tw(d, t, f) <= maxw: cur = t
        else: lines.append(cur); cur = wd
    return lines + [cur] if cur else lines

WEEK_H = 84; NEXT_H = 54

def week_bar(d, c, data, now, y):
    """2 tuần: hàng 1 = tuần Claude (tô đen theo %), hàng 2 = tuần sau. 📷 = ngày đi show.
    Dưới cùng: câu Kinh Thánh trong ngày."""
    wk = c["week"]; p = wk["pct"] or 0
    shows = set(data.get("shows", []))
    x, w, h = M, W - 2 * M, WEEK_H
    by = y + 44
    # 7 ô = 7 ngày lịch: lấy nửa đêm gần mốc bắt đầu tuần Claude nhất (đặt lại 20:59 T7 → ô đầu là Chúa Nhật),
    # để ▼ "bây giờ" và phần xám luôn rơi đúng ô hôm nay thay vì lệch gần 1 ngày.
    ws = wk.get("start") or (now - timedelta(days=now.weekday()))
    start = (ws + timedelta(hours=12)).replace(hour=0, minute=0, second=0, microsecond=0)
    ghost = max(0.002, min(1.0, (now - start) / timedelta(days=7)))
    bar(d, x, by, w, h, p, ghost=ghost, ticks=7)
    cw = w / 7
    fill_x = x + max(h, w * min(p, 100) / 100)
    ny = by + h + 54                      # hàng tuần sau
    d.rounded_rectangle([x, ny, x + w, ny + NEXT_H], NEXT_H // 2, outline=BLACK, width=3)
    for i in range(1, 7):
        tx = x + cw * i
        d.line([tx, ny + NEXT_H * .2, tx, ny + NEXT_H * .8], fill=LIGHT, width=3)
    bdays = {(b["month"], b["day"]) for b in data.get("birthdays", [])}
    def icons(day, cx, cy, s, on_black):
        """📷 ngày đi show, 🎂 sinh nhật; có cả hai thì đặt cạnh nhau."""
        fns = ([camera] if day.strftime("%Y-%m-%d") in shows else []) + ([cake] if (day.month, day.day) in bdays else [])
        fg, bg = (WHITE, BLACK) if on_black else (BLACK, WHITE)
        for k, fn in enumerate(fns):
            fn(d, cx + (k - (len(fns) - 1) / 2) * s * 1.3, cy, s, fg, bg)
    for i in range(7):
        day = start + timedelta(days=i)
        cx = x + cw * i + cw / 2
        icons(day, cx, by + h / 2, 42, cx < fill_x - 10)
        icons(day + timedelta(days=7), cx, ny + NEXT_H / 2, 32, False)
        lab = THU[day.weekday()]
        if day.date() == now.date():
            lw = tw(d, lab, F(27, True))
            tri(d, cx - (lw + 26) / 2, by + h + 17, True, 18)
            text(d, (cx + 13, by + h + 12), lab, 27, True, BLACK, "ma")
        else:
            text(d, (cx, by + h + 12), lab, 27, False, MID, "ma")
    yv = ny + NEXT_H + 50
    v = verse_of_day(now)
    if v:
        f = F(36, False, True)
        lines = wrap(d, "“" + v[0] + "”", f, w - 40)[:2]
        for k, ln in enumerate(lines):
            d.text((W / 2, yv + k * 48), ln, font=f, fill=BLACK, anchor="ma")
        text(d, (W / 2, yv + len(lines) * 48 + 8), (v[2] + " · " if len(v) > 2 else "") + v[1], 26, False, MID, "ma")
    return yv + 2 * 48 + 40

BDAY_AHEAD = 14   # nhắc sinh nhật trước bao nhiêu ngày

def next_birthday(data, now):
    """(số ngày nữa, tên) của sinh nhật gần nhất trong BDAY_AHEAD ngày tới, hoặc None."""
    best = None
    for b in data.get("birthdays", []):
        for yr in (now.year, now.year + 1):
            try: n = (date(yr, b["month"], b["day"]) - now.date()).days
            except ValueError: continue          # 29/2 năm không nhuận
            if n >= 0:
                if n <= BDAY_AHEAD and (best is None or n < best[0]): best = (n, b["name"])
                break
    return best

def birthday_note(d, data, now, cy):
    """1 dòng nhắc giữa khối trên cùng và thanh tuần: sắp tới sinh nhật ai, còn mấy ngày, nên làm gì."""
    nb = next_birthday(data, now)
    if not nb: return
    n, name = nb
    if n == 0:   head, tail = f"Hôm nay sinh nhật {name}", ""
    elif n == 1: head, tail = f"Mai sinh nhật {name}", " · gói quà, viết thiệp"
    elif n <= 7: head, tail = f"Sinh nhật {name}", f" · còn {n} ngày · đặt bánh, chuẩn bị quà"
    else:        head, tail = f"Sinh nhật {name}", f" · còn {n} ngày · chọn quà"
    fb, fr, s = F(32, True), F(30), 40
    tot = s + 16 + tw(d, head, fb) + tw(d, tail, fr)
    x = (W - tot) / 2
    if n == 0:   # đúng ngày: nền đen chữ trắng cho nổi
        d.rounded_rectangle([x - 28, cy - 34, x + tot + 28, cy + 34], 34, fill=BLACK)
    fg, bg = (WHITE, BLACK) if n == 0 else (BLACK, WHITE)
    cake(d, x + s / 2, cy - 4, s, fg, bg)
    x += s + 16
    d.text((x, cy), head, font=fb, fill=fg, anchor="lm")
    d.text((x + tw(d, head, fb), cy), tail, font=fr, fill=WHITE if n == 0 else DARK, anchor="lm")

def claude_row(d, c, y):
    items = [("Tuần", c["week"], True), ("Phiên 5 giờ", c["h5"], False), ("Fable", c["fable"], True)]
    gap = 44; cw = (W - 2 * M - 2 * gap) / 3
    for i, (lab, x, day) in enumerate(items):
        x0 = M + i * (cw + gap)
        text(d, (x0, y), lab, 27, True, DARK)
        text(d, (x0 + cw, y - 6), "–" if x["pct"] is None else f"{x['pct']:.0f}%", 40, True, BLACK, "ra")
        bar(d, x0, y + 48, cw, 26, x["pct"] or 0)
        if x["reset"]: text(d, (x0, y + 86), "đặt lại " + reset_str(x["reset"], day), 24, False, MID)
    return y + 116

def target_bars(d, data, now, y, y_end, view="month"):
    """Mỗi thương hiệu 1 thanh ngang: tên + % đạt mục tiêu. ▼ = phần thời gian đã trôi."""
    import calendar
    brands = data.get("brands", [])
    if view == "month":
        dim = calendar.monthrange(now.year, now.month)[1]
        elapsed = (now.day - 1 + now.hour / 24) / dim
        key = "month"
    else:
        start = datetime(now.year, 1, 1, tzinfo=now.tzinfo)
        elapsed = (now - start) / (datetime(now.year + 1, 1, 1, tzinfo=now.tzinfo) - start)
        key = "year"
    for i, b in enumerate(brands):
        tgt = b.get(key + "_target") or 0
        val = b.get(key)
        pct = val / tgt * 100 if (tgt and val is not None) else None
        ry = y + i * BRAND_ROW
        text(d, (M, ry), b["name"], 24, True, FADE)
        text(d, (W - M, ry - 2), "–" if pct is None else f"{pct:.0f}%", 26, True, BLACK, "ra")
        bar(d, M, ry + 38, W - 2 * M, 16, pct or 0, ghost=elapsed, border=3)

BRAND_ROW = 76
FADE = 178   # tên thương hiệu mờ 70%

TABS_VIEW = [("month", "Tháng"), ("year", "Năm")]

def tab_bar(d, view):
    """Nút Tháng | Năm ở đáy. Trả về toạ độ để Kindle bắt chạm."""
    w_each, h = 220, 80
    x, y0 = (W - 2 * w_each) / 2, H - 120
    d.rounded_rectangle([x, y0, x + 2 * w_each, y0 + h], h / 2, outline=BLACK, width=4)
    zones = []
    for k, (key, lab) in enumerate(TABS_VIEW):
        bx = x + k * w_each
        if key == view:
            d.rounded_rectangle([bx + 6, y0 + 6, bx + w_each - 6, y0 + h - 6], (h - 12) / 2, fill=BLACK)
        text(d, (bx + w_each / 2, y0 + h / 2), lab, 34, True, WHITE if key == view else BLACK, "mm")
        zones.append({"key": key, "x0": int(bx), "x1": int(bx + w_each), "y0": int(y0), "y1": int(y0 + h)})
    return zones

def render(data, view="month"):
    now = parse_t(data.get("now")) or datetime.now().astimezone()
    c = normalize_claude(data.get("claude", {}), now)
    img = Image.new("L", (W, H), WHITE)
    d = ImageDraw.Draw(img)
    y_top = top_band(img, d, c, data, now)
    # chiều cao từng khối → chia đều khoảng trống còn lại
    n_br = len(data.get("brands", []))
    h_week, h_claude, h_br = 44 + WEEK_H + 54 + NEXT_H + 50 + 48 + 40 - 30, 112, n_br * BRAND_ROW - (BRAND_ROW - 54)
    y_bot = H - 140
    gap = (y_bot - y_top - h_week - h_claude - h_br) / 4
    y = y_top + gap
    birthday_note(d, data, now, y_top + (gap - 30) / 2)
    week_bar(d, c, data, now, y - 30)
    y += h_week + gap
    rule(d, y - gap / 2, 2, LIGHT)
    claude_row(d, c, y)
    y += h_claude + gap
    rule(d, y - gap / 2, 2, LIGHT)
    target_bars(d, data, now, y, y_bot, view)
    tab_bar(d, view)
    return img

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--input", default="sample.json")
    ap.add_argument("--out", default="dashboard.png")
    ap.add_argument("--view", default="month", choices=[k for k, _ in TABS_VIEW])
    ap.add_argument("--size", default="", help="cỡ màn Kindle, vd 758x1024 (Paperwhite 2)")
    ap.add_argument("--clock-dir", default="", help="xuất ảnh từng chữ số + clock.conf để Kindle tự vẽ giờ")
    a = ap.parse_args()
    with open(a.input, encoding="utf-8") as f:
        data = json.load(f)
    img = render(data, a.view)
    if a.size:                                   # vẽ to rồi thu nhỏ cho nét, chừa lề trắng nếu lệch tỉ lệ
        tw_, th_ = map(int, a.size.lower().split("x"))
        k = min(tw_ / W, th_ / H)
        small = img.resize((round(W * k), round(H * k)), Image.LANCZOS)
        img = Image.new("L", (tw_, th_), WHITE)
        ox, oy = (tw_ - small.width) // 2, (th_ - small.height) // 2
        img.paste(small, (ox, oy))
        # vẽ lại đồng hồ ở đúng cỡ màn (để trùng từng điểm ảnh với chữ số Kindle sẽ ghép)
        big, cl = clock_layout(), clock_layout(k)
        rx = W - M
        bx0, by0 = (rx - big["w"]) * k + ox - 2, (CLOCK_Y + big["top"]) * k + oy - 2
        ImageDraw.Draw(img).rectangle([bx0, by0, rx * k + ox + 2, by0 + big["h"] * k + 4], fill=WHITE)
        cx, cy = round(rx * k) + ox - cl["w"], round((CLOCK_Y + big["top"]) * k) + oy
        now = parse_t(data.get("now")) or datetime.now().astimezone()
        paste_clock(img, now.strftime("%H:%M"), cx, cy, cl)
        if a.clock_dir:
            os.makedirs(a.clock_dir, exist_ok=True)
            for ch in CLOCK_GLYPHS:
                clock_glyph(ch, cl).save(os.path.join(a.clock_dir, "colon.png" if ch == ":" else f"{ch}.png"))
            with open(os.path.join(a.clock_dir, "clock.conf"), "w", newline="\n") as f:
                f.write(f"CLOCK_X={cx}\nCLOCK_Y={cy}\nCLOCK_CW={cl['cw']}\nCLOCK_CC={cl['cc']}\n")
    img.save(a.out, optimize=True)
    print("saved", a.out)
