// NIGHT CITY OS — the watch face screen.
//
// Phase 2: the full layout with LIVE readings from the watch.
// Any reading the watch can't give us right now is shown as "--" instead of crashing.
//
// Two modes:
//   * Raised wrist (high power): the full design below.
//   * Always-on (low power, wrist down): only dim thin time + tiny battery, on pure
//     black, nudged a few pixels every minute. This protects the AMOLED screen from
//     burn-in (Garmin's rule: under 10% of the screen's brightness).
//
// Everything is drawn in layers, back to front:
//   scanlines -> skyline -> step ring -> header -> date -> time -> heart line -> stats -> steps
import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// ---------------------------------------------------------------------------
// COLOURS — change these to restyle the whole face.
// ---------------------------------------------------------------------------
const COLOR_BG       = 0x05060A; // background, near black
const COLOR_CYAN     = 0x22E6FF; // primary neon: time, heart line
const COLOR_MAGENTA  = 0xFF2BD6; // accent neon: ring, labels, header
const COLOR_TEAL     = 0x00B3A6; // right-hand "glitch" copy of the time
const COLOR_BODY     = 0xC9D3E6; // normal text
const COLOR_MUTED    = 0x8A93A6; // quiet text
const COLOR_SKYLINE  = 0x2A0F33; // city silhouette
const COLOR_TRACK    = 0x2A1030; // empty part of the step ring
const COLOR_SCANLINE = 0x0D0E16; // faint horizontal lines
const COLOR_AOD_TIME = 0x1FA9BD; // always-on time: a dimmer cyan
const COLOR_AOD_TEXT = 0x4A5263; // always-on battery text: very dim grey

// ---------------------------------------------------------------------------
// LAYOUT — positions in pixels on the 416 x 416 screen.
// ---------------------------------------------------------------------------
const RING_RADIUS  = 196;
const RING_WIDTH   = 8;
const Y_HEADER     = 72;
const Y_DATE       = 100;
const Y_TIME       = 172;  // centre of the big time
const GLITCH_SHIFT = 3;    // how far the magenta/teal copies sit from the real time
const Y_HEART      = 247;  // the flat part of the heart line
const Y_STATS      = 293;
const Y_STEPS      = 318;
const SCANLINE_GAP = 4;
const SKYLINE_TOP  = 336;  // highest rooftop; keeps the city below the steps text

// Text sizes in pixels for the small text (uses the watch's built-in condensed font,
// which can be scaled to any size — the fixed "tiny" fonts are too big for this layout).
const SIZE_HEADER = 19;
const SIZE_DATE   = 24;
const SIZE_STATS  = 23;
const SIZE_STEPS  = 19;

// Always-on mode
const SIZE_AOD_TIME  = 76;  // thin condensed digits
const SIZE_AOD_SMALL = 18;
const Y_AOD_TIME     = 196;
const Y_AOD_PWR      = 250;
const AOD_SHIFT_STEP = 4;   // pixels per nudge; time wanders up to 8 px from centre


class NightCityView extends WatchUi.WatchFace {
    // The small-text fonts, loaded once when the face starts.
    private var _fontHeader as Graphics.FontType = Graphics.FONT_XTINY;
    private var _fontDate   as Graphics.FontType = Graphics.FONT_XTINY;
    private var _fontStats  as Graphics.FontType = Graphics.FONT_XTINY;
    private var _fontSteps  as Graphics.FontType = Graphics.FONT_XTINY;
    private var _fontAodTime  as Graphics.FontType = Graphics.FONT_NUMBER_MEDIUM;
    private var _fontAodSmall as Graphics.FontType = Graphics.FONT_XTINY;

    // True while the wrist is down and the watch is in always-on (low power) mode.
    private var _sleeping as Boolean = false;

    function initialize() {
        WatchFace.initialize();
    }

    // Runs once before the first drawing: load the scalable fonts.
    // If the watch can't supply one, we quietly keep the built-in tiny font.
    function onLayout(dc as Graphics.Dc) as Void {
        _fontHeader = loadFont("RobotoCondensedBold", SIZE_HEADER);
        _fontDate   = loadFont("RobotoCondensedRegular", SIZE_DATE);
        _fontStats  = loadFont("RobotoCondensedRegular", SIZE_STATS);
        _fontSteps  = loadFont("RobotoCondensedRegular", SIZE_STEPS);
        _fontAodTime  = loadFont("RobotoCondensedRegular", SIZE_AOD_TIME);
        _fontAodSmall = loadFont("RobotoCondensedRegular", SIZE_AOD_SMALL);
    }

    // The watch calls these when you lower / raise your wrist.
    function onEnterSleep() as Void {
        _sleeping = true;
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        _sleeping = false;
        WatchUi.requestUpdate();
    }

    function loadFont(face as String, size as Number) as Graphics.FontType {
        var f = Graphics.getVectorFont({:face => face, :size => size});
        return (f != null) ? f : Graphics.FONT_XTINY;
    }

    // Called every time the watch wants a fresh picture.
    function onUpdate(dc as Graphics.Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var cy = h / 2;

        if (_sleeping) {
            drawAlwaysOn(dc, cx);
            return;
        }

        // Wipe the screen to the background colour.
        dc.setColor(COLOR_BG, COLOR_BG);
        dc.clear();

        drawScanlines(dc, w, h);
        drawSkyline(dc, w, h);
        // Read everything from the watch once per redraw. Any of these can be null.
        var steps = null;
        var goal = null;
        var activity = ActivityMonitor.getInfo();
        if (activity != null) {
            steps = activity.steps;
            goal = activity.stepGoal;
        }
        var bpm = readHeartRate();
        var battery = System.getSystemStats().battery;
        var messages = System.getDeviceSettings().notificationCount;

        drawStepRing(dc, cx, cy, steps, goal);
        drawSpacedText(dc, cx, Y_HEADER, _fontHeader, "NIGHT CITY OS // 265", 2, COLOR_MAGENTA);
        drawDate(dc, cx);
        drawTime(dc, cx);
        drawHeartLine(dc, cx);
        drawStats(dc, cx, bpm, battery, messages);
        drawSteps(dc, cx, steps, goal);
    }

    // ALWAYS-ON VIEW. Pure black, thin dim time, tiny battery. Nothing else.
    // The whole block moves to one of 25 spots (a 5 x 5 grid, 4 px apart)
    // depending on the minute, so no pixel stays lit in the same place.
    function drawAlwaysOn(dc as Graphics.Dc, cx as Number) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        var clock = System.getClockTime();
        var dx = (clock.min % 5 - 2) * AOD_SHIFT_STEP;
        var dy = ((clock.min / 5) % 5 - 2) * AOD_SHIFT_STEP;
        var just = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        dc.setColor(COLOR_AOD_TIME, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx + dx, Y_AOD_TIME + dy, _fontAodTime, timeString(), just);

        var battery = System.getSystemStats().battery;
        dc.setColor(COLOR_AOD_TEXT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx + dx, Y_AOD_PWR + dy, _fontAodSmall,
            "PWR " + ((battery == null) ? "--" : orDashes(battery) + "%"), just);
    }

    // "HH:MM", following the watch's 12/24-hour setting.
    function timeString() as String {
        var clock = System.getClockTime();
        var hour = clock.hour;
        if (!System.getDeviceSettings().is24Hour) {
            hour = hour % 12;
            if (hour == 0) {
                hour = 12;
            }
        }
        return hour.format("%02d") + ":" + clock.min.format("%02d");
    }

    // Current heart rate. First asks for the live reading; if there isn't one
    // (watch off the wrist, sensor warming up), falls back to the most recent
    // value in the watch's heart-rate history. Returns null if neither exists.
    function readHeartRate() as Number? {
        var info = Activity.getActivityInfo();
        if (info != null && info.currentHeartRate != null) {
            return info.currentHeartRate;
        }
        if (ActivityMonitor has :getHeartRateHistory) {
            var sample = ActivityMonitor.getHeartRateHistory(1, true).next();
            if (sample != null && sample.heartRate != null
                    && sample.heartRate != ActivityMonitor.INVALID_HR_SAMPLE) {
                return sample.heartRate;
            }
        }
        return null;
    }

    // Turns a reading into text, or "--" when there is no reading.
    function orDashes(value as Numeric?) as String {
        return (value == null) ? "--" : value.toNumber().toString();
    }

    // Faint horizontal lines every few pixels, like an old monitor.
    function drawScanlines(dc as Graphics.Dc, w as Number, h as Number) as Void {
        dc.setPenWidth(1);
        dc.setColor(COLOR_SCANLINE, Graphics.COLOR_TRANSPARENT);
        for (var y = 0; y < h; y += SCANLINE_GAP) {
            dc.drawLine(0, y, w, y);
        }
    }

    // A jagged city silhouette along the bottom. Each pair is an (x, y) corner;
    // the shape walks left to right across the rooftops, then closes along the bottom.
    function drawSkyline(dc as Graphics.Dc, w as Number, h as Number) as Void {
        var roofs = [
            [0, 352], [30, 352], [30, 334], [52, 334], [52, 346], [70, 346],
            [70, 318], [80, 318], [80, 308], [90, 308], [90, 318], [100, 318],
            [100, 340], [124, 340], [124, 326], [146, 326], [146, 344], [160, 344],
            [160, 300], [168, 300], [168, 288], [174, 288], [174, 300], [182, 300],
            [182, 336], [204, 336], [204, 322], [222, 322], [222, 342], [238, 342],
            [238, 312], [262, 312], [262, 330], [276, 330], [276, 296], [282, 296],
            [282, 284], [288, 284], [288, 296], [296, 296], [296, 338], [318, 338],
            [318, 324], [336, 324], [336, 346], [352, 346], [352, 330], [372, 330],
            [372, 350], [416, 350]
        ];
        // The rooftops above were sketched between y=284 and y=352; squash them
        // into the strip below SKYLINE_TOP so the city never covers any text.
        for (var i = 0; i < roofs.size(); i++) {
            roofs[i][1] = SKYLINE_TOP + (roofs[i][1] - 284) / 2;
        }
        roofs.add([w, h]);
        roofs.add([0, h]);
        dc.setColor(COLOR_SKYLINE, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(roofs);
    }

    // The ring around the edge: a dark track, then a magenta arc that grows
    // clockwise from 12 o'clock as you walk.
    function drawStepRing(dc as Graphics.Dc, cx as Number, cy as Number, steps as Number?, goal as Number?) as Void {
        dc.setPenWidth(RING_WIDTH);
        dc.setColor(COLOR_TRACK, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy, RING_RADIUS);

        // No step data (or no goal set): show just the empty track.
        if (steps == null || goal == null || goal <= 0 || steps <= 0) {
            dc.setPenWidth(1);
            return;
        }
        var fraction = steps.toFloat() / goal;
        dc.setColor(COLOR_MAGENTA, Graphics.COLOR_TRANSPARENT);
        if (fraction >= 1.0) {
            dc.drawCircle(cx, cy, RING_RADIUS); // goal reached: full ring
        } else {
            // Angles: 90 = 12 o'clock; going clockwise means the angle shrinks.
            var endAngle = 90 - (360 * fraction).toNumber();
            if (endAngle != 90) {
                dc.drawArc(cx, cy, RING_RADIUS, Graphics.ARC_CLOCKWISE, 90, endAngle);
            }
        }
        dc.setPenWidth(1);
    }

    // Draws text one letter at a time with extra space between letters,
    // centred on x. (The built-in fonts have no letter-spacing setting.)
    function drawSpacedText(dc as Graphics.Dc, x as Number, y as Number, font as Graphics.FontType,
                            text as String, spacing as Number, color as Number) as Void {
        var chars = text.toCharArray();
        var total = 0;
        for (var i = 0; i < chars.size(); i++) {
            total += dc.getTextWidthInPixels(chars[i].toString(), font) + spacing;
        }
        total -= spacing;

        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        var cursor = x - total / 2;
        for (var i = 0; i < chars.size(); i++) {
            var s = chars[i].toString();
            dc.drawText(cursor, y, font, s, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            cursor += dc.getTextWidthInPixels(s, font) + spacing;
        }
    }

    // Today's date, e.g. "TUE 01 DEC".
    function drawDate(dc as Graphics.Dc, cx as Number) as Void {
        var info = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var text = Lang.format("$1$ $2$ $3$", [
            info.day_of_week.toString().toUpper(),
            (info.day as Number).format("%02d"),
            info.month.toString().toUpper()
        ]);
        drawSpacedText(dc, cx, Y_DATE, _fontDate, text, 1, COLOR_BODY);
    }

    // The big time with a fake "chromatic glitch": a magenta copy nudged left,
    // a teal copy nudged right, then the real cyan time on top.
    function drawTime(dc as Graphics.Dc, cx as Number) as Void {
        var text = timeString();
        var font = Graphics.FONT_NUMBER_HOT;
        var just = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        dc.setColor(COLOR_MAGENTA, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx - GLITCH_SHIFT, Y_TIME, font, text, just);
        dc.setColor(COLOR_TEAL, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx + GLITCH_SHIFT, Y_TIME, font, text, just);
        dc.setColor(COLOR_CYAN, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, Y_TIME, font, text, just);
    }

    // A thin terminal-style heart line with one heartbeat spike. Decoration only.
    function drawHeartLine(dc as Graphics.Dc, cx as Number) as Void {
        var y = Y_HEART;
        // Each pair is (x offset from centre, y offset from the flat line).
        var pts = [
            [-150, 0], [-40, 0], [-32, -4], [-24, 0], [-14, 0],
            [-8, 10], [0, -25], [8, 18], [14, 0], [26, 0],
            [36, -6], [46, 0], [150, 0]
        ];
        dc.setPenWidth(2);
        dc.setColor(COLOR_CYAN, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < pts.size() - 1; i++) {
            dc.drawLine(cx + pts[i][0], y + pts[i][1], cx + pts[i + 1][0], y + pts[i + 1][1]);
        }
        dc.setPenWidth(1);
    }

    // The stat row: "BPM 64   PWR 82%   MSG 3". Labels magenta, values light.
    function drawStats(dc as Graphics.Dc, cx as Number, bpm as Number?, battery as Float?, messages as Number?) as Void {
        var font = _fontStats;
        var parts = [
            ["BPM ", orDashes(bpm)],
            ["   PWR ", (battery == null) ? "--" : orDashes(battery) + "%"],
            ["   MSG ", orDashes(messages)]
        ];

        // Measure the whole row first so it can be centred.
        var total = 0;
        for (var i = 0; i < parts.size(); i++) {
            total += dc.getTextWidthInPixels(parts[i][0], font) + dc.getTextWidthInPixels(parts[i][1], font);
        }

        var x = cx - total / 2;
        var just = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        for (var i = 0; i < parts.size(); i++) {
            dc.setColor(COLOR_MAGENTA, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, Y_STATS, font, parts[i][0], just);
            x += dc.getTextWidthInPixels(parts[i][0], font);
            dc.setColor(COLOR_BODY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, Y_STATS, font, parts[i][1], just);
            x += dc.getTextWidthInPixels(parts[i][1], font);
        }
    }

    // "STEPS 6,840 / 10,000" in small muted text.
    function drawSteps(dc as Graphics.Dc, cx as Number, steps as Number?, goal as Number?) as Void {
        var text = "STEPS " + ((steps == null) ? "--" : withCommas(steps))
                 + " / " + ((goal == null) ? "--" : withCommas(goal));
        dc.setColor(COLOR_MUTED, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, Y_STEPS, _fontSteps, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Turns 6840 into "6,840".
    function withCommas(n as Number) as String {
        var s = n.toString();
        var out = "";
        var count = 0;
        for (var i = s.length() - 1; i >= 0; i--) {
            out = s.substring(i, i + 1) + out;
            count++;
            if (count % 3 == 0 && i > 0) {
                out = "," + out;
            }
        }
        return out;
    }
}
