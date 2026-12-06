/**
 * Kho trung gian cho dashboard Kindle.
 *  - doPost: nhận nguyên văn số liệu usage Claude từ máy tính 24/7, lưu lại.
 *  - doGet:  trả 1 JSON: claude + ngày đi show + doanh số các thương hiệu.
 * Cả hai đều bắt buộc có token bí mật (Script Properties → SECRET).
 *
 * Cài đặt: Project Settings → Script Properties, thêm:
 *   SECRET   = chuỗi bí mật dài (vd 40 ký tự ngẫu nhiên)
 *   SHEET_ID = ID Google Sheet doanh số (đoạn giữa /d/ và /edit trong link)
 */

// ID sheet để trong Script Properties (SHEET_ID), không ghi vào code vì repo public.
function sheetId_() { return props_().getProperty('SHEET_ID'); }
var SHOW_KEYWORD = /\bDINH\b/i;          // sự kiện có chữ DINH = mình đi chụp

// Mục tiêu tháng (đồng). Mục tiêu năm = tháng × 12 nếu không ghi riêng.
var BRANDS = [
  { name: 'SEESON', month_target: 800e6, source: 'seeson' }
];

function props_() { return PropertiesService.getScriptProperties(); }

function json_(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj))
    .setMimeType(ContentService.MimeType.JSON);
}

function authorized_(token) {
  var secret = props_().getProperty('SECRET');
  return secret && token && token === secret;
}

// ---------- nhận số liệu Claude ----------
function doPost(e) {
  var body = {};
  try { body = JSON.parse(e.postData.contents); } catch (err) { return json_({ ok: false, error: 'bad json' }); }
  if (!authorized_(body.token || (e.parameter || {}).token)) return json_({ ok: false, error: 'unauthorized' });
  props_().setProperty('claude_raw', JSON.stringify(body.usage || {}));
  props_().setProperty('claude_at', new Date().toISOString());
  return json_({ ok: true });
}

// ---------- trả dữ liệu cho GitHub Actions ----------
function doGet(e) {
  if (!authorized_((e.parameter || {}).token)) return json_({ ok: false, error: 'unauthorized' });
  var out = {
    ok: true,
    now: Utilities.formatDate(new Date(), 'Asia/Ho_Chi_Minh', "yyyy-MM-dd'T'HH:mm:ssXXX"),
    claude: JSON.parse(props_().getProperty('claude_raw') || '{}'),
    claude_at: props_().getProperty('claude_at'),
    shows: [], brands: [], errors: []
  };
  try { out.shows = showDays_(); } catch (err) { out.errors.push('calendar: ' + err); }
  var seeson = null;
  try { seeson = seesonRevenue_(); } catch (err) { out.errors.push('seeson: ' + err); }
  BRANDS.forEach(function (b) {
    var row = { name: b.name, month_target: b.month_target, year_target: b.year_target || b.month_target * 12,
                month: null, year: null };
    if (b.source === 'seeson' && seeson) { row.month = seeson.month; row.year = seeson.year; }
    out.brands.push(row);
  });
  return json_(out);
}

// Ngày có show trong khoảng -8 → +15 ngày (đủ cho 2 tuần trên màn hình).
function showDays_() {
  var tz = 'Asia/Ho_Chi_Minh';
  var now = new Date();
  var from = new Date(now.getTime() - 8 * 864e5), to = new Date(now.getTime() + 15 * 864e5);
  var events = CalendarApp.getDefaultCalendar().getEvents(from, to);
  var days = {};
  events.forEach(function (ev) {
    var text = (ev.getTitle() || '') + '\n' + (ev.getDescription() || '');
    if (!SHOW_KEYWORD.test(text)) return;
    var s = ev.isAllDayEvent() ? ev.getAllDayStartDate() : ev.getStartTime();
    var t = ev.isAllDayEvent() ? new Date(ev.getAllDayEndDate().getTime() - 1) : ev.getEndTime();
    for (var d = new Date(s); d <= t; d = new Date(d.getTime() + 864e5)) {
      days[Utilities.formatDate(d, tz, 'yyyy-MM-dd')] = true;
    }
    days[Utilities.formatDate(t, tz, 'yyyy-MM-dd')] = true;
  });
  return Object.keys(days).sort();
}

function num_(v) {
  if (typeof v === 'number') return v;
  var s = String(v || '').replace(/[^\d-]/g, '');
  return s ? Number(s) : 0;
}

// Doanh số SEESON = "Tổng thu" theo tháng trong bảng "DỮ LIỆU CHO BIỂU ĐỒ" của tab DASHBOARD.
function seesonRevenue_() {
  var sh = SpreadsheetApp.openById(sheetId_()).getSheetByName('DASHBOARD');
  var vals = sh.getDataRange().getValues();
  var year = num_(vals[1][1]);                 // B2
  var nowVN = Utilities.formatDate(new Date(), 'Asia/Ho_Chi_Minh', 'yyyy-M').split('-');
  var curY = Number(nowVN[0]), curM = Number(nowVN[1]);
  var hdr = -1, col = -1;
  for (var r = 0; r < vals.length; r++) {
    if (String(vals[r][0]).trim() === 'Tháng') {
      col = vals[r].map(String).indexOf('Tổng thu');
      if (col > 0) { hdr = r; break; }
    }
  }
  if (hdr < 0) throw 'không tìm thấy bảng Tháng / Tổng thu';
  if (year !== curY) throw 'DASHBOARD!B2 đang để năm ' + year + ', cần đổi về ' + curY;
  var months = [];
  for (var i = 1; i <= 12; i++) months.push(num_(vals[hdr + i][col]));
  return { month: months[curM - 1], year: months.reduce(function (a, b) { return a + b; }, 0), monthly: months };
}

// Chạy tay trong trình soạn thảo để kiểm tra.
function testGet() {
  Logger.log(JSON.stringify({ shows: showDays_(), seeson: seesonRevenue_() }, null, 1));
}

// Chạy 1 lần: tự tạo SECRET ngẫu nhiên (nếu chưa có) và kiểm tra dữ liệu.
function setup() {
  var p = props_();
  if (!p.getProperty('SECRET')) p.setProperty('SECRET', Utilities.getUuid().replace(/-/g, '') + Utilities.getUuid().replace(/-/g, ''));
  Logger.log('SECRET=' + p.getProperty('SECRET'));
  testGet();
}
