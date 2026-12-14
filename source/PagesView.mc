// The flight pages. Up / Down (or swipe) change page. Each page is a layout and its numbers:
//  - 5 numbers: two on top, one large in the middle, two at the bottom;
//  - 3 numbers: one on top, one large, one at the bottom;
//  - Grid: 2 to 6 numbers in rows of two;
//  - Thermal: the arrow to the thermal's core.
// With the climb in the middle: an arrow up or down beside it, and the screen tinted green in lift,
// red in strong sink. The pages are kept on the watch (Pages.mc) and changed on the watch (hold Up → Pages).

import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.WatchUi;

const LINE = 0x8E8E93;

// Rubik Bold numbers (resources/fonts): wide and round, any colour
var fontBig = null;
var fontMid = null;
var fontSmall = null;
var fontRing = null;
var fontLabel = null;       // small capitals for the names / units under the numbers

class PagesView extends WatchUi.View {
    var page = 0;
    var autoFrom = null;    // the page to go back to after a thermal (the thermal page came up by itself)
    var leftAt = 0;         // when the circling stopped

    function initialize() {
        View.initialize();
        $.fontBig = WatchUi.loadResource(Rez.Fonts.Big);
        $.fontMid = WatchUi.loadResource(Rez.Fonts.Mid);
        $.fontSmall = WatchUi.loadResource(Rez.Fonts.Small);
        $.fontRing = WatchUi.loadResource(Rez.Fonts.Ring);
        $.fontLabel = WatchUi.loadResource(Rez.Fonts.Label);
    }

    // a button press: the pilot's choice, so no going back by itself
    function next() { autoFrom = null; page = (page + 1) % $.pages.size(); WatchUi.requestUpdate(); }
    function prev() { autoFrom = null; page = (page + $.pages.size() - 1) % $.pages.size(); WatchUi.requestUpdate(); }

    // once a second: the thermal page when circling starts in flight (Flight.entering), back to the page before
    // 10 s after the circling stops. "Thermal page by itself" in the menu.
    function autoThermal() {
        var f = $.flight;
        if (!f.setting("autoThermal", true) || f.phase != FLYING) { autoFrom = null; return; }
        var t = -1;
        for (var i = 0; i < $.pages.size(); i++) { if ($.pages[i][0] == STYLE_THERMAL) { t = i; break; } }
        if (t < 0) { return; }
        if (f.circling) {
            leftAt = 0;
            if (page != t && autoFrom == null) { autoFrom = page; page = t; WatchUi.requestUpdate(); }
        } else if (autoFrom != null) {
            var now = System.getTimer();
            if (leftAt == 0) { leftAt = now; }
            else if (now - leftAt > 10000) {
                page = autoFrom < $.pages.size() ? autoFrom : 0;
                autoFrom = null; leftAt = 0;
                WatchUi.requestUpdate();
            }
        }
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (page >= $.pages.size()) { page = 0; }
        var pg = $.pages[page];
        var style = pg[0]; var ids = pageInsts(pg);
        if (style == STYLE_FIVE || style == STYLE_THREE) { drawStack(dc, ids); }
        else if (style == STYLE_GRID) { drawGrid(dc, ids); }
        else if (style == STYLE_RINGS) { drawRings(dc, ids); }
        else { drawThermal(dc); }
        drawTop(dc);
        drawDots(dc);
    }

    // the clock, or how the GPS is doing; a red dot while recording
    function drawTop(dc) {
        var w = dc.getWidth(); var h = dc.getHeight();
        var f = $.flight;
        var t = f.hasFix ? inst(:clock)[0] : "GPS…";
        if (f.testUntil != 0) { t = "TEST"; }
        dc.setColor(f.hasFix ? WHITE : ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, h * 0.075, Graphics.FONT_XTINY, t, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        if (f.session != null) {
            dc.setColor(SINK, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(w / 2 + dc.getTextWidthInPixels(t, Graphics.FONT_XTINY) / 2 + 12, h * 0.075, 5);
        }
    }

    function drawDots(dc) {
        var n = $.pages.size();
        if (n < 2) { return; }
        var w = dc.getWidth(); var h = dc.getHeight();
        var x0 = w / 2 - (n - 1) * 7;
        for (var i = 0; i < n; i++) {
            dc.setColor(i == page ? ACCENT : 0x48484A, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x0 + i * 14, h - 14, 4);
        }
    }

    // ---- 3 or 5 numbers

    function drawStack(dc, ids) {
        var d = dc.getWidth().toFloat();
        var five = ids.size() == 5;
        var bi = five ? 2 : 1;
        var mid = ids[bi];
        var m = inst(mid);
        var climb = (mid == :vario || mid == :avg || mid == :thAvg || mid == :netto);
        var v = climbValue(mid);
        if (climb) { tint(dc, v); }

        var top = d * 0.14; var bottom = d * 0.88;
        var hh = bottom - top;
        var y1 = top + hh * 0.30; var y2 = y1 + hh * 0.40;
        // the rows narrow towards the round edge
        row(dc, five ? [ids[0], ids[1]] : [ids[0]], top, y1, d * 0.78);
        divider(dc, y1, d * 0.86);
        divider(dc, y2, d * 0.86);
        row(dc, five ? [ids[3], ids[4]] : [ids[2]], y2, bottom, d * 0.74);

        // the large number, with the arrow
        var text = m[0];
        var down = text.substring(0, 1).equals("-");
        // a climb: no sign, the arrow shows which way (up from 0.1, down whenever the number would read minus)
        var arrow = climb && (v >= 0.1 || down);
        if (climb && down) { text = text.substring(1, text.length()); }
        var cy = (y1 + y2) / 2;
        var room = d * (arrow ? 0.62 : 0.78);
        // a climb keeps one size, whatever its value (as if "8.8" beside the arrow), so it doesn't jump
        var font = climb ? fitFont(dc, climbTemplate(), d * 0.62, (y2 - y1) * 0.95) : fitFont(dc, text, room, (y2 - y1) * 0.95);
        var tw = dc.getTextWidthInPixels(text, font);
        var ah = (y2 - y1) * 0.55;
        var aw = arrow ? ah * 0.8 : 0;
        var gap = arrow ? d * 0.03 : 0;
        var x0 = d / 2 - (tw + aw + gap) / 2;
        if (arrow) { drawArrow(dc, x0, cy - ah / 2, aw, ah, !down, down ? (v <= -1.5 ? SINK : WHITE) : LIFT); }
        // the large number in colour: green in lift, red in strong sink (the climb), else the number's own
        dc.setColor(climb ? climbColor(v) : m[2], Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0 + aw + gap, cy, font, text, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        // its unit just after it, low down, only where there's room (never over the number)
        var end = x0 + aw + gap + tw + 6;
        if (end + dc.getTextWidthInPixels(m[1], $.fontLabel) < d * 0.93) {
            dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
            dc.drawText(end, y2 - dc.getFontHeight($.fontLabel) - 6, $.fontLabel, m[1], Graphics.TEXT_JUSTIFY_LEFT);
        }
    }

    // one or two numbers side by side between y0 and y1, a line between them
    function row(dc, ids, y0, y1, width) { rowOf(dc, ids, y0, y1, width, false); }

    function rowOf(dc, ids, y0, y1, width, short) {
        var d = dc.getWidth();
        var cw = width / ids.size();
        var x0 = d / 2 - width / 2;
        for (var i = 0; i < ids.size(); i++) {
            var cx = x0 + cw * (i + 0.5);
            cell(dc, ids[i], cx, y0, y1, cw - 10, short);
            if (i > 0) {
                dc.setColor(LINE, Graphics.COLOR_TRANSPARENT);
                dc.setPenWidth(2);
                var lx = x0 + cw * i;
                dc.drawLine(lx, y0 + (y1 - y0) * 0.15, lx, y1 - (y1 - y0) * 0.15);
            }
        }
    }

    // a number in its colour, its name / unit small under it
    function cell(dc, id, cx, y0, y1, w, short) {
        var m = inst(id);
        if (short) { m[1] = shortName(id); }
        var subH = dc.getFontHeight($.fontLabel);
        var font = fitFont(dc, m[0], w, (y1 - y0) - subH * 0.6);
        var cy = (y0 + y1) / 2 - subH * 0.35;
        dc.setColor(m[2], Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, cy, font, m[0], Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y1 - subH * 0.7, $.fontLabel, m[1], Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    function divider(dc, y, w) {
        var d = dc.getWidth();
        dc.setColor(LINE, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawLine(d / 2 - w / 2, y, d / 2 + w / 2, y);
    }

    // ---- rings: one large number on top (the climb: an arrow and the tint), three in rings below

    function drawRings(dc, ids) {
        var d = dc.getWidth().toFloat();
        var mid = ids[0];
        var m = inst(mid);
        var climb = (mid == :vario || mid == :avg || mid == :thAvg || mid == :netto);
        var v = climbValue(mid);
        if (climb) { tint(dc, v); }
        var text = m[0];
        var down = text.substring(0, 1).equals("-");
        var arrow = climb && (v >= 0.1 || down);
        if (climb && down) { text = text.substring(1, text.length()); }
        var y0 = d * 0.11; var y1 = d * 0.47;
        var cy = (y0 + y1) / 2;
        var font = climb ? fitFont(dc, climbTemplate(), d * 0.60, (y1 - y0) * 0.95) : fitFont(dc, text, d * (arrow ? 0.60 : 0.74), (y1 - y0) * 0.95);
        var tw = dc.getTextWidthInPixels(text, font);
        var ah = (y1 - y0) * 0.5; var aw = arrow ? ah * 0.8 : 0; var gap = arrow ? d * 0.03 : 0;
        var x0 = d / 2 - (tw + aw + gap) / 2;
        if (arrow) { drawArrow(dc, x0, cy - ah / 2, aw, ah, !down, down ? (v <= -1.5 ? SINK : WHITE) : LIFT); }
        dc.setColor(climb ? climbColor(v) : m[2], Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0 + aw + gap, cy, font, text, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        // the rings: left, bottom, right (apart, inside the round screen); the ring in the number's own colour
        // (white numbers: soft grey / sky blue / yellow). No name under the large number: less on the screen.
        var r = d * 0.14;
        var spots = [[d * 0.25, d * 0.63], [d * 0.50, d * 0.80], [d * 0.75, d * 0.63]];
        var rims = [0xD8D8DC, 0x64B5FF, ACCENT];
        for (var i = 0; i < 3; i++) { ring(dc, ids[i + 1], spots[i][0], spots[i][1], r, rims[i]); }
    }

    function ring(dc, id, cx, cy, r, rim) {
        var m = inst(id);
        dc.setColor(0x161616, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, r);
        dc.setColor(m[2] == WHITE ? rim : m[2], Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(5);
        dc.drawCircle(cx, cy, r);
        var font = fitFont(dc, m[0], r * 1.6, r * 0.7);
        dc.setColor(m[2] == ACCENT ? WHITE : m[2], Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, cy - r * 0.10, font, m[0], Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, cy + r * 0.50, $.fontLabel, shortName(id), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // ---- grid

    function drawGrid(dc, ids) {
        var d = dc.getWidth().toFloat();
        var rows = (ids.size() + 1) / 2;
        var top = d * 0.14; var bottom = d * 0.90;
        var rh = (bottom - top) / rows;
        for (var r = 0; r < rows; r++) {
            var y0 = top + rh * r;
            // the screen is round: rows near the edge are narrower
            var mid = (y0 + rh / 2) - d / 2;
            var chord = 2 * Math.sqrt(d * d / 4 - mid * mid) * 0.86;
            var part = ids.slice(r * 2, r * 2 + 2 > ids.size() ? ids.size() : r * 2 + 2);
            rowOf(dc, part, y0, y0 + rh, chord, true);   // names only, no units
            if (r > 0) { divider(dc, y0, chord); }
        }
    }

    // ---- thermal: the arrow to the core

    function drawThermal(dc) {
        var d = dc.getWidth().toFloat();
        var f = $.flight;
        var c = f.core();
        var cx = d / 2; var cy = d * 0.45;
        if (c == null) {
            dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, cy, Graphics.FONT_SMALL, f.phase == FLYING ? "Circle to find\nthe core" : "Thermal assistant",
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        } else {
            // the arrow points to the core, relative to where you're going (straight up = ahead)
            var a = Math.toRadians(c[1]);
            var len = d * 0.22;
            var pts = [[0, -len], [len * 0.55, len * 0.25], [len * 0.18, len * 0.12], [len * 0.18, len * 0.7],
                [-len * 0.18, len * 0.7], [-len * 0.18, len * 0.12], [-len * 0.55, len * 0.25]];
            var out = [];
            for (var i = 0; i < pts.size(); i++) {
                var x = pts[i][0]; var y = pts[i][1];
                out.add([cx + x * Math.cos(a) - y * Math.sin(a), cy + x * Math.sin(a) + y * Math.cos(a)]);
            }
            dc.setColor(0xFF5EC8, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(out);
            dc.setColor(WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, d * 0.17 + 14, Graphics.FONT_SMALL, "core " + fmtAlt(c[0]) + " " + altUnit().toLower(),
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
        // the thermal's average and gain under it
        var y0 = d * 0.70; var y1 = d * 0.88;
        divider(dc, y0, d * 0.80);
        row(dc, [:thAvg, :thGain], y0, y1, d * 0.72);
    }

    // ---- drawing helpers

    // green from the first lift the beeps play (0.1 m/s), clearly seen at once, deeper and reaching lower down
    // the screen as the climb grows (full at 3 m/s); red in strong sink (from -1.5 m/s: normal gliding stays black)
    function tint(dc, v) {
        var s = 0.0; var reach = 0.6;
        if (v >= 0.1) { s = clamp(0.30 + 0.12 * v, 0.30, 0.66); reach = clamp(0.55 + 0.12 * v, 0.55, 0.95); }
        else if (v <= -1.5) { s = clamp(0.12 + 0.06 * -v, 0.12, 0.45); reach = 0.7; }
        if (s <= 0) { return; }
        var c = v > 0 ? LIFT : SINK;
        var h = dc.getHeight(); var w = dc.getWidth();
        var bands = 24; var end = h * reach;
        for (var i = 0; i < bands; i++) {
            var a = s * (1.0 - i.toFloat() / bands);
            dc.setColor(scale(c, a), Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(0, end * i / bands, w, end / bands + 1);
        }
    }

    function drawArrow(dc, x, y, w, h, up, color) {
        var p = [[w / 2, 0], [w, h * 0.45], [w * 0.66, h * 0.45], [w * 0.66, h], [w * 0.34, h], [w * 0.34, h * 0.45], [0, h * 0.45]];
        var out = [];
        for (var i = 0; i < p.size(); i++) { out.add([x + p[i][0], y + (up ? p[i][1] : h - p[i][1])]); }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(out);
    }
}

// the widest a climb number gets beside its arrow (no sign there): sets its one size
function climbTemplate() { return feet() ? "880" : "8.8"; }

// the climb a large number shows (for its arrow and tint)
function climbValue(id) {
    var f = $.flight;
    if (id == :avg) { return f.avgVario(); }
    if (id == :thAvg) { return f.thAvg == null ? 0.0 : f.thAvg; }
    if (id == :netto) { var n = f.netto(); return n == null ? 0.0 : n; }
    return f.shownVario();
}

// the colour at a fraction of its brightness
function scale(c, a) {
    var r = (((c >> 16) & 0xFF) * a).toNumber();
    var g = (((c >> 8) & 0xFF) * a).toNumber();
    var b = ((c & 0xFF) * a).toNumber();
    return (r << 16) | (g << 8) | b;
}

// the largest font the text fits in: number fonts for numbers, text fonts otherwise
function fitFont(dc, text, w, h) {
    var numeric = true;
    var chars = text.toCharArray();
    for (var i = 0; i < chars.size(); i++) {
        if ("0123456789.:-".find(chars[i].toString()) == null) { numeric = false; break; }
    }
    // numbers in Rubik (its line height is just the digits), then the watch's own fonts (with space above and below)
    var fonts = numeric
        ? [$.fontBig, $.fontMid, $.fontSmall, $.fontRing, Graphics.FONT_SMALL, Graphics.FONT_TINY]
        : [Graphics.FONT_LARGE, Graphics.FONT_MEDIUM, Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY];
    for (var i = 0; i < fonts.size(); i++) {
        var tall = dc.getFontHeight(fonts[i]) * ((numeric && i < 4) ? 1.0 : 0.8);
        if (dc.getTextWidthInPixels(text, fonts[i]) <= w && tall <= h) { return fonts[i]; }
    }
    return fonts[fonts.size() - 1];
}

