// The flight computer: vario from the barometer, height, speed, track, takeoff and landing, the
// thermal (circling, its average and gain, the core), wind from circling, and the recording.

import Toybox.Activity;
import Toybox.ActivityRecording;
import Toybox.Application;
import Toybox.Attention;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.Sensor;
import Toybox.System;
import Toybox.WatchUi;

const GROUND = 0;
const FLYING = 1;
const LANDED = 2;   // landing seen: asking "save?"

class Flight {
    var phase = GROUND;
    var session = null;

    // barometer: a Kalman filter on the pressure height gives the climb
    var kAlt = null;
    var kVar = 0.0;
    var p00 = 10.0; var p01 = 0.0; var p11 = 10.0;
    var lastBaroMs = 0;
    var vario = 0.0;            // m/s
    var alt = null;             // m, the watch's (calibrated) altitude
    var maxAlt = null;
    var varioHist = [];         // the last 30 s of climb, once a second
    var temp = null;            // °C, the watch's thermometer (warmed by the wrist under a sleeve)

    // GPS
    var hasFix = false;
    var lat = 0.0d; var lon = 0.0d;
    var speed = 0.0;            // m/s
    var track = 0.0;            // degrees
    var gpsAlt = null;
    var speedHist = [];         // the last 20 s

    // the flight
    var takeoffMs = 0;
    var flightSecs = 0;
    var takeoffLat = null; var takeoffLon = null;
    var distTakeoff = 0.0;      // m
    var trackLen = 0.0;         // m
    var lastLat = null; var lastLon = null;
    var maxClimb = 0.0;
    var fastCount = 0; var slowCount = 0;
    var landedMs = 0;

    // thermal
    var heads = [];             // the last 25 s of track
    var circling = false;
    var thStartAlt = 0.0; var thStartMs = 0;
    var thAvg = null; var thGain = null; var thSecs = 0;
    var lift = [];              // [lat, lon, climb] while circling, the last 45 s
    var coreLat = null; var coreLon = null;

    // wind from circling: fastest and slowest ground speed over a full turn
    var turned = 0.0; var gsMin = 99.0; var gsMax = 0.0; var hdgAtMax = 0.0;
    var windSpd = null; var windFrom = null;

    // the sound test: 4 s of climb, 2 s of sink, 2 s quiet
    var testUntil = 0;

    // ---- settings (kept on the watch)
    function setting(key, dflt) {
        var v = Application.Storage.getValue(key);
        return v == null ? dflt : v;
    }

    // ---- sensors

    function onBaro(info as Sensor.Info) as Void {
        if (info.temperature != null) { temp = info.temperature; }
        if (info.altitude != null) {
            alt = info.altitude;
            if (phase == FLYING && (maxAlt == null || alt > maxAlt)) { maxAlt = alt; }
        }
        var z = null;
        if (info.pressure != null) {
            z = 44330.0 * (1.0 - Math.pow(info.pressure / 101325.0, 0.190295));
        } else if (info.altitude != null) {
            z = info.altitude;
        }
        if (z == null) { return; }
        var now = System.getTimer();
        var dt = lastBaroMs == 0 ? 1.0 : (now - lastBaroMs) / 1000.0;
        lastBaroMs = now;
        if (dt <= 0.05 || dt > 10.0) { dt = 1.0; }
        kalman(z, dt);
        vario = kVar;
        varioHist.add(vario);
        if (varioHist.size() > 30) { varioHist = varioHist.slice(1, null); }
        if (phase == FLYING) {
            var v5 = average(varioHist, 5);
            if (v5 > maxClimb) { maxClimb = v5; }
        }
    }

    // position and climb: a steady acceleration model, the pressure height measured
    function kalman(z, dt) {
        if (kAlt == null) { kAlt = z; kVar = 0.0; return; }
        kAlt = kAlt + kVar * dt;
        var q = 0.8;     // (m/s²)² how quickly the climb may change
        var r = 0.3;     // m² noise of the pressure height
        var dt2 = dt * dt;
        p00 = p00 + dt * (2.0 * p01 + dt * p11) + q * dt2 * dt2 / 4.0;
        p01 = p01 + dt * p11 + q * dt2 * dt / 2.0;
        p11 = p11 + q * dt2;
        var s = p00 + r;
        var k0 = p00 / s; var k1 = p01 / s;
        var y = z - kAlt;
        kAlt = kAlt + k0 * y;
        kVar = kVar + k1 * y;
        var o01 = p01;
        p00 = (1.0 - k0) * p00;
        p01 = (1.0 - k0) * o01;
        p11 = p11 - k1 * o01;
    }

    function onFix(info as Position.Info) as Void {
        if (info.position == null || info.accuracy == null || info.accuracy < Position.QUALITY_POOR) { hasFix = false; return; }
        hasFix = info.accuracy >= Position.QUALITY_USABLE;
        if (!hasFix) { return; }
        var deg = info.position.toDegrees();
        lat = deg[0]; lon = deg[1];
        speed = info.speed == null ? 0.0 : info.speed;
        gpsAlt = info.altitude;
        if (alt == null) { alt = gpsAlt; }
        if (info.heading != null && speed > 1.0) {
            track = norm(Math.toDegrees(info.heading));
        }
        speedHist.add(speed);
        if (speedHist.size() > 20) { speedHist = speedHist.slice(1, null); }

        if (phase == GROUND) {
            // takeoff: 5 s faster than 15 km/h
            fastCount = speed > 4.2 ? fastCount + 1 : 0;
            if (fastCount >= 5) { takeoff(); }
        } else if (phase == FLYING) {
            if (lastLat != null) { trackLen += dist(lastLat, lastLon, lat, lon); }
            lastLat = lat; lastLon = lon;
            if (takeoffLat != null) { distTakeoff = dist(takeoffLat, takeoffLon, lat, lon); }
            thermal();
            // landed: 30 s slow and level
            slowCount = (speed < 1.5 && abs(vario) < 0.5) ? slowCount + 1 : 0;
            if (slowCount >= 30) { landed(); }
        }
    }

    // once a second
    function tick() as Void {
        if (phase == FLYING) { flightSecs = (System.getTimer() - takeoffMs) / 1000; }
        // no answer to "Landed?" in 2 min: save
        if (phase == LANDED && System.getTimer() - landedMs > 120000) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            save();
        }
        if (testUntil != 0 && System.getTimer() > testUntil) { testUntil = 0; }
    }

    // ---- the flight

    function takeoff() {
        phase = FLYING;
        takeoffMs = System.getTimer();
        takeoffLat = lat; takeoffLon = lon;
        lastLat = lat; lastLon = lon;
        maxAlt = alt;
        slowCount = 0;
        startRecording();
        buzz(2);
    }

    // START pressed on the ground: flying now (and recording)
    function manualStart() {
        if (phase != FLYING) { takeoff(); }
    }

    function landed() {
        phase = LANDED;
        landedMs = System.getTimer();
        buzz(3);
        var m = new WatchUi.Menu2({:title => "Landed?"});
        m.addItem(new WatchUi.MenuItem("Save flight", formatTime(flightSecs), :save, null));
        m.addItem(new WatchUi.MenuItem("Still flying", null, :resume, null));
        m.addItem(new WatchUi.MenuItem("Discard", null, :discard, null));
        WatchUi.pushView(m, new FlightMenuDelegate(), WatchUi.SLIDE_UP);
    }

    function resume() {
        phase = FLYING;
        slowCount = 0;
    }

    function startRecording() {
        if (session != null || !(Toybox has :ActivityRecording)) { return; }
        session = ActivityRecording.createSession({
            :name => "Paragliding",
            :sport => Activity.SPORT_GENERIC,
            :subSport => Activity.SUB_SPORT_GENERIC
        });
        session.start();
    }

    function save() {
        if (session != null) {
            session.stop();
            session.save();
            session = null;
        }
        reset();
    }

    function discard() {
        if (session != null) {
            session.stop();
            session.discard();
            session = null;
        }
        reset();
    }

    // ready for the next flight
    function reset() {
        phase = GROUND;
        flightSecs = 0; distTakeoff = 0.0; trackLen = 0.0; maxClimb = 0.0; maxAlt = null;
        takeoffLat = null; takeoffLon = null; lastLat = null; lastLon = null;
        fastCount = 0; slowCount = 0;
        circling = false; thAvg = null; thGain = null; lift = []; coreLat = null; coreLon = null; heads = [];
        windSpd = null; windFrom = null; turned = 0.0;
    }

    // ---- thermal and wind

    function thermal() {
        if (speed < 2.0) { return; }
        heads.add(track);
        if (heads.size() > 25) { heads = heads.slice(1, null); }
        var sum = 0.0;
        for (var i = 1; i < heads.size(); i++) { sum += turn(heads[i - 1], heads[i]); }
        var turning = abs(sum);
        if (!circling && turning >= 300.0) {
            circling = true;
            thStartAlt = alt == null ? 0.0 : alt; thStartMs = System.getTimer();
            lift = []; turned = 0.0; gsMin = 99.0; gsMax = 0.0;
        } else if (circling && turning < 120.0) {
            circling = false;
        }
        if (circling) {
            thSecs = (System.getTimer() - thStartMs) / 1000;
            if (alt != null) {
                thGain = alt - thStartAlt;
                if (thSecs >= 5) { thAvg = thGain / thSecs; }
            }
            // the core: where the climb was better than the average of the last 45 s
            lift.add([lat, lon, vario]);
            if (lift.size() > 45) { lift = lift.slice(1, null); }
            var avg = 0.0;
            for (var i = 0; i < lift.size(); i++) { avg += lift[i][2]; }
            avg = avg / lift.size();
            var w = 0.0; var cl = 0.0d; var cn = 0.0d;
            for (var i = 0; i < lift.size(); i++) {
                var x = lift[i][2] - avg;
                if (x > 0) { w += x; cl += lift[i][0] * x; cn += lift[i][1] * x; }
            }
            if (w > 0.05) { coreLat = cl / w; coreLon = cn / w; }
            // wind: over each full turn, half the difference of the fastest and slowest ground speed
            if (heads.size() >= 2) { turned += abs(turn(heads[heads.size() - 2], heads[heads.size() - 1])); }
            if (speed < gsMin) { gsMin = speed; }
            if (speed > gsMax) { gsMax = speed; hdgAtMax = track; }
            if (turned >= 360.0) {
                windSpd = (gsMax - gsMin) / 2.0;
                windFrom = norm(hdgAtMax + 180.0);
                turned = 0.0; gsMin = 99.0; gsMax = 0.0;
            }
        }
    }

    // ---- what the pages show

    // the climb the beeps play now (null: quiet)
    function soundVario() {
        if (testUntil != 0) { return testVario(); }
        return phase == FLYING ? vario : null;
    }

    function shownVario() {
        return testUntil != 0 ? testVario() : vario;
    }

    function testVario() {
        var left = (testUntil - System.getTimer()) / 1000.0;
        if (left > 4.0) { return 2.5; }
        if (left > 2.0) { return -3.0; }
        return 0.0;
    }

    function startTest() {
        testUntil = System.getTimer() + 8000;
    }

    function avgVario() { return average(varioHist, 30); }

    // glide ratio over the last 20 s (null when not gliding down)
    function glide() {
        var v = average(varioHist, 20);
        if (v > -0.2) { return null; }
        return average(speedHist, 20) / -v;
    }

    // [distance m, bearing relative to the track °] to the thermal's core, or null
    function core() {
        if (coreLat == null || !circling) { return null; }
        var d = dist(lat, lon, coreLat, coreLon);
        var b = bearing(lat, lon, coreLat, coreLon);
        return [d, norm(b - track)];
    }

    // ---- small helpers

    function buzz(n) {
        if (!(Attention has :vibrate)) { return; }
        var p = [];
        for (var i = 0; i < n; i++) {
            p.add(new Attention.VibeProfile(100, 200));
            p.add(new Attention.VibeProfile(0, 150));
        }
        Attention.vibrate(p);
    }
}

function average(a, n) {
    var k = a.size() < n ? a.size() : n;
    if (k == 0) { return 0.0; }
    var s = 0.0;
    for (var i = a.size() - k; i < a.size(); i++) { s += a[i]; }
    return s / k;
}

function abs(x) { return x < 0 ? -x : x; }

function norm(d) {
    var x = d - 360.0 * Math.floor(d / 360.0);
    return x >= 360.0 ? x - 360.0 : x;
}

// the signed turn from one track to the next, -180 … 180
function turn(a, b) {
    var d = b - a;
    while (d > 180.0) { d -= 360.0; }
    while (d < -180.0) { d += 360.0; }
    return d;
}

function dist(la1, lo1, la2, lo2) {
    var r = 6371000.0;
    var p1 = Math.toRadians(la1); var p2 = Math.toRadians(la2);
    var dp = p2 - p1; var dl = Math.toRadians(lo2 - lo1);
    var a = Math.sin(dp / 2) * Math.sin(dp / 2) + Math.cos(p1) * Math.cos(p2) * Math.sin(dl / 2) * Math.sin(dl / 2);
    return 2 * r * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

function bearing(la1, lo1, la2, lo2) {
    var p1 = Math.toRadians(la1); var p2 = Math.toRadians(la2);
    var dl = Math.toRadians(lo2 - lo1);
    var y = Math.sin(dl) * Math.cos(p2);
    var x = Math.cos(p1) * Math.sin(p2) - Math.sin(p1) * Math.cos(p2) * Math.cos(dl);
    return norm(Math.toDegrees(Math.atan2(y, x)));
}

function formatTime(secs) {
    var s = secs.toNumber();
    if (s < 3600) { return (s / 60).format("%d") + ":" + (s % 60).format("%02d"); }
    return (s / 3600).format("%d") + ":" + ((s % 3600) / 60).format("%02d");
}
