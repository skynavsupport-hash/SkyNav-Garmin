// The vario's beeps, played a second at a time (each new climb from the barometer starts the next second):
// in lift, beeps that get higher and quicker the stronger the climb; in strong sink, one long low tone.
// And a short buzz on the wrist in lift, if chosen.

import Toybox.Attention;
import Toybox.Lang;

class VarioTone {
    var climbFrom = 0.1;    // m/s: beeps from this climb
    var sinkFrom = -2.0;    // m/s: the sink tone from this sink

    function play(v) {
        var f = $.flight;
        if (f.setting("sound", true) && (Attention has :playTone)) {
            if (v >= climbFrom) {
                var freq = clamp(700 + 140 * v, 700, 2000).toNumber();
                var period = clamp(600 - 90 * v, 160, 600).toNumber();
                var on = (period * 0.55).toNumber();
                var n = (1000 / period).toNumber();
                if (n < 1) { n = 1; }
                var p = [];
                for (var i = 0; i < n; i++) {
                    p.add(new Attention.ToneProfile(freq, on));
                    p.add(new Attention.ToneProfile(0, period - on));
                }
                Attention.playTone({:toneProfile => p});
            } else if (v <= sinkFrom) {
                var freq = clamp(420 + 40 * v, 200, 400).toNumber();
                Attention.playTone({:toneProfile => [new Attention.ToneProfile(freq, 900)]});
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
