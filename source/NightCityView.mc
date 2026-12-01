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
//   scanlines -> skyline (neon outline) -> day ring -> battery -> date -> time -> heart line -> bedtime readout
import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.Timer;
import Toybox.UserProfile;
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
const COLOR_TRACK    = 0x2A1030; // unlit bars of the day dial
const COLOR_SCANLINE = 0x0D0E16; // faint horizontal lines
const COLOR_SCAN_HOT = 0x22253A; // scanlines during a glitch flicker
const COLOR_AOD_TIME = 0x1FA9BD; // always-on time: a dimmer cyan
const COLOR_AOD_TEXT = 0x4A5263; // always-on battery text: very dim grey
const COLOR_AOD_BED  = 0x2F7F8E; // always-on bedtime countdown: dim cyan

// ---------------------------------------------------------------------------
// LAYOUT — positions in pixels on the 416 x 416 screen.
// ---------------------------------------------------------------------------
// DAY RING: a glowing neon 24-hour dial around the edge. One full circle is one
// whole day: NOON at the top, MIDNIGHT at the bottom, 6 AM on the left, 6 PM on the
// right (like the sun's path). Your night (bedtime -> wake-up) is a fixed block of dim
// indigo bars. Your waking hours use the neon colours: teal after waking -> electric
// blue -> magenta toward bedtime. The white "needle" is the current time; waking time
// already behind it goes dim, so the lit stretch from the needle to bedtime is exactly
// the time you have left. Every hour has a slightly longer bar; 12/6/12/6 are longer still.
// Wake and bed times come from the sleep schedule set in Garmin Connect.
const RING_BARS        = 120;  // one bar every 3 degrees = 12 minutes of the day
const RING_BAR_SEC     = 720;  // seconds of the day each bar covers
const RING_BAR_OUT     = 203;  // outer end of every bar (distance from centre)
const RING_BAR_IN      = 192;  // inner end of a normal bar
const RING_HOUR_IN     = 186;  // inner end of an hour-mark bar
const RING_QUARTER_IN  = 181;  // inner end of the noon / 6 PM / midnight / 6 AM bars
const RING_BAR_SLANT   = 1.6;  // degrees each bar leans, for the slanted dashboard look
const RING_BAR_WIDTH   = 5;
const RING_GLOW_WIDTH  = 11;   // halo drawn behind each lit bar
const RING_GLOW_DIM    = 0.72; // how much darker the halo is than its bar (0 = same, 1 = black)
const RING_RIM_RADIUS  = 206;
const RING_NEEDLE_IN   = 178;  // the needle reaches a little further in than the bars
const COLOR_RING_START = 0x19F5C2; // teal
const COLOR_RING_MID   = 0x2B8CFF; // electric blue
const COLOR_RING_END   = 0xFF2BD6; // magenta
const COLOR_RING_RIM   = 0x0F3554; // dim blue edge glow
const COLOR_NIGHT      = 0x1B2150; // your sleep window: dim indigo
const COLOR_NEEDLE     = 0xF2F7FF; // white-hot needle
const COLOR_NEEDLE_GLOW = 0x7A1466; // pink halo around the needle
const Y_DATE       = 92;
const Y_TIME       = 172;  // centre of the big time
const GLITCH_SHIFT = 3;    // how far the magenta/teal copies sit from the real time
const Y_HEART      = 247;  // the flat part of the heart line
const Y_PWR        = 62;   // battery reading, between the top of the dial and the date
const LOW_BATTERY  = 20;   // below this %, the battery number turns magenta
const Y_BED_LABEL  = 278;  // small "BED IN" label
const Y_BED_VALUE  = 307;  // big "6H 40M" readout
const BED_BRACKET_GAP = 16; // space between the readout and its angled brackets

// Day dial schedule. Used only if no sleep schedule is set in Garmin Connect.
const DEFAULT_WAKE_SEC = 7 * 3600;   // 07:00
const DEFAULT_BED_SEC  = 23 * 3600;  // 23:00
const PAST_BED_WINDOW  = 3 * 3600;   // after bedtime, show "PAST BED +..." for 3 hours, then "WAKE 07:00"
const BED_SOON_SEC     = 2 * 3600;   // the bedtime readout turns magenta in the last 2 hours
const SCANLINE_GAP = 4;
const SKYLINE_TOP  = 336;  // highest rooftop; keeps the city below the bedtime readout
const SKYLINE_SPLIT = 2;    // magenta outline sits this many pixels right of the cyan one

// Font sizes are baked into the font files themselves; see tools/make_fonts.py.

// Always-on mode
const Y_AOD_TIME     = 196;
const Y_AOD_BED      = 238;  // "BED 6H40" under the time
const Y_AOD_PWR      = 260;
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

// Day dial "speedometer" sweep, played with the glitch on wrist raise:
// the dial races up to full, then falls back to the time you really have left.
const RING_UP_FRAMES   = 9;   // 9 x 80 ms = 0.7 s up
const RING_DOWN_FRAMES = 12;  // 12 x 80 ms = 1.0 s back down

// LIVE HEART LINE: for a few seconds after a wrist raise the heart line becomes a
// scrolling heart-monitor trace that beats at your real heart rate, then goes still.
const HEART_ANIM_MS    = 10000; // how long the live trace runs after a wrist raise
const HEART_FRAME_MS   = 125;   // redraw every 125 ms (8 a second) once the glitch is over
const HEART_SPEED      = 120;   // how fast the trace scrolls, pixels per second
const HEART_MIN_GAP    = 70;    // closest two beats may sit (fast heart rates scroll faster instead)
const HEART_HALF_WIDTH = 150;   // the line runs 150 px either side of centre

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
    private var _fontBed     as Graphics.FontType = Graphics.FONT_NUMBER_MILD; // big bedtime readout

    // True while the wrist is down and the watch is in always-on (low power) mode.
    private var _sleeping as Boolean = false;

    // Glitch state: how many frames are left, out of how many, and the burst timer.
    private var _glitchLeft  as Number = 0;
    private var _glitchTotal as Number = 1;
    private var _glitchStartedAt as Number = 0;
    private var _glitchTimer as Timer.Timer? = null;   // also drives the live heart line
    private var _heartUntil as Number = 0;             // live heart line runs until this time (ms)

    // Latest readings. Refreshed at most about once a second, so the fast glitch
    // redraws don't keep asking the watch for data.
    private var _lastRead as Number = -100000;
    private var _bpm as Number? = null;
    private var _battery as Float? = null;

    // Day dial state, worked out in refreshReadings().
    private var _dayState as Number = 0;      // 0 = awake, 1 = just past bedtime, 2 = night
    private var _dayLeft as Float = 0.0;      // fraction of the waking day still left (0..1)
    private var _secLeft as Number = 0;       // seconds until bedtime (awake)
    private var _secPast as Number = 0;       // seconds since bedtime (just past bedtime)
    private var _wakeSec as Number = DEFAULT_WAKE_SEC;
    private var _dayLen as Number = 0;        // length of the waking day, in seconds
    private var _bedSec as Number = DEFAULT_BED_SEC;
    private var _nowSec as Number = 0;         // current time of day, in seconds

    // Each ring bar's end points and colour, worked out once (saves maths on every redraw).
    private var _barPts as Array<Array<Number>> = [];  // [innerX, innerY, outerX, outerY] from centre
    private var _barTime as Array<Number> = [];   // the time of day (seconds) at the middle of each bar
    private var _barAwake as Array<Boolean> = []; // true if that bar falls in your waking hours
    private var _barColor as Array<Number> = [];  // neon colour for waking bars (set by recolourDay)
    private var _barGlow as Array<Number> = [];   // the darker halo colour for each bar
    private var _needlePts as Array<Array<Number>> = []; // needle end points for each slot
    private var _hourPts as Array<Array<Number>> = [];   // inner end of the longer hour-mark bars

    function initialize() {
        WatchFace.initialize();
        Math.srand(System.getTimer());
        // Bar i sits in its 3-degree slot, counting clockwise from 12 o'clock (noon).
        // The inner end is the "back" of the bar; the outer end leans ahead (the slant).
        for (var i = 0; i < RING_BARS; i++) {
            var inner = RING_BAR_IN;
            var deg = 90.0 - (i + 0.5) * 360.0 / RING_BARS;
            var aIn = Math.toRadians(deg);
            var aOut = Math.toRadians(deg - RING_BAR_SLANT);
            _barPts.add([(inner * Math.cos(aIn)).toNumber(), -(inner * Math.sin(aIn)).toNumber(),
                         (RING_BAR_OUT * Math.cos(aOut)).toNumber(), -(RING_BAR_OUT * Math.sin(aOut)).toNumber()]);
            _barTime.add(wrapDay(12 * 3600 + i * RING_BAR_SEC + RING_BAR_SEC / 2));
            _barAwake.add(false);
            _barColor.add(COLOR_TRACK);
            _barGlow.add(COLOR_TRACK);
            _needlePts.add([(RING_NEEDLE_IN * Math.cos(aIn)).toNumber(), -(RING_NEEDLE_IN * Math.sin(aIn)).toNumber(),
                            (RING_BAR_OUT * Math.cos(aOut)).toNumber(), -(RING_BAR_OUT * Math.sin(aOut)).toNumber()]);
            // Every 5th bar starts on the hour; every 30th is noon, 6 PM, midnight or 6 AM.
            var markIn = (i % 30 == 0) ? RING_QUARTER_IN : RING_HOUR_IN;
            _hourPts.add([(markIn * Math.cos(aIn)).toNumber(), -(markIn * Math.sin(aIn)).toNumber()]);
        }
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
        _fontBed     = WatchUi.loadResource(Rez.Fonts.NeonMid) as Graphics.FontType;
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
        _heartUntil = _glitchStartedAt + HEART_ANIM_MS;
        _lastRead = -100000; // read heart rate etc. straight away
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
    // Each timer tick: advance the glitch; once it's over, keep redrawing a little
    // slower for the live heart line; stop completely after HEART_ANIM_MS.
    function onGlitchTick() as Void {
        if (_glitchLeft > 0) {
            _glitchLeft -= 1;
            if (_glitchLeft == 0 && _glitchTimer != null) {
                _glitchTimer.stop();
                if (System.getTimer() < _heartUntil) {
                    _glitchTimer.start(method(:onGlitchTick), HEART_FRAME_MS, true);
                }
            }
        } else if (System.getTimer() >= _heartUntil) {
            stopGlitch();
        }
        WatchUi.requestUpdate();
    }

    function stopGlitch() as Void {
        _glitchLeft = 0;
        _heartUntil = 0;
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
        refreshReadings();

        drawDayDial(dc, cx, cy, ringFraction());
        drawBattery(dc, cx);
        drawDate(dc, cx);
        drawTime(dc, cx, g);
        drawHeartLine(dc, cx);
        drawBedReadout(dc, cx);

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

        // Bedtime countdown, small and dim: "BED 6H40", "BED +0H25" or "WAKE 04:00".
        refreshDay();
        var bed;
        if (_dayState == 0) {
            bed = "BED " + compactHM(_secLeft);
        } else if (_dayState == 1) {
            bed = "BED +" + compactHM(_secPast);
        } else {
            bed = "WAKE " + wakeString();
        }
        dc.setColor(COLOR_AOD_BED, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx + dx, Y_AOD_BED + dy, _fontSmall, bed, just);

        var battery = System.getSystemStats().battery;
        dc.setColor(COLOR_AOD_TEXT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx + dx, Y_AOD_PWR + dy, _fontSmall,
            "PWR " + ((battery == null) ? "--" : orDashes(battery) + "%"), just);
    }

    // "HH:MM", following the watch's 12/24-hour setting.
    // "HH:MM", always 24-hour.
    function timeString() as String {
        var clock = System.getClockTime();
        return clock.hour.format("%02d") + ":" + clock.min.format("%02d"); // always 24-hour
    }

    // Ask the watch for fresh readings, unless we did so less than a second ago.
    // Any of these can come back null; the drawing code shows "--" for those.
    function refreshReadings() as Void {
        var now = System.getTimer();
        if (now - _lastRead < 900) {
            return;
        }
        _lastRead = now;
        refreshDay();
        _bpm = readHeartRate();
        _battery = System.getSystemStats().battery;
    }

    // Current heart rate: the live reading, or the latest one in the watch's
    // heart-rate history. Null if neither exists (e.g. watch off the wrist).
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

    // Work out where we are in the waking day, using the sleep schedule from
    // Garmin Connect (or 07:00-23:00 if none is set). Handles bedtimes after midnight.
    function refreshDay() as Void {
        var wake = DEFAULT_WAKE_SEC;
        var bed = DEFAULT_BED_SEC;
        var profile = UserProfile.getProfile();
        if (profile != null) {
            if ((profile has :wakeTime) && profile.wakeTime != null) {
                wake = profile.wakeTime.value();
            }
            if ((profile has :sleepTime) && profile.sleepTime != null) {
                bed = profile.sleepTime.value();
            }
            // Per-day schedules (e.g. a later weekend wake-up): use the actual next
            // bedtime, and overnight the actual next wake-up, when the watch has them.
            var nextBed = (profile has :upcomingSleepTime) ? profile.upcomingSleepTime : null;
            var nextWake = (profile has :upcomingWakeTime) ? profile.upcomingWakeTime : null;
            if (nextBed != null) {
                bed = secondsOfDay(nextBed);
            }
            if (nextWake != null && nextBed != null && nextWake.compare(nextBed) < 0) {
                wake = secondsOfDay(nextWake); // it's night: the next thing coming is wake-up
            }
        }
        var clock = System.getClockTime();
        var now = clock.hour * 3600 + clock.min * 60 + clock.sec;

        var dayLen = wrapDay(bed - wake);       // waking hours, e.g. 16 h
        if (dayLen == 0) {
            dayLen = 86400;
        }
        var sinceWake = wrapDay(now - wake);    // how long since you woke up
        _nowSec = now;
        if (dayLen != _dayLen || wake != _wakeSec || bed != _bedSec) {
            _dayLen = dayLen;
            _wakeSec = wake;
            _bedSec = bed;
            recolourDay();
        }

        if (sinceWake < dayLen) {
            _dayState = 0;
            _secLeft = dayLen - sinceWake;
            _dayLeft = _secLeft.toFloat() / dayLen;
        } else {
            _secPast = sinceWake - dayLen;
            _dayState = (_secPast < PAST_BED_WINDOW) ? 1 : 2;
            _dayLeft = 0.0;
        }
    }

    // Mark which bars are waking hours and give each one its neon colour, by how far
    // through your waking day it falls. Only reruns when the schedule changes.
    function recolourDay() as Void {
        for (var i = 0; i < RING_BARS; i++) {
            var into = wrapDay(_barTime[i] - _wakeSec);
            var awake = into < _dayLen;
            _barAwake[i] = awake;
            if (awake) {
                var t = into.toFloat() / _dayLen;
                var color = (t < 0.5) ? blend(COLOR_RING_START, COLOR_RING_MID, t * 2.0)
                                      : blend(COLOR_RING_MID, COLOR_RING_END, (t - 0.5) * 2.0);
                _barColor[i] = color;
                _barGlow[i] = blend(color, 0x000000, RING_GLOW_DIM);
            }
        }
    }

    // Which bar a time of day (seconds since midnight) falls on.
    function barForTime(sec as Number) as Number {
        return wrapDay(sec - 12 * 3600) / RING_BAR_SEC;
    }

    // A moment in time -> seconds since that day's midnight.
    function secondsOfDay(m as Time.Moment) as Number {
        var i = Gregorian.info(m, Time.FORMAT_SHORT);
        return (i.hour as Number) * 3600 + (i.min as Number) * 60 + (i.sec as Number);
    }

    // Keep a number of seconds inside one day (0 to 86399), wrapping round midnight.
    function wrapDay(sec as Number) as Number {
        return ((sec % 86400) + 86400) % 86400;
    }

    // How much of the dial should look lit right now (0.0 to 1.0).
    // Normally that's the fraction of the waking day still left. Just after a wrist
    // raise it plays the speedometer sweep: up to full, then back down to the real value.
    function ringFraction() as Float {
        var actual = _dayLeft;
        if (GLITCH_MODE != GLITCH_BURST || _glitchLeft <= 0) {
            return actual;
        }
        var f = _glitchTotal - _glitchLeft;
        if (f <= RING_UP_FRAMES) {
            // Racing up: fast at first, easing as it reaches the top.
            var t = f.toFloat() / RING_UP_FRAMES;
            return 1.0 - (1.0 - t) * (1.0 - t) * (1.0 - t);
        }
        if (f <= RING_UP_FRAMES + RING_DOWN_FRAMES) {
            // Falling back: smooth start and smooth landing on the real value.
            var t = (f - RING_UP_FRAMES).toFloat() / RING_DOWN_FRAMES;
            var e = (t < 0.5) ? 4.0 * t * t * t : 1.0 - Math.pow(-2.0 * t + 2.0, 3) / 2.0;
            return 1.0 + (actual - 1.0) * e;
        }
        return actual;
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
        // Neon roofline: a magenta copy nudged right, then cyan on top (the same
        // split-colour look as the time). Drawn after the fill so it sits on the edge.
        var roofCount = roofs.size();
        roofs.add([w, h]);
        roofs.add([0, h]);
        dc.setColor(COLOR_SKYLINE, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(roofs);
        dc.setPenWidth(2);
        dc.setColor(COLOR_MAGENTA, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < roofCount - 1; i++) {
            dc.drawLine(roofs[i][0] + SKYLINE_SPLIT, roofs[i][1], roofs[i + 1][0] + SKYLINE_SPLIT, roofs[i + 1][1]);
        }
        dc.setColor(COLOR_CYAN, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < roofCount - 1; i++) {
            dc.drawLine(roofs[i][0], roofs[i][1], roofs[i + 1][0], roofs[i + 1][1]);
        }
        dc.setPenWidth(1);
    }

    // Mix two colours: t = 0 gives a, t = 1 gives b.
    function blend(a as Number, b as Number, t as Float) as Number {
        var r = ((a >> 16) & 0xFF) + ((((b >> 16) & 0xFF) - ((a >> 16) & 0xFF)) * t).toNumber();
        var g = ((a >> 8) & 0xFF) + ((((b >> 8) & 0xFF) - ((a >> 8) & 0xFF)) * t).toNumber();
        var bl = (a & 0xFF) + (((b & 0xFF) - (a & 0xFF)) * t).toNumber();
        return (r << 16) | (g << 8) | bl;
    }

    // The 24-hour day ring. "left" is the fraction of the waking day remaining (it
    // animates during the wrist-raise sweep). A waking bar is lit if it falls between
    // "now" and bedtime. Order: rim, halos, bars, hour marks, then the needle on top.
    function drawDayDial(dc as Graphics.Dc, cx as Number, cy as Number, left as Float) as Void {
        var secLeft = (left * _dayLen).toNumber();
        // The needle sits at "bedtime minus time left"; overnight it just shows the clock.
        var needleTime = (secLeft > 0) ? wrapDay(_bedSec - secLeft) : _nowSec;
        var needle = barForTime(needleTime);

        // Thin glowing rim at the very edge.
        dc.setPenWidth(2);
        dc.setColor(COLOR_RING_RIM, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy, RING_RIM_RADIUS);

        // Work out each bar's colour once for this frame.
        var colors = new [RING_BARS];
        var lit = new [RING_BARS];
        for (var i = 0; i < RING_BARS; i++) {
            var on = _barAwake[i] && secLeft > 0 && wrapDay(_bedSec - _barTime[i]) <= secLeft;
            lit[i] = on;
            colors[i] = on ? _barColor[i] : (_barAwake[i] ? COLOR_TRACK : COLOR_NIGHT);
        }

        // Neon halos behind the lit bars.
        dc.setPenWidth(RING_GLOW_WIDTH);
        for (var i = 0; i < RING_BARS; i++) {
            if (lit[i]) {
                var b = _barPts[i];
                dc.setColor(_barGlow[i], Graphics.COLOR_TRANSPARENT);
                dc.drawLine(cx + b[0], cy + b[1], cx + b[2], cy + b[3]);
            }
        }

        // The bars, then the hour marks (every 5th bar reaches further in).
        dc.setPenWidth(RING_BAR_WIDTH);
        for (var i = 0; i < RING_BARS; i++) {
            var b = _barPts[i];
            dc.setColor(colors[i] as Number, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(cx + b[0], cy + b[1], cx + b[2], cy + b[3]);
            if (i % 5 == 0) {
                var h = _hourPts[i];
                dc.drawLine(cx + h[0], cy + h[1], cx + b[0], cy + b[1]);
            }
        }

        // The needle ("now"): a pink glow with a white-hot bar on top.
        var n = _needlePts[needle];
        dc.setPenWidth(RING_GLOW_WIDTH);
        dc.setColor(COLOR_NEEDLE_GLOW, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(cx + n[0], cy + n[1], cx + n[2], cy + n[3]);
        dc.setPenWidth(RING_BAR_WIDTH - 1);
        dc.setColor(COLOR_NEEDLE, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(cx + n[0], cy + n[1], cx + n[2], cy + n[3]);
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

    // A thin terminal-style heart line. Normally still, with one beat in the middle.
    // For HEART_ANIM_MS after a wrist raise (if a heart rate is available) it becomes a
    // scrolling monitor trace with beats spaced to match your real heart rate.
    function drawHeartLine(dc as Graphics.Dc, cx as Number) as Void {
        var y = Y_HEART;
        // One heartbeat, as (x, y) offsets: small bump, sharp spike, small bump.
        var beat = [[-26, 0], [-20, -4], [-14, 0], [-8, 10], [0, -25], [8, 18], [14, 0], [24, -6], [34, 0]];
        var left = cx - HEART_HALF_WIDTH;
        var right = cx + HEART_HALF_WIDTH;
        dc.setPenWidth(2);
        dc.setColor(COLOR_CYAN, Graphics.COLOR_TRANSPARENT);

        var now = System.getTimer();
        var bpm = _bpm;
        if (_sleeping || bpm == null || bpm <= 0 || now >= _heartUntil) {
            // Still: flat line with a single beat in the middle.
            dc.drawLine(left, y, cx - 26, y);
            drawBeat(dc, cx, y, beat);
            dc.drawLine(cx + 34, y, right, y);
            dc.setPenWidth(1);
            return;
        }

        // Live: beats one heartbeat apart, scrolling left.
        var speed = HEART_SPEED;
        var gap = HEART_SPEED * 60 / bpm;      // pixels between beats at this heart rate
        if (gap < HEART_MIN_GAP) {
            gap = HEART_MIN_GAP;
            speed = HEART_MIN_GAP * bpm / 60;   // fast heart: scroll faster instead
        }
        var shift = ((now - _glitchStartedAt) * speed / 1000) % gap;
        dc.setClip(left, y - 30, right - left, 60);
        var x = left - 40 - shift;
        var lineFrom = left - 40;
        while (x < right + 40) {
            dc.drawLine(lineFrom, y, x - 26, y);
            drawBeat(dc, x, y, beat);
            lineFrom = x + 34;
            x += gap;
        }
        dc.drawLine(lineFrom, y, right + 40, y);
        dc.clearClip();
        dc.setPenWidth(1);
    }

    function drawBeat(dc as Graphics.Dc, x as Number, y as Number, beat as Array<Array<Number>>) as Void {
        for (var i = 0; i < beat.size() - 1; i++) {
            dc.drawLine(x + beat[i][0], y + beat[i][1], x + beat[i + 1][0], y + beat[i + 1][1]);
        }
    }

    // "PWR 82%": magenta label, light number; the number turns magenta when low.
    function drawBattery(dc as Graphics.Dc, cx as Number) as Void {
        var label = "PWR ";
        var value = (_battery == null) ? "--" : orDashes(_battery) + "%";
        var low = _battery != null && _battery < LOW_BATTERY;
        var lw = dc.getTextWidthInPixels(label, _fontSmall);
        var x = cx - (lw + dc.getTextWidthInPixels(value, _fontSmall)) / 2;
        var just = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(COLOR_MAGENTA, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, Y_PWR, _fontSmall, label, just);
        dc.setColor(low ? COLOR_MAGENTA : COLOR_BODY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + lw, Y_PWR, _fontSmall, value, just);
    }

    // The bedtime readout: the main number on the lower half of the face.
    // A small spaced-out label, then a big neon value framed by angled brackets.
    //   awake          BED IN    / 6H 40M   (cyan; magenta in the last 2 hours)
    //   past bedtime   PAST BED  / +0H 25M  (magenta)
    //   night          WAKE AT   / 04:00    (dim)
    function drawBedReadout(dc as Graphics.Dc, cx as Number) as Void {
        var label;
        var value;
        var color = COLOR_CYAN;
        if (_dayState == 0) {
            label = "BED IN";
            value = hoursMinutes(_secLeft);
            if (_secLeft < BED_SOON_SEC) {
                color = COLOR_MAGENTA;
            }
        } else if (_dayState == 1) {
            label = "PAST BED";
            value = "+" + hoursMinutes(_secPast);
            color = COLOR_MAGENTA;
        } else {
            label = "WAKE AT";
            value = wakeString();
            color = COLOR_MUTED;
        }

        drawSpacedText(dc, cx, Y_BED_LABEL, _fontSmall, label, 3, (color == COLOR_MUTED) ? COLOR_MUTED : COLOR_MAGENTA);

        var just = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, Y_BED_VALUE, _fontBed, value, just);

        // Angled brackets either side, like a HUD readout: < 6H 40M >
        var half = dc.getTextWidthInPixels(value, _fontBed) / 2 + BED_BRACKET_GAP;
        dc.setPenWidth(3);
        for (var side = -1; side <= 1; side += 2) {
            var x = cx + side * half;
            dc.drawLine(x, Y_BED_VALUE - 16, x + side * 8, Y_BED_VALUE);
            dc.drawLine(x + side * 8, Y_BED_VALUE, x, Y_BED_VALUE + 16);
        }
        dc.setPenWidth(1);
    }

    // 24000 seconds -> "6H40" (the short always-on form)
    function compactHM(sec as Number) as String {
        return (sec / 3600).toString() + "H" + ((sec % 3600) / 60).format("%02d");
    }

    // Wake-up time as 24-hour "HH:MM".
    function wakeString() as String {
        return (_wakeSec / 3600).format("%02d") + ":" + ((_wakeSec % 3600) / 60).format("%02d");
    }

    // 24000 seconds -> "6H 40M"
    function hoursMinutes(sec as Number) as String {
        return (sec / 3600).toString() + "H " + ((sec % 3600) / 60).format("%02d") + "M";
    }
}

