// The pages: a list of [layout, [numbers]], kept on the watch (numbers as their place in INSTS).
// Changed on the watch: hold Up → Pages.

import Toybox.Application;
import Toybox.Lang;

const STYLE_FIVE = 0;
const STYLE_THREE = 1;
const STYLE_GRID = 2;
const STYLE_THERMAL = 3;

var pages = null;

function loadPages() {
    var p = Application.Storage.getValue("pages");
    $.pages = valid(p) ? p : defaultPages();
}

function savePages() {
    Application.Storage.setValue("pages", $.pages);
}

function valid(p) {
    if (!(p instanceof Array) || p.size() == 0) { return false; }
    for (var i = 0; i < p.size(); i++) {
        if (!(p[i] instanceof Array) || p[i].size() != 2 || !(p[i][1] instanceof Array)) { return false; }
        var st = p[i][0];
        if (st < 0 || st > 3 || p[i][1].size() < styleMin(st) || p[i][1].size() > styleMax(st)) { return false; }
        for (var k = 0; k < p[i][1].size(); k++) {
            if (p[i][1][k] < 0 || p[i][1][k] >= INSTS.size()) { return false; }
        }
    }
    return true;
}

function idx(sym) { return INSTS.indexOf(sym); }

// standard: 5 numbers as a sports watch, the thermal arrow, and L/D · AGL, netto · wind, from takeoff · XC
function defaultPages() {
    return [
        [STYLE_FIVE, [idx(:track), idx(:speed), idx(:vario), idx(:alt), idx(:time)]],
        [STYLE_THERMAL, []],
        [STYLE_GRID, [idx(:ld), idx(:agl), idx(:netto), idx(:wind), idx(:dist), idx(:xc)]]
    ];
}

function pageInsts(pg) {
    var out = [];
    for (var i = 0; i < pg[1].size(); i++) { out.add(INSTS[pg[1][i]]); }
    return out;
}

function styleName(st) {
    switch (st) {
        case STYLE_FIVE: return "5 numbers";
        case STYLE_THREE: return "3 numbers";
        case STYLE_GRID: return "Grid";
    }
    return "Thermal arrow";
}

function styleMin(st) { return st == STYLE_FIVE ? 5 : (st == STYLE_THREE ? 3 : (st == STYLE_GRID ? 2 : 0)); }
function styleMax(st) { return st == STYLE_FIVE ? 5 : (st == STYLE_THREE ? 3 : (st == STYLE_GRID ? 6 : 0)); }

function slotName(st, k) {
    if (st == STYLE_FIVE) { var n = ["Top left", "Top right", "Middle (large)", "Bottom left", "Bottom right"]; return n[k]; }
    if (st == STYLE_THREE) { var n = ["Top", "Middle (large)", "Bottom"]; return n[k]; }
    return "Number " + (k + 1);
}

// the page in a new layout, keeping what numbers it can, the climb in the large place
function restyle(pg, st) {
    if (st == STYLE_THERMAL) { return [st, []]; }
    var l = pg[1].slice(0, pg[1].size() > styleMax(st) ? styleMax(st) : pg[1].size());
    var fill = [:vario, :alt, :speed, :time, :track, :maxAlt];
    for (var i = 0; i < fill.size() && l.size() < styleMin(st); i++) {
        if (l.indexOf(idx(fill[i])) < 0) { l.add(idx(fill[i])); }
    }
    var big = st == STYLE_FIVE ? 2 : (st == STYLE_THREE ? 1 : -1);
    var v = l.indexOf(idx(:vario));
    if (big >= 0 && v >= 0 && v != big) { var t = l[big]; l[big] = l[v]; l[v] = t; }
    return [st, l];
}
