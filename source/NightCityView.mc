// NIGHT CITY OS — the watch face screen.
//
// The full layout with LIVE readings from the watch.
// Any reading the watch can't give us right now is shown as "--" instead of crashing.
// When you raise your wrist, the face plays a short "glitch" (see GLITCH below).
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
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.Timer;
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
const COLOR_SCAN_HOT = 0x22253A; // scanlines during a glitch flicker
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

// Font sizes are baked into the font files themselves; see tools/make_fonts.py.

// Always-on mode
const Y_AOD_TIME     = 196;
const Y_AOD_PWR      = 250;
const AOD_SHIFT_STEP = 4;   // pixels per nudge; time wanders up to 8 px from centre

// ---------------------------------------------------------------------------
// GLITCH — the short shake when you raise your wrist.
// ---------------------------------------------------------------------------
const GLITCH_OFF     = 0;
const GLITCH_SECONDS = 1;  // option B: rides the watch's normal once-a-second redraw (3 frames)
const GLITCH_BURST   = 2;  // option A: a timer redraws ~12 times a second for 2.4 s
const GLITCH_MODE    = GLITCH_BURST;

const GLITCH_BURST_MS      = 80;  // time between burst frames
const GLITCH_BURST_FRAMES  = 30;  // 30 x 80 ms = 2.4 s
const GLITCH_SECOND_FRAMES = 3;   // option B: 3 once-a-second frames
const GLITCH_MAX_JITTER    = 8;   // most the time can jump sideways, in pixels
const GLITCH_MAX_SPLIT     = 10;  // most extra spread of the magenta/teal copies

// PREVIEW ONLY: replay the glitch every few seconds so it can be watched in the
// simulator without lowering and raising the wrist. Must be false on the real watch.
const GLITCH_PREVIEW_REPEAT = false;
const GLITCH_PREVIEW_EVERY_MS = 5000;


class NightCityView extends WatchUi.WatchFace {
    // The custom fonts, loaded once when the face starts.
    //   time     - big neon digits (Orbitron, bold)
    //   aodTime  - thin digits for always-on mode (Orbitron, regular)
    //   small    - terminal-style text (Share Tech Mono): header, steps, AOD battery
    //   medium   - terminal-style text, a bit bigger: date, stat row
    private var _fontTime    as Graphics.FontType = Graphics.FONT_NUMBER_HOT;
    private var _fontAodTime as Graphics.FontType = Graphics.FONT_NUMBER_MEDIUM;
    private var _fontSmall   as Graphics.FontType = Graphics.FONT_XTINY;
    private var _fontMedium  as Graphics.FontType = Graphics.FONT_XTINY;

    // True while the wrist is down and the watch is in always-on (low power) mode.
    private var _sleeping as Boolean = false;

    // Glitch state: how many frames are left, out of how many, and the burst timer.
    private var _glitchLeft  as Number = 0;
    private var _glitchTotal as Number = 1;
    private var _glitchStartedAt as Number = 0;
    private var _glitchTimer as Timer.Timer? = null;

    function initialize() {
        WatchFace.initialize();
        Math.srand(System.getTimer());
    }

    // The face has just appeared (e.g. coming back from another screen): glitch.
    function onShow() as Void {
        startGlitch();
    }

    function onHide() as Void {
        stopGlitch();
    }

    // Runs once before the first drawing: load the custom fonts from the app's resources.
    function onLayout(dc as Graphics.Dc) as Void {
        _fontTime    = WatchUi.loadResource(Rez.Fonts.NeonTime) as Graphics.FontType;
        _fontAodTime = WatchUi.loadResource(Rez.Fonts.NeonAod) as Graphics.FontType;
        _fontSmall   = WatchUi.loadResource(Rez.Fonts.TermSmall) as Graphics.FontType;
        _fontMedium  = WatchUi.loadResource(Rez.Fonts.TermMed) as Graphics.FontType;
    }

    // The watch calls these when you lower / raise your wrist.
    function onEnterSleep() as Void {
        _sleeping = true;
        stopGlitch(); // no animation is allowed in always-on mode
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        _sleeping = false;
        startGlitch();
        WatchUi.requestUpdate();
    }

    // Begin a glitch. In burst mode a timer asks for a redraw every 80 ms;
    // in seconds mode we just mark the next 3 normal redraws as glitchy.
    function startGlitch() as Void {
        if (GLITCH_MODE == GLITCH_OFF) {
            return;
        }
        _glitchStartedAt = System.getTimer();
        _glitchTotal = (GLITCH_MODE == GLITCH_BURST) ? GLITCH_BURST_FRAMES : GLITCH_SECOND_FRAMES;
        _glitchLeft = _glitchTotal;
        if (GLITCH_MODE == GLITCH_BURST) {
            if (_glitchTimer == null) {
                _glitchTimer = new Timer.Timer();
            }
            _glitchTimer.stop();
            _glitchTimer.start(method(:onGlitchTick), GLITCH_BURST_MS, true);
        }
        WatchUi.requestUpdate();
    }

    // One burst frame has passed.
    function onGlitchTick() as Void {
        _glitchLeft -= 1;
        if (_glitchLeft <= 0) {
            stopGlitch();
        }
        WatchUi.requestUpdate();
    }

    function stopGlitch() as Void {
        _glitchLeft = 0;
        if (_glitchTimer != null) {
            _glitchTimer.stop();
        }
    }

    // How strong the glitch is right now: 1.0 at the start, fading to 0.0.
    function glitchStrength() as Float {
        return (_glitchLeft <= 0) ? 0.0 : _glitchLeft.toFloat() / _glitchTotal;
    }

    // A random whole number from 0 up to (but not including) n.
    function rnd(n as Number) as Number {
        return (n <= 0) ? 0 : Math.rand() % n;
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

        // Preview only: start a new glitch every few seconds.
        if (GLITCH_PREVIEW_REPEAT && _glitchLeft <= 0
                && System.getTimer() - _glitchStartedAt > GLITCH_PREVIEW_EVERY_MS) {
            startGlitch();
        }
        var g = glitchStrength();

        // Wipe the screen to the background colour.
        dc.setColor(COLOR_BG, COLOR_BG);
        dc.clear();

        drawScanlines(dc, w, h, g);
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
        drawSpacedText(dc, cx, Y_HEADER, _fontSmall, "NIGHT CITY OS // 265", 1, COLOR_MAGENTA);
        drawDate(dc, cx);
        drawTime(dc, cx, g);
        drawHeartLine(dc, cx);
        drawStats(dc, cx, bpm, battery, messages);
        drawSteps(dc, cx, steps, goal);

        // Seconds mode: each normal once-a-second redraw uses up one glitch frame.
        if (GLITCH_MODE == GLITCH_SECONDS && _glitchLeft > 0) {
            _glitchLeft -= 1;
        }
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
        dc.drawText(cx + dx, Y_AOD_PWR + dy, _fontSmall,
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
    // During a glitch they sometimes flicker brighter and slip down a couple of pixels.
    function drawScanlines(dc as Graphics.Dc, w as Number, h as Number, g as Float) as Void {
        var color = COLOR_SCANLINE;
        var start = 0;
        if (g > 0.0 && rnd(3) == 0) {
            color = COLOR_SCAN_HOT;
            start = 2;
        }
        dc.setPenWidth(1);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        for (var y = start; y < h; y += SCANLINE_GAP) {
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
        drawSpacedText(dc, cx, Y_DATE, _fontMedium, text, 1, COLOR_BODY);
    }

    // The big time with a fake "chromatic glitch": a magenta copy nudged left,
    // a teal copy nudged right, then the real cyan time on top.
    // While glitching (g > 0) the whole time jumps sideways at random, the colour
    // copies spread further apart, and thin "tear" lines flash across the digits.
    // Everything shrinks back to normal as g fades to 0.
    function drawTime(dc as Graphics.Dc, cx as Number, g as Float) as Void {
        var text = timeString();
        var font = _fontTime;
        var just = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        var x = cx;
        var split = GLITCH_SHIFT;
        var tearCount = 0;
        if (g > 0.0) {
            var jitter = (GLITCH_MAX_JITTER * g).toNumber();
            x += rnd(jitter * 2 + 1) - jitter;
            split += rnd((GLITCH_MAX_SPLIT * g).toNumber() + 1);
            tearCount = rnd(3);
        }

        dc.setColor(COLOR_MAGENTA, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x - split, Y_TIME, font, text, just);
        dc.setColor(COLOR_TEAL, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + split, Y_TIME, font, text, just);
        dc.setColor(COLOR_CYAN, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, Y_TIME, font, text, just);

        // Tear lines: short bright bars across the digits, placed at random.
        for (var i = 0; i < tearCount; i++) {
            var barY = Y_TIME - 40 + rnd(80);
            var barW = 40 + rnd(140);
            var barX = cx - 160 + rnd(320 - barW);
            dc.setColor((rnd(2) == 0) ? COLOR_MAGENTA : COLOR_CYAN, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(barX, barY, barW, 2 + rnd(2));
        }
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

    // The stat row: "BPM 64  PWR 82%  MSG 3". Labels magenta, values light.
    function drawStats(dc as Graphics.Dc, cx as Number, bpm as Number?, battery as Float?, messages as Number?) as Void {
        var font = _fontMedium;
        var parts = [
            ["BPM ", orDashes(bpm)],
            ["  PWR ", (battery == null) ? "--" : orDashes(battery) + "%"],
            ["  MSG ", orDashes(messages)]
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
        dc.drawText(cx, Y_STEPS, _fontSmall, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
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

