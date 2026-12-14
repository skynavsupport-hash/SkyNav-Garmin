// The vario's beeps, as the SkyNav phone app's (shared/VarioTone.kt): in lift from 0.1 m/s, beeps that rise in
// pitch (650 + 110 Hz per m/s, up to 1900) and quicken (a beep every 0.55 s / (1 + 0.45 × climb), on 55% of
// it); in sink below -2.5 m/s one long tone that falls (420 + 40 Hz per m/s). The watch's small speaker is
// quiet low down, so every pitch is raised by half (as the Galaxy Watch app does).
// Played a second at a time: each new climb from the sensors plays the next second.
// And a short buzz on the wrist in lift, if chosen.

import Toybox.Attention;
import Toybox.Lang;
import Toybox.System;

class VarioTone {
    var climbFrom = 0.1;    // m/s
    var sinkFrom = -2.5;    // m/s
    var pitch = 1.5;

    function play(v) {
        var f = $.flight;
        if (f.setting("sound", true) && (Attention has :playTone)) {
            if (v >= climbFrom) {
                var freq = (clamp(650 + 110 * v, 650, 1900) * pitch).toNumber();
                var period = (clamp(0.55 / (1 + 0.45 * v), 0.12, 0.55) * 1000).toNumber();
                var on = (period * 0.55).toNumber();
                // as many beeps as fit in this second (at least one)
                var n = (1000 + period / 2) / period;
                if (n < 1) { n = 1; }
                var p = [];
                for (var i = 0; i < n; i++) {
                    p.add(new Attention.ToneProfile(freq, on));
                    p.add(new Attention.ToneProfile(0, period - on));
                }
                Attention.playTone({:toneProfile => p});
            } else if (v <= sinkFrom) {
                var freq = (clamp(420 + 40 * v, 180, 420) * pitch).toNumber();
                Attention.playTone({:toneProfile => [new Attention.ToneProfile(freq, 950)]});
            }
        }
        if (f.setting("vibrate", true) && v >= 0.5 && (Attention has :vibrate)) {
            Attention.vibrate([new Attention.VibeProfile(v > 2.0 ? 100 : 60, v > 2.0 ? 90 : 60)]);
        }
    }
}

function clamp(x, lo, hi) {
    return x < lo ? lo : (x > hi ? hi : x);
}
