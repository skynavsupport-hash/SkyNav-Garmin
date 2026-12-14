// The flight computer: vario from the barometer (once a second) and the accelerometer (25 times a second,
// so the climb shows within a second instead of 2-3), height, speed, track, takeoff and landing, the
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
    // the accelerometer: gravity's strength as this watch measures it (slowly averaged), the latest pressure
    // height not yet used
    var g0 = null;
    var accelMs = 0;            // when accelerometer data last came
    var newZ = null;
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
    var groundAlt = null;       // takeoff's height (on the ground: where you are)
    var xcDist = 0.0;           // m, the farthest from takeoff so far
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
        if (phase == GROUND && alt != null) { groundAlt = alt; }
        // the pressure as measured (the watch's own altitude is smoothed and lags)
        var p = null;
        var ai = Activity.getActivityInfo();
        if (ai != null && (ai has :rawAmbientPressure) && ai.rawAmbientPressure != null) { p = ai.rawAmbientPressure; }
        else if (info.pressure != null) { p = info.pressure; }
        var z = null;
        if (p != null && p > 10000) {
            z = 44330.0 * (1.0 - Math.pow(p / 101325.0, 0.190295));
        } else if (info.altitude != null) {
            z = info.altitude;
        }
        if (z == null) { return; }
        var now = System.getTimer();
        var dt = lastBaroMs == 0 ? 1.0 : (now - lastBaroMs) / 1000.0;
        lastBaroMs = now;
        if (dt <= 0.05 || dt > 10.0) { dt = 1.0; }
        if (motion() && kAlt != null) {
            newZ = z;   // used at the end of the next second of accelerometer data
        } else {
            kalman(z, dt);
            settled();
        }
    }

    // the accelerometer is in use: switched on and sending
    function motion() {
        return setting("motion", true) && System.getTimer() - accelMs < 3000;
    }

    // a second of accelerometer data (25 samples, in thousandths of g): the upward acceleration moves
    // the climb at once, then the pressure height corrects it
    function onAccel(data) as Void {
        if (!setting("motion", true) || data.accelerometerData == null) { return; }
        var x = data.accelerometerData.x; var y = data.accelerometerData.y; var zz = data.accelerometerData.z;
        if (x == null || x.size() == 0) { return; }
        accelMs = System.getTimer();
        var dt = 1.0 / x.size();
        for (var i = 0; i < x.size(); i++) {
            // the strength of the acceleration, whichever way the watch is turned: more than gravity when
            // pushed up, less when dropping. Turning the wrist doesn't change it (its direction would).
            var a = Math.sqrt((x[i] * x[i] + y[i] * y[i] + zz[i] * zz[i]).toFloat());
            if (g0 == null) { g0 = a; }
            g0 += (a - g0) * 0.002;                  // gravity as this watch measures it (about 20 s)
            var up = (a - g0) * 0.00980665;          // m/s², upwards
            predict(clamp(up, -4.0, 4.0) * 0.8, dt);
        }
        if (newZ != null && kAlt != null) { update(newZ); newZ = null; settled(); }
    }

    function settled() {
        // shown and played: a little smoothed (half the new value), small wobbles under 0.05 m/s left out
        var v = vario * 0.5 + kVar * 0.5;
        vario = abs(v) < 0.05 ? 0.0 : v;
        varioHist.add(vario);
        if (varioHist.size() > 30) { varioHist = varioHist.slice(1, null); }
        if (phase == FLYING) {
            var v5 = average(varioHist, 5);
            if (v5 > maxClimb) { maxClimb = v5; }
        }
    }

    // with the accelerometer: one step ahead with the measured upward acceleration
    function predict(u, dt) {
        if (kAlt == null) { return; }
        kAlt = kAlt + kVar * dt + u * dt * dt / 2.0;
        kVar = kVar + u * dt;
        var q = 4.0;     // (m/s²)² the accelerometer's noise on the wrist (arm movements)
        var dt2 = dt * dt;
        p00 = p00 + dt * (2.0 * p01 + dt * p11) + q * dt2 * dt2 / 4.0;
        p01 = p01 + dt * p11 + q * dt2 * dt / 2.0;
        p11 = p11 + q * dt2;
    }

    // the pressure height measured
    function update(z) {
        var r = 0.3;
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
            if (distTakeoff > xcDist) { xcDist = distTakeoff; }
            thermal();
            // landed: 30 s slow and level
            slowCount = (speed < 1.5 && abs(vario) < 0.5) ? slowCount + 1 : 0;
            if (slowCount >= 30) { landed(); }
        }
    }

    // once a second
    function tick() as Void {
        if (phase == FLYING) { flightSecs = (System.getTimer() - takeoffMs) / 1000; }
        if ($.view != null) { $.view.autoThermal(); }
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
        flightSecs = 0; distTakeoff = 0.0; trackLen = 0.0; maxClimb = 0.0; maxAlt = null; xcDist = 0.0;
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
        if (!circling && (turning >= 300.0 || entering())) {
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

    // into a thermal: the last turn reached 270°, or 180° with at least 1 m/s average climb over it
    function entering() {
        var cum = 0.0;
        for (var i = heads.size() - 1; i > 0; i--) {
            cum += turn(heads[i - 1], heads[i]);
            var secs = heads.size() - i;
            if (abs(cum) >= 270.0) { return true; }
            if (abs(cum) >= 180.0 && average(varioHist, secs) >= 1.0) { return true; }
        }
        return false;
    }

    // ---- what the pages show

    // the climb the beeps play now (null: quiet). On the ground too, as a vario does: lift the watch and it beeps
    // ("Sound on the ground" off: only in flight).
    function soundVario() {
        if (testUntil != 0) { return testVario(); }
        return (phase == FLYING || setting("groundSound", true)) ? vario : null;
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

    // ATO: height above takeoff (the watch has no terrain heights, so no real AGL)
    function agl() {
        if (alt == null || groundAlt == null) { return null; }
        return alt - groundAlt;
    }

    // the air's own climb: the climb plus what the glider sinks at its airspeed (a usual paraglider: 1.1 m/s at
    // 37 km/h, more when faster or slower). Airspeed: ground speed less the wind, once the wind is known, and
    // kept to what a paraglider flies (25-60 km/h: a strong headwind can make the ground speed near nothing).
    // Only in flight (null on the ground: no glider sinking there).
    function netto() {
        if (phase != FLYING) { return null; }
        var air = speed;
        if (windSpd != null && windFrom != null && hasFix) {
            var tr = Math.toRadians(track); var wt = Math.toRadians(windFrom + 180.0);
            var ax = speed * Math.sin(tr) - windSpd * Math.sin(wt);
            var ay = speed * Math.cos(tr) - windSpd * Math.cos(wt);
            air = Math.sqrt(ax * ax + ay * ay);
        }
        var k = clamp(air * 3.6, 25.0, 60.0) - 30.0;
        return shownVario() + 1.0 + 0.002 * k * k;
    }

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
