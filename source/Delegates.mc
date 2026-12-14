// Buttons and menus.
//  - Up / Down (or swipe up / down): the pages.
//  - Start: on the ground, start the flight now (and recording); in flight, the flight menu (resume, save, discard).
//  - Back: in flight, the flight menu (so a flight isn't lost by mistake); otherwise leave SkyNav.
//  - Hold Up (menu): pages, sound, vibration, sound test.
// Only the buttons do these: a tap or a sideways swipe on the screen does nothing (a sleeve or a glove brushing
// the screen mustn't start, pause or end a flight).

import Toybox.Application;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

class PagesDelegate extends WatchUi.BehaviorDelegate {
    function initialize() { BehaviorDelegate.initialize(); }

    function onNextPage() { $.view.next(); return true; }
    function onPreviousPage() { $.view.prev(); return true; }

    // A button is pressed (Start, Back...): noted, so the select / back that follows is known to come from a
    // button and not from a tap or a swipe on the screen. Returns false: the watch carries on as usual.
    var keyMs = 0;
    function onKeyPressed(evt) { keyMs = System.getTimer(); return false; }
    function fromButton() { return System.getTimer() - keyMs < 1500; }

    // Start: on the ground start the flight now, in flight the flight menu. A tap on the screen: nothing.
    function onSelect() {
        if (!fromButton()) { return true; }
        if ($.flight.session == null) { $.flight.manualStart(); } else { flightMenu(); }
        return true;
    }

    // Back: in flight the flight menu; otherwise leave SkyNav (the watch's own back). A swipe right: nothing.
    function onBack() {
        if (!fromButton()) { return true; }
        if ($.flight.session != null) { flightMenu(); return true; }
        return false;
    }

    function onMenu() { settingsMenu(); return true; }
}

function flightMenu() {
    var m = new WatchUi.Menu2({:title => "Flight " + formatTime($.flight.flightSecs)});
    m.addItem(new WatchUi.MenuItem("Resume", null, :resume, null));
    m.addItem(new WatchUi.MenuItem("Save flight", "and end it", :save, null));
    m.addItem(new WatchUi.MenuItem("Discard", null, :discard, null));
    WatchUi.pushView(m, new FlightMenuDelegate(), WatchUi.SLIDE_UP);
}

// "Landed?" and the flight menu
class FlightMenuDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() { Menu2InputDelegate.initialize(); }

    function onSelect(item) {
        var id = item.getId();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        if (id == :save) { $.flight.save(); $.flight.buzz(1); }
        else if (id == :resume) { $.flight.resume(); }
        else if (id == :discard) {
            WatchUi.pushView(new WatchUi.Confirmation("Discard this flight?"), new DiscardDelegate(), WatchUi.SLIDE_IMMEDIATE);
        }
    }

    function onBack() {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        if ($.flight.phase == LANDED) { $.flight.resume(); }
    }
}

class DiscardDelegate extends WatchUi.ConfirmationDelegate {
    function initialize() { ConfirmationDelegate.initialize(); }
    function onResponse(r) {
        if (r == WatchUi.CONFIRM_YES) { $.flight.discard(); } else if ($.flight.phase == LANDED) { $.flight.resume(); }
        return true;
    }
}

// ---- settings

function settingsMenu() {
    var f = $.flight;
    var m = new WatchUi.Menu2({:title => "SkyNav"});
    m.addItem(new WatchUi.MenuItem("Pages", "" + $.pages.size() + " pages · change them", :pages, null));
    m.addItem(new WatchUi.ToggleMenuItem("Vario sound", null, :sound, f.setting("sound", true), null));
    m.addItem(new WatchUi.ToggleMenuItem("Sound on the ground", "off: only in flight", :groundSound, f.setting("groundSound", true), null));
    m.addItem(new WatchUi.ToggleMenuItem("Buzz in lift", null, :vibrate, f.setting("vibrate", true), null));
    m.addItem(new WatchUi.ToggleMenuItem("Thermal page by itself", "when circling", :autoThermal, f.setting("autoThermal", true), null));
    m.addItem(new WatchUi.ToggleMenuItem("Quick vario", "uses the motion sensor", :motion, f.setting("motion", true), null));
    m.addItem(new WatchUi.MenuItem("Test sound", "climb, sink, quiet", :test, null));
    m.addItem(new WatchUi.MenuItem(f.session == null ? "Start flight now" : "End flight", null, :flight, null));
    m.addItem(new WatchUi.MenuItem("About", "SkyNav " + APP_VERSION, :about, null));
    WatchUi.pushView(m, new SettingsDelegate(), WatchUi.SLIDE_UP);
}

class SettingsDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() { Menu2InputDelegate.initialize(); }

    function onSelect(item) {
        var id = item.getId();
        if (id == :sound || id == :vibrate || id == :motion || id == :groundSound || id == :autoThermal) {
            var key = id == :sound ? "sound" : (id == :vibrate ? "vibrate" : (id == :motion ? "motion" :
                (id == :groundSound ? "groundSound" : "autoThermal")));
            Application.Storage.setValue(key, (item as WatchUi.ToggleMenuItem).isEnabled());
        } else if (id == :pages) {
            pagesMenu();
        } else if (id == :test) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            $.flight.startTest();
        } else if (id == :flight) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            if ($.flight.session == null) { $.flight.manualStart(); } else { flightMenu(); }
        }
    }
}

// ---- changing the pages on the watch

function pagesMenu() {
    var m = new WatchUi.Menu2({:title => "Pages"});
    for (var i = 0; i < $.pages.size(); i++) {
        m.addItem(new WatchUi.MenuItem("Page " + (i + 1), pageSummary($.pages[i]), i, null));
    }
    if ($.pages.size() < 8) { m.addItem(new WatchUi.MenuItem("+ Add a page", null, :add, null)); }
    m.addItem(new WatchUi.MenuItem("Standard pages", "start again", :standard, null));
    WatchUi.pushView(m, new PagesMenuDelegate(), WatchUi.SLIDE_LEFT);
}

function pageSummary(pg) {
    if (pg[0] == STYLE_THERMAL) { return "Thermal arrow"; }
    var big = bigIndex(pg[0]); if (big < 0) { big = 0; }
    return styleName(pg[0]) + " · " + instName(INSTS[pg[1][big]]);
}

class PagesMenuDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() { Menu2InputDelegate.initialize(); }

    function onSelect(item) {
        var id = item.getId();
        // the page's menu opens over this list (back from it shows the list again, up to date)
        if (id == :add) {
            $.pages.add([STYLE_THREE, [idx(:alt), idx(:vario), idx(:time)]]);
            savePages();
            pageMenu($.pages.size() - 1);
        } else if (id == :standard) {
            $.pages = defaultPages(); savePages(); $.view.page = 0;
            WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
            pagesMenu();
        } else {
            pageMenu(id);
        }
    }
}

function pageMenu(n) {
    var pg = $.pages[n];
    var m = new WatchUi.Menu2({:title => "Page " + (n + 1)});
    m.addItem(new WatchUi.MenuItem("Layout", styleName(pg[0]), :layout, null));
    for (var k = 0; k < pg[1].size(); k++) {
        m.addItem(new WatchUi.MenuItem(instName(INSTS[pg[1][k]]), slotName(pg[0], k), k, null));
    }
    if (pg[0] == STYLE_GRID && pg[1].size() < 6) { m.addItem(new WatchUi.MenuItem("+ Add a number", null, :addNum, null)); }
    if (pg[0] == STYLE_GRID && pg[1].size() > 2) { m.addItem(new WatchUi.MenuItem("- Remove the last number", null, :delNum, null)); }
    if (n > 0) { m.addItem(new WatchUi.MenuItem("Move earlier", null, :earlier, null)); }
    if ($.pages.size() > 1) { m.addItem(new WatchUi.MenuItem("Remove this page", null, :remove, null)); }
    m.addItem(new WatchUi.MenuItem("Show this page", null, :show, null));
    WatchUi.pushView(m, new PageMenuDelegate(n), WatchUi.SLIDE_LEFT);
}

class PageMenuDelegate extends WatchUi.Menu2InputDelegate {
    var n;
    function initialize(n0) { Menu2InputDelegate.initialize(); n = n0; }

    function onSelect(item) {
        var id = item.getId();
        var pg = $.pages[n];
        if (id == :layout) {
            var m = new WatchUi.Menu2({:title => "Layout"});
            for (var st = 0; st <= STYLE_LAST; st++) { m.addItem(new WatchUi.MenuItem(styleName(st), st == pg[0] ? "chosen" : null, st, null)); }
            WatchUi.pushView(m, new StyleDelegate(n), WatchUi.SLIDE_LEFT);
        } else if (id == :addNum) {
            pg[1].add(idx(:alt)); savePages(); reopen();
        } else if (id == :delNum) {
            pg[1] = pg[1].slice(0, pg[1].size() - 1); savePages(); reopen();
        } else if (id == :earlier) {
            var t = $.pages[n - 1]; $.pages[n - 1] = pg; $.pages[n] = t; savePages();
            n = n - 1; reopen();
        } else if (id == :remove) {
            $.pages = $.pages.slice(0, n).addAll($.pages.slice(n + 1, null)); savePages();
            WatchUi.popView(WatchUi.SLIDE_IMMEDIATE); WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
            pagesMenu();
        } else if (id == :show) {
            $.view.page = n;
            WatchUi.popView(WatchUi.SLIDE_IMMEDIATE); WatchUi.popView(WatchUi.SLIDE_IMMEDIATE); WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        } else {
            // a number: choose another
            var m = new WatchUi.Menu2({:title => slotName(pg[0], id), :focus => pg[1][id]});
            for (var i = 0; i < INSTS.size(); i++) {
                m.addItem(new WatchUi.MenuItem(instName(INSTS[i]), i == pg[1][id] ? "chosen" : null, i, null));
            }
            WatchUi.pushView(m, new InstDelegate(n, id), WatchUi.SLIDE_LEFT);
        }
    }

    function reopen() {
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        pageMenu(n);
    }

    function onBack() {
        // back to the list of pages, with the summaries up to date
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE); WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        pagesMenu();
    }
}

class StyleDelegate extends WatchUi.Menu2InputDelegate {
    var n;
    function initialize(n0) { Menu2InputDelegate.initialize(); n = n0; }
    function onSelect(item) {
        var st = item.getId();
        if (st != $.pages[n][0]) { $.pages[n] = restyle($.pages[n], st); savePages(); }
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);   // the layout list
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);   // the old page menu
        pageMenu(n);
    }
}

class InstDelegate extends WatchUi.Menu2InputDelegate {
    var n; var k;
    function initialize(n0, k0) { Menu2InputDelegate.initialize(); n = n0; k = k0; }
    function onSelect(item) {
        $.pages[n][1][k] = item.getId(); savePages();
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        pageMenu(n);
    }
}
