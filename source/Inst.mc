// The numbers the pages can show: their names, and how each is shown (value, the small line under it,
// colour), in the watch's units (Settings → System → Units on the watch).

import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;

const LIFT = 0x30D158;
const SINK = 0xFF453A;
const DIM = 0x8E8E93;
const WHITE = 0xFFFFFF;
const ACCENT = 0xFFD60A;

// the list when choosing a number. Pages keep each number as its place in this list: add new ones at the end.
const INSTS = [:vario, :avg, :thAvg, :thGain, :maxClimb, :alt, :gpsAlt, :maxAlt, :speed, :ld, :track,
    :wind, :time, :clock, :dist, :trackLen, :temp, :agl, :netto, :xc];

function instName(id) {
    switch (id) {
        case :vario: return "Vario";
        case :avg: return "Average 30 s";
        case :thAvg: return "Thermal average";
        case :thGain: return "Thermal gain";
        case :maxClimb: return "Best climb";
        case :alt: return "Altitude";
        case :gpsAlt: return "GPS altitude";
        case :maxAlt: return "Highest";
        case :speed: return "Ground speed";
        case :ld: return "Glide ratio";
        case :track: return "Track";
        case :wind: return "Wind";
        case :time: return "Flight time";
        case :clock: return "Clock";
        case :dist: return "From takeoff";
        case :trackLen: return "Distance flown";
        case :temp: return "Temperature";
        case :agl: return "AGL (above takeoff)";
        case :netto: return "Netto (air's climb)";
        case :xc: return "XC distance";
    }
    return "?";
}

function feet() { return System.getDeviceSettings().elevationUnits == System.UNIT_STATUTE; }
function miles() { return System.getDeviceSettings().distanceUnits == System.UNIT_STATUTE; }

function fmtAlt(m) {
    if (m == null) { return "--"; }
    return (feet() ? m * 3.28084 : m).toNumber().format("%d");
}
function altUnit() { return feet() ? "FT" : "M"; }

function fmtVario(v) {
    if (feet()) { return "" + (v * 196.85 / 10).toNumber() * 10; }
    var s = v.format("%.1f");
    return s.equals("-0.0") ? "0.0" : s;
}
function varioUnit() { return feet() ? "FT/MIN" : "M/S"; }

function fmtSpeed(ms) { return (ms * (miles() ? 2.23694 : 3.6)).toNumber().format("%d"); }
function speedUnit() { return miles() ? "MPH" : "KM/H"; }

function fmtDist(m) {
    var x = miles() ? m / 1609.34 : m / 1000.0;
    return x < 10 ? x.format("%.1f") : x.toNumber().format("%d");
}
function distUnit() { return miles() ? "MI" : "KM"; }

function compass(d) {
    var n = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"];
    return n[((d + 22.5) / 45.0).toNumber() % 8];
}

function climbColor(v) {
    return v >= 0.1 ? LIFT : (v <= -1.5 ? SINK : WHITE);
}

// the short name alone, without the unit (the grid: less text)
function shortName(id) {
    var f = $.flight;
    switch (id) {
        case :vario: return "VARIO";
        case :avg: return "AVG";
        case :thAvg: return "TH AVG";
        case :thGain: return "GAIN";
        case :maxClimb: return "BEST";
        case :alt: return "ALT";
        case :gpsAlt: return "GPS ALT";
        case :maxAlt: return "MAX";
        case :speed: return "SPEED";
        case :ld: return "L/D";
        case :track: return f.hasFix ? compass(f.track) : "TRACK";
        case :wind: return f.windFrom == null ? "WIND" : "WIND " + compass(f.windFrom);
        case :time: return "FLIGHT";
        case :clock: return "CLOCK";
        case :dist: return "FROM TO";
        case :trackLen: return "FLOWN";
        case :temp: return "TEMP";
        case :agl: return "AGL";
        case :netto: return "NETTO";
        case :xc: return "XC";
    }
    return "";
}

// [value, small line, colour]
function inst(id) {
    var f = $.flight;
    switch (id) {
        case :vario: {
            var v = f.shownVario();
            return [fmtVario(v), varioUnit(), climbColor(v)];
        }
        case :avg: {
            var v = f.avgVario();
            return [fmtVario(v), "AVG " + varioUnit(), climbColor(v)];
        }
        case :thAvg:
            return [f.thAvg == null ? "--" : fmtVario(f.thAvg), "TH AVG", f.thAvg == null ? DIM : climbColor(f.thAvg)];
        case :thGain:
            return [f.thGain == null ? "--" : fmtAlt(f.thGain), "GAIN " + altUnit(), WHITE];
        case :maxClimb:
            return [fmtVario(f.maxClimb), "BEST " + varioUnit(), LIFT];
        case :alt:
            return [fmtAlt(f.alt), altUnit(), WHITE];
        case :gpsAlt:
            return [fmtAlt(f.gpsAlt), "GPS " + altUnit(), WHITE];
        case :maxAlt:
            return [fmtAlt(f.maxAlt), "MAX " + altUnit(), WHITE];
        case :speed:
            return [f.hasFix ? fmtSpeed(f.speed) : "--", speedUnit(), WHITE];
        case :ld: {
            var g = f.glide();
            return [g == null ? "--" : (g > 99 ? "99" : g.format("%.0f")), "L/D", WHITE];
        }
        case :track:
            return [f.hasFix ? f.track.toNumber().format("%03d") : "--", f.hasFix ? compass(f.track) : "TRACK", WHITE];
        case :wind:
            return [f.windSpd == null ? "--" : fmtSpeed(f.windSpd),
                "WIND " + (f.windFrom == null ? speedUnit() : speedUnit() + " " + compass(f.windFrom)), WHITE];
        case :time:
            return [formatTime(f.flightSecs), "FLIGHT", ACCENT];
        case :clock: {
            var c = System.getClockTime();
            var h = c.hour;
            if (!System.getDeviceSettings().is24Hour) { h = h % 12; if (h == 0) { h = 12; } }
            return [h.format("%d") + ":" + c.min.format("%02d"), "CLOCK", ACCENT];
        }
        case :dist:
            return [fmtDist(f.distTakeoff), "FROM TO " + distUnit(), WHITE];
        case :xc:
            return [fmtDist(f.xcDist), "XC " + distUnit(), WHITE];
        case :agl: {
            var h = f.agl();
            return [h == null ? "--" : fmtAlt(h), "AGL " + altUnit(), WHITE];
        }
        case :netto: {
            var n = f.netto();
            if (n == null) { return ["--", "NETTO " + varioUnit(), DIM]; }
            return [fmtVario(n), "NETTO " + varioUnit(), climbColor(n)];
        }
        case :trackLen:
            return [fmtDist(f.trackLen), "FLOWN " + distUnit(), WHITE];
        case :temp: {
            if (f.temp == null) { return ["--", "TEMP", WHITE]; }
            var t = System.getDeviceSettings().temperatureUnits == System.UNIT_STATUTE ? f.temp * 1.8 + 32 : f.temp;
            return [t.toNumber().format("%d"), System.getDeviceSettings().temperatureUnits == System.UNIT_STATUTE ? "°F" : "°C", WHITE];
        }
    }
    return ["--", "", DIM];
}
