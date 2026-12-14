// SkyNav for Garmin: a paragliding vario and flight pages for the Forerunner 265.
// The sensors feed the flight computer (Flight.mc) once a second; the pages (PagesView.mc) draw it;
// the beeps (VarioTone.mc) play the climb; the flight is recorded as a Garmin activity (FIT) and
// goes to Garmin Connect like any other activity.

import Toybox.Application;
import Toybox.Lang;
import Toybox.Position;
import Toybox.Sensor;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

const APP_VERSION = "0.4.0";

// shared by the pages, the menus and the sensors
var flight = null;
var tone = null;
var view = null;

class SkyNavApp extends Application.AppBase {
    var timer = null;

    function initialize() {
        AppBase.initialize();
        $.flight = new Flight();
        $.tone = new VarioTone();
        loadPages();
    }

    function onStart(state) {
        Position.enableLocationEvents(Position.LOCATION_CONTINUOUS, method(:onPosition));
        Sensor.enableSensorEvents(method(:onSensor));
        // the accelerometer, 25 times a second (delivered each second): a quicker vario
        if (Sensor has :registerSensorDataListener) {
            try {
                Sensor.registerSensorDataListener(method(:onAccel), {:period => 1, :accelerometer => {:enabled => true, :sampleRate => 25}});
            } catch (e) {
                System.println("no accelerometer data: " + e.getErrorMessage());
            }
        }
        timer = new Timer.Timer();
        timer.start(method(:onTick), 1000, true);
    }

    function onStop(state) {
        Position.enableLocationEvents(Position.LOCATION_DISABLE, method(:onPosition));
        Sensor.enableSensorEvents(null);
        if (Sensor has :unregisterSensorDataListener) { Sensor.unregisterSensorDataListener(); }
        if (timer != null) { timer.stop(); }
        // closed by the watch in flight (low battery, another activity): keep the flight
        if ($.flight.session != null) { $.flight.save(); }
    }

    function getInitialView() {
        $.view = new PagesView();
        return [$.view, new PagesDelegate()];
    }

    function onPosition(info as Position.Info) as Void {
        $.flight.onFix(info);
    }

    // about once a second: pressure and the watch's altitude
    function onSensor(info as Sensor.Info) as Void {
        $.flight.onBaro(info);
        var v = $.flight.soundVario();
        if (v != null) { $.tone.play(v); }
        WatchUi.requestUpdate();
    }

    function onAccel(data as Sensor.SensorData) as Void {
        $.flight.onAccel(data);
    }

    function onTick() as Void {
        $.flight.tick();
        WatchUi.requestUpdate();
    }
}

function getApp() as SkyNavApp {
    return Application.getApp() as SkyNavApp;
}
