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
//   scanlines -> rooftop city + runner -> day ring -> battery -> date -> time -> bedtime
//   readout -> seconds dot
//
// Extras: four colour themes (THEMES below), a new city skyline every day, a night
// mode after bedtime (lit windows, moon, runner sitting on a roof) and a 10K neon
// sign + victory jumps once you reach 10,000 steps.
import Toybox.ActivityMonitor;
import Toybox.Application;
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
const COLOR_BODY     = 0xC9D3E6; // normal text
const COLOR_MUTED    = 0x8A93A6; // quiet text
const COLOR_SCANLINE = 0x0D0E16; // faint horizontal lines
const COLOR_SCAN_HOT = 0x22253A; // scanlines during a glitch flicker
const COLOR_AOD_TEXT = 0x4A5263; // always-on battery text: very dim grey
const COLOR_MOON     = 0xDDE3F5; // night-mode moon
const COLOR_LAMP     = 0xFFB347; // warm amber, one of the lit-window colours at night

// COLOUR THEMES. Picked in Customize on the watch, or in the Connect IQ app.
// Each row: primary neon (time, runner), accent neon (labels, warnings), glitch copy,
// day ring start / middle / end, city silhouette, unlit ring bars, always-on time,
// always-on bedtime, runner's far limbs, needle halo, dark windows, ring edge,
// night block on the ring, and the city colours at 6k and 8k steps.
const THEME_PRI = 0;  const THEME_ACC = 1;  const THEME_TEAL = 2;
const THEME_RING_START = 3;  const THEME_RING_MID = 4;  const THEME_RING_END = 5;
const THEME_SKY = 6;  const THEME_TRACK = 7;  const THEME_AOD_TIME = 8;  const THEME_AOD_BED = 9;
const THEME_FAR = 10; const THEME_NEEDLE_GLOW = 11; const THEME_WIN_OFF = 12; const THEME_RIM = 13;
const THEME_NIGHT = 14; const THEME_STOP_6K = 15; const THEME_STOP_8K = 16;
const THEMES = [
    // 0 Cyan / Magenta (the original look)
    [0x22E6FF, 0xFF2BD6, 0x00B3A6, 0x19F5C2, 0x2B8CFF, 0xFF2BD6, 0x2A0F33, 0x2A1030,
     0x1FA9BD, 0x2F7F8E, 0x157C8C, 0x7A1466, 0x1A0B22, 0x0F3554, 0x1B2150, 0xD13CFF, 0x2B8CFF],
    // 1 Acid Green / Orange
    [0x7CFF3A, 0xFF7A1A, 0x00C27A, 0x3AFFB0, 0xC8FF2B, 0xFF7A1A, 0x2B1A0A, 0x2B1A0C,
     0x5BBF2C, 0x4A8A2A, 0x3C7F1E, 0x7A3410, 0x1C1208, 0x1E3A12, 0x1E2A14, 0xFFB21A, 0xC8FF2B],
    // 2 Gold / Purple
    [0xFFC83D, 0xA43DFF, 0xFF8A3D, 0xFFE27A, 0xFF9F3D, 0xA43DFF, 0x1E0F33, 0x221034,
     0xB8902C, 0x8A6E2A, 0x8C6A1E, 0x4E1F7A, 0x150B22, 0x2A1A45, 0x1C1640, 0xD05BC8, 0xFF9F3D],
    // 3 Blood Red / White
    [0xF2F4FF, 0xFF1F3D, 0xFF6B7F, 0xFFFFFF, 0xFF8A99, 0xFF1F3D, 0x2A0A10, 0x2A0C12,
     0xA8AAB8, 0x8A3A44, 0x8A8C99, 0x7A0F1F, 0x1C080C, 0x3A1018, 0x24182A, 0xFF5C70, 0xFFB3BC]
];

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
const COLOR_NEEDLE     = 0xF2F7FF; // white-hot needle (ring colours come from THEMES)
const Y_DATE       = 100;
const Y_TIME       = 181;  // centre of the big time
const GLITCH_SHIFT = 3;    // how far the magenta/teal copies sit from the real time
const CITY_BASE    = 416;  // buildings rise from the very bottom edge; the dial overlaps their bases
const Y_PWR        = 68;   // battery reading, between the top of the dial and the date
const LOW_BATTERY  = 20;   // below this %, the battery number turns magenta
const Y_BED_LABEL  = 254;  // small "BED IN" label, under the time
const Y_BED_VALUE  = 282;  // "6H 40M" readout
const BED_BRACKET_GAP = 13; // space between the readout and its angled brackets

// Day dial schedule fallback, if the face's own settings can't be read.
const DEFAULT_WAKE_SEC = 4 * 3600;   // 04:00
const DEFAULT_BED_SEC  = 21 * 3600;  // 21:00
const PAST_BED_WINDOW  = 3 * 3600;   // after bedtime, show "PAST BED +..." for 3 hours, then "WAKE 07:00"
const BED_SOON_SEC     = 2 * 3600;   // the bedtime readout turns magenta in the last 2 hours
const SCANLINE_GAP = 4;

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

// ROOFTOP RUNNER: a row of 10 buildings rising from the bottom edge, one per 1,000 steps (10,000 in all).
// The runner stands on the roof of the building for today's step count; after a wrist
// raise he hops roof to roof from the first building to his spot. Buildings he has
// already passed light up. Each dash has its own neon colour: hot magenta up
// to 6k (not enough), magenta-violet 6-8k, violet-electric blue 8-10k (tolerable), and
// electric blue-cyan above 10k (great) - magenta = warning, cyan = good, like the day ring. Dashes you haven't reached show a dim version of their colour; walked
// ones light up fully, the one in progress part-way. The runner stands at today's count. After a wrist raise
// he sprints in from the left to where you are, his legs keep going while the glitch
// plays, then he stands still (no extra redraws beyond the glitch's own).
const WALK_ANIM_MS    = 2400;  // he moves only while the glitch plays (2.4 s), then stands still
const WALK_IN_MS      = 1400;  // the first 1.4 s: hopping roof to roof from the left to today's building
const WALK_FRAME_MS   = 50;    // redraw every 50 ms (20 a second) once the glitch is over
const WALK_STRIDE_MS  = 50;    // time per redraw; each redraw jumps half a stride (full stride every 0.1 s)
const WALK_LEFT       = 105;   // the city starts 105 px left of centre...
const WALK_RIGHT      = 105;   // ...and ends 105 px right (the round screen is narrower down here)
const WALK_DASHES     = 10;    // buildings in the city (one per 1,000 steps: 10,000 in all)
const WALK_DASH_STEPS = 1000;  // steps per building
const CITY_GAP        = 3;     // alley between buildings, in pixels
const HOP_HEIGHT      = 6;     // how high he arcs when jumping from roof to roof
// The skyline changes every day: each day's date picks the roof heights (between
// CITY_ROOF_MIN and CITY_ROOF_MAX, screen y; smaller = taller) and shapes
// (0 flat + antenna, 1 stepped setback top, 2 slanted roof, 3 spire, 4 water tank).
const CITY_ROOF_MIN   = 334;
const CITY_ROOF_MAX   = 356;
const CITY_SHAPES     = 5;
const STEP_DIM        = 0.72;     // how much darker a not-yet-walked dash is (0 = same, 1 = black)
const STEP_GOAL       = 10000;    // at this many steps: 10K sign + victory jumps
const JUMP_HEIGHT     = 12;       // how high the victory jumps go, in pixels
const NIGHT_LEAD_SEC  = 3600;     // night scene starts 1 hour before bedtime
const NIGHT_LIT_OF_16 = 7;        // at night, about 7 in 16 windows are lit
// Moon (night mode), in the gap between the bedtime readout and the rooftops.
const MOON_DX = 80;  const MOON_Y = 314;  const MOON_R = 8;
// Seconds dot: ticks round the outer rim once a minute, only while the wrist is up.
const SECONDS_RADIUS = 205;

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
    private var _animUntil as Number = 0;              // walker keeps moving until this time (ms)

    // Latest readings. Refreshed at most about once a second, so the fast glitch
    // redraws don't keep asking the watch for data.
    private var _lastRead as Number = -100000;
    private var _steps as Number? = null;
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
    private var _dashColor as Array<Number> = [];        // each step dash's colour...
    private var _dashDim as Array<Number> = [];          // ...and its dim not-yet-walked version

    // Current colour theme (see THEMES), copied into plain variables for speed.
    private var _theme as Number = -1;
    private var _cPri as Number = 0x22E6FF;    // primary neon
    private var _cAcc as Number = 0xFF2BD6;    // accent neon
    private var _cTeal as Number = 0x00B3A6;
    private var _cSky as Number = 0x2A0F33;
    private var _cTrack as Number = 0x2A1030;
    private var _cAodTime as Number = 0x1FA9BD;
    private var _cAodBed as Number = 0x2F7F8E;
    private var _cFar as Number = 0x157C8C;
    private var _cNeedleGlow as Number = 0x7A1466;
    private var _cWinOff as Number = 0x1A0B22;
    private var _cRim as Number = 0x0F3554;
    private var _cNight as Number = 0x1B2150;
    private var _cRing as Array<Number> = [0x19F5C2, 0x2B8CFF, 0xFF2BD6];

    // Today's skyline (rebuilt when the date changes).
    private var _cityDay as Number = -1;
    private var _roofs as Array<Number> = [];
    private var _styles as Array<Number> = [];
    private var _tallest as Number = 0;        // the building that gets the 10K sign

    function initialize() {
        WatchFace.initialize();
        Math.srand(System.getTimer());
        applyTheme(0);
        makeCity(0);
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
            _barColor.add(_cTrack);
            _barGlow.add(_cTrack);
            _needlePts.add([(RING_NEEDLE_IN * Math.cos(aIn)).toNumber(), -(RING_NEEDLE_IN * Math.sin(aIn)).toNumber(),
                            (RING_BAR_OUT * Math.cos(aOut)).toNumber(), -(RING_BAR_OUT * Math.sin(aOut)).toNumber()]);
            // Every 5th bar starts on the hour; every 30th is noon, 6 PM, midnight or 6 AM.
            var markIn = (i % 30 == 0) ? RING_QUARTER_IN : RING_HOUR_IN;
            _hourPts.add([(markIn * Math.cos(aIn)).toNumber(), -(markIn * Math.sin(aIn)).toNumber()]);
        }
    }

    // Work out each step dash's colour from the theme's colour stops (blending between the
    // 2,000-step marks, using the middle of the dash).
    function makeDashColors() as Void {
        // Colour of the city at each 2,000-step mark: 0, 2k, 4k, 6k, 8k, 10k.
        var t = (THEMES as Array<Array<Number>>)[_theme];
        var stops = [_cAcc, _cAcc, _cAcc, t[THEME_STOP_6K], t[THEME_STOP_8K], _cPri];
        _dashColor = [];
        _dashDim = [];
        for (var i = 0; i < WALK_DASHES; i++) {
            var k = (i + 0.5) * WALK_DASH_STEPS / 2000.0;   // position in "2k" units
            var lo = k.toNumber();
            if (lo >= stops.size() - 1) {
                lo = stops.size() - 2;
            }
            var c = blend(stops[lo], stops[lo + 1], k - lo);
            _dashColor.add(c);
            _dashDim.add(blend(c, 0x000000, STEP_DIM));
        }
    }

    // Switch to colour theme n (0-3): copy its colours and recolour the ring and city.
    function applyTheme(n as Number) as Void {
        var themes = THEMES as Array<Array<Number>>;
        if (n < 0 || n >= themes.size()) {
            n = 0;
        }
        if (n == _theme) {
            return;
        }
        _theme = n;
        var t = themes[n];
        _cPri = t[THEME_PRI];        _cAcc = t[THEME_ACC];          _cTeal = t[THEME_TEAL];
        _cSky = t[THEME_SKY];        _cTrack = t[THEME_TRACK];
        _cAodTime = t[THEME_AOD_TIME]; _cAodBed = t[THEME_AOD_BED];
        _cFar = t[THEME_FAR];        _cNeedleGlow = t[THEME_NEEDLE_GLOW];
        _cWinOff = t[THEME_WIN_OFF]; _cRim = t[THEME_RIM];          _cNight = t[THEME_NIGHT];
        _cRing = [t[THEME_RING_START], t[THEME_RING_MID], t[THEME_RING_END]];
        makeDashColors();
        if (_dayLen > 0) {
            recolourDay();
        }
    }

    // A little repeatable "random" number generator, so the same date always gives
    // the same skyline. Returns the next seed; use (seed >> 8) % n for a number below n.
    function nextSeed(seed as Number) as Number {
        return (seed * 1103515245 + 12345) & 0x7FFFFFFF;
    }

    // Build the skyline for the day "dayKey": roof heights and shapes, never the same
    // shape twice in a row. Also remembers the tallest building for the 10K sign.
    function makeCity(dayKey as Number) as Void {
        _cityDay = dayKey;
        _roofs = [];
        _styles = [];
        var seed = dayKey * 7919 + 17;
        var span = CITY_ROOF_MAX - CITY_ROOF_MIN + 1;
        var last = -1;
        for (var i = 0; i < WALK_DASHES; i++) {
            seed = nextSeed(seed);
            _roofs.add(CITY_ROOF_MIN + (seed >> 8) % span);
            seed = nextSeed(seed);
            var style = (seed >> 8) % CITY_SHAPES;
            if (style == last) {
                style = (style + 1) % CITY_SHAPES;
            }
            _styles.add(style);
            last = style;
        }
        // The 10K sign goes on the tallest building, away from the screen edges.
        _tallest = 2;
        for (var i = 2; i < WALK_DASHES - 2; i++) {
            if (_roofs[i] < _roofs[_tallest]) {
                _tallest = i;
            }
        }
        _roofs[_tallest] = CITY_ROOF_MIN;   // make it clearly the tallest
    }

    // Today's date as one number (changes at midnight), for the daily skyline.
    function todayKey() as Number {
        var d = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        return (d.year as Number) * 400 + (d.month as Number) * 32 + (d.day as Number);
    }

    // The face has just appeared (e.g. coming back from another screen).
    // No glitch here: the face can be shown while the watch is in low-power mode, and
    // starting a timer then is not allowed (it crashed the face and showed the IQ logo).
    // The glitch plays on wrist raise instead (onExitSleep), which is always high power.
    function onShow() as Void {
        WatchUi.requestUpdate();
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
        if (GLITCH_MODE == GLITCH_OFF || _sleeping) {
            return;   // timers are only allowed in high-power mode
        }
        _glitchStartedAt = System.getTimer();
        _animUntil = _glitchStartedAt + WALK_ANIM_MS;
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
    // slower for the step walker; stop completely after WALK_ANIM_MS.
    function onGlitchTick() as Void {
        if (_glitchLeft > 0) {
            _glitchLeft -= 1;
            if (_glitchLeft == 0 && _glitchTimer != null) {
                _glitchTimer.stop();
                if (!_sleeping && System.getTimer() < _animUntil) {
                    _glitchTimer.start(method(:onGlitchTick), WALK_FRAME_MS, true);
                }
            }
        } else if (System.getTimer() >= _animUntil) {
            stopGlitch();
        }
        WatchUi.requestUpdate();
    }

    function stopGlitch() as Void {
        _glitchLeft = 0;
        _animUntil = 0;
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
        refreshReadings();

        drawWalker(dc, cx);                     // city first: the dial overlaps the building bases
        drawDayDial(dc, cx, cy, ringFraction());
        drawBattery(dc, cx);
        drawDate(dc, cx);
        drawTime(dc, cx, g);
        drawBedReadout(dc, cx);
        drawSecondsDot(dc, cx, cy);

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

        refreshTheme();
        dc.setColor(_cAodTime, Graphics.COLOR_TRANSPARENT);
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
        dc.setColor(_cAodBed, Graphics.COLOR_TRANSPARENT);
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
        refreshTheme();
        var key = todayKey();
        if (key != _cityDay) {
            makeCity(key);
        }
        refreshDay();
        _steps = null;
        var activity = ActivityMonitor.getInfo();
        if (activity != null) {
            _steps = activity.steps;
        }
        _battery = System.getSystemStats().battery;
    }

    // Pick up a colour theme change made in Customize or the Connect IQ app.
    function refreshTheme() as Void {
        var t = 0;
        try {
            var v = Application.Properties.getValue("Theme");
            if (v instanceof Number) { t = v; }
        } catch (e) {
            // Settings unavailable: keep theme 0.
        }
        applyTheme(t);
    }

    // Work out where we are in the waking day, using the sleep schedule from
    // Garmin Connect (or 07:00-23:00 if none is set). Handles bedtimes after midnight.
    function refreshDay() as Void {
        var wake = DEFAULT_WAKE_SEC;
        var bed = DEFAULT_BED_SEC;

        // DAYBURN's own bedtime / wake-up settings (default 21:00 and 04:00). On watches like
        // the Forerunner 265 the profile sleep times watch faces can read don't follow the
        // sleep schedule, so these settings are used unless "use watch profile" is switched on.
        var useProfile = false;
        try {
            var b = Application.Properties.getValue("BedTimeMin");
            var w = Application.Properties.getValue("WakeTimeMin");
            var u = Application.Properties.getValue("UseProfileTimes");
            if (b instanceof Number) { bed = b * 60; }
            if (w instanceof Number) { wake = w * 60; }
            if (u instanceof Boolean) { useProfile = u; }
        } catch (e) {
            // Settings unavailable: keep the defaults.
        }

        var profile = useProfile ? UserProfile.getProfile() : null;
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
                var color = (t < 0.5) ? blend(_cRing[0], _cRing[1], t * 2.0)
                                      : blend(_cRing[1], _cRing[2], (t - 0.5) * 2.0);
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
        dc.setColor(_cRim, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(cx, cy, RING_RIM_RADIUS);

        // Work out each bar's colour once for this frame.
        var colors = new [RING_BARS];
        var lit = new [RING_BARS];
        for (var i = 0; i < RING_BARS; i++) {
            var on = _barAwake[i] && secLeft > 0 && wrapDay(_bedSec - _barTime[i]) <= secLeft;
            lit[i] = on;
            colors[i] = on ? _barColor[i] : (_barAwake[i] ? _cTrack : _cNight);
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
        dc.setColor(_cNeedleGlow, Graphics.COLOR_TRANSPARENT);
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

        dc.setColor(_cAcc, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x - split, Y_TIME, font, text, just);
        dc.setColor(_cTeal, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + split, Y_TIME, font, text, just);
        dc.setColor(_cPri, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, Y_TIME, font, text, just);

        // Tear lines: short bright bars across the digits, placed at random.
        for (var i = 0; i < tearCount; i++) {
            var barY = Y_TIME - 40 + rnd(80);
            var barW = 40 + rnd(140);
            var barX = cx - 160 + rnd(320 - barW);
            dc.setColor((rnd(2) == 0) ? _cAcc : _cPri, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(barX, barY, barW, 2 + rnd(2));
        }
    }

    // The rooftop city and the step runner (1 building = 1,000 steps).
    //   Day:   buildings light up as you walk; after a wrist raise he hops in roof to roof.
    //   10K:   a neon "10K" sign on the tallest roof, and he does two victory jumps.
    //   Night: (from 1 hour before bedtime) every building has scattered lit windows, a moon is up,
    //          and he sits on the edge of his roof. No hopping at night.
    function drawWalker(dc as Graphics.Dc, cx as Number) as Void {
        var left = cx - WALK_LEFT;
        var right = cx + WALK_RIGHT;
        var total = WALK_DASHES * WALK_DASH_STEPS;   // 10,000
        var roofs = _roofs;
        // Night scene from NIGHT_LEAD_SEC before bedtime (20:00 with a 21:00 bedtime) until wake-up.
        var night = _dayState != 0 || _secLeft <= NIGHT_LEAD_SEC;
        var goal = _steps != null && _steps >= STEP_GOAL;

        var done = 0.0;
        if (_steps != null && _steps > 0) {
            done = _steps.toFloat() / total;
            if (done > 1.0) {
                done = 1.0;
            }
        }
        // Moving? (only in the seconds after a wrist raise, never in always-on or at night)
        var now = System.getTimer();
        var moving = !_sleeping && !night && now < _animUntil;
        var hopping = false;
        var shown = done;
        if (moving && now - _glitchStartedAt < WALK_IN_MS) {
            var t = (now - _glitchStartedAt).toFloat() / WALK_IN_MS;
            shown = done * (1.0 - (1.0 - t) * (1.0 - t)); // hop in, slowing as he arrives
            hopping = true;
        }
        var pitch = (right - left + CITY_GAP) / WALK_DASHES;   // building + alley
        var bw = pitch - CITY_GAP;                              // building width
        var x = left + ((right - left) * shown).toNumber();     // runner's spot
        var litTo = x;

        if (night) {
            drawMoon(dc, cx);
        }

        // The buildings: today's skyline with little windows. Buildings he has passed
        // glow in their quality colour with lit windows; the rest stay dim.
        for (var i = 0; i < WALK_DASHES; i++) {
            var x0 = left + i * pitch;
            var reached = litTo >= x0 + bw / 2;
            drawBuilding(dc, x0, bw, roofs[i], _styles[i],
                reached ? _dashColor[i] : _dashDim[i],
                reached ? blend(_dashColor[i], 0x000000, 0.35) : _cWinOff,
                night, goal && i == _tallest);
        }
        // Street line.
        dc.setPenWidth(1);
        dc.setColor(_cTrack, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(left - 6, CITY_BASE, right + 6, CITY_BASE);

        if (goal) {
            drawGoalSign(dc, left + _tallest * pitch + bw / 2, roofs[_tallest]);
        }

        // Which building he's on.
        var idx = ((x - left) / pitch).toNumber();
        if (idx > WALK_DASHES - 1) {
            idx = WALK_DASHES - 1;
        }
        if (night) {
            // Sitting on the right-hand edge of his roof, legs over the side.
            drawRunnerSitting(dc, left + idx * pitch + bw - 3, roofs[idx]);
            dc.setPenWidth(1);
            return;
        }

        // Where his feet are: on the roof of the building under him. While hopping in,
        // he arcs from each roof to the next, landing as he crosses the alley.
        var feetY = roofs[idx];
        var inAir = false;
        if (hopping) {
            var u = (x - left - idx * pitch).toFloat() / pitch;  // 0..1 across this building
            var nextRoof = roofs[(idx + 1 < WALK_DASHES) ? idx + 1 : idx];
            var land = (u > 0.5) ? (u - 0.5) * 2.0 : 0.0;        // second half: heading for the next roof
            feetY = roofs[idx] + ((nextRoof - roofs[idx]) * land).toNumber()
                  - (HOP_HEIGHT * Math.sin(Math.PI * u)).toNumber();
            inAir = u > 0.15 && u < 0.85;
        }

        // Frame: tucked jump pose in the air, running cycle on a roof, standing when still.
        var frame = -1;
        if (moving) {
            frame = inAir ? 1 : ((now / WALK_STRIDE_MS) * 2 % 4);
            // Goal reached: once he has arrived, two victory jumps with arms up.
            if (goal && !hopping) {
                var j = (now - _glitchStartedAt - WALK_IN_MS).toFloat() / (WALK_ANIM_MS - WALK_IN_MS);
                if (j >= 0.0 && j < 1.0) {
                    var u2 = j * 2.0 - (j * 2.0).toNumber();          // 0..1 within each jump
                    feetY -= (JUMP_HEIGHT * Math.sin(Math.PI * u2)).toNumber();
                    frame = 4;
                }
            }
        }
        drawRunner(dc, x, feetY - 1, frame);
        dc.setPenWidth(1);
    }

    // One skyline building from x0, width bw, flat roof at y "roof" down to the street.
    // style: 0 flat + antenna, 1 stepped setback, 2 slanted roof, 3 spire, 4 water tank.
    // The runner always stands at "roof", so every shape keeps a walkable top there.
    // night: scattered windows lit in warm and neon colours. bare: skip the rooftop
    // extras (this roof carries the 10K sign).
    function drawBuilding(dc as Graphics.Dc, x0 as Number, bw as Number, roof as Number,
                          style as Number, edge as Number, windows as Number,
                          night as Boolean, bare as Boolean) as Void {
        var x1 = x0 + bw;
        var xm = x0 + bw / 2;
        var b = CITY_BASE;
        var pts;
        if (style == 1) {        // stepped: lower shoulders either side of a top block
            pts = [[x0, b], [x0, roof + 6], [x0 + 3, roof + 6], [x0 + 3, roof],
                   [x1 - 3, roof], [x1 - 3, roof + 6], [x1, roof + 6], [x1, b]];
        } else if (style == 2) { // slanted roof, lower on the left
            pts = [[x0, b], [x0, roof + 4], [x1, roof], [x1, b]];
        } else {
            pts = [[x0, b], [x0, roof], [x1, roof], [x1, b]];
        }
        dc.setColor(_cSky, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(pts);

        // Windows: a grid of tiny lights. At night some are lit at random (the same
        // ones all night, so nothing flickers), in amber, primary or accent neon.
        var nightColors = [COLOR_LAMP, _cPri, _cAcc];
        dc.setColor(windows, Graphics.COLOR_TRANSPARENT);
        for (var wy = roof + 8; wy < b - 2 && wy < roof + 32; wy += 4) {
            for (var wx = x0 + 3; wx < x1 - 2; wx += 4) {
                if (night) {
                    var hsh = ((wx * 73856093) ^ (wy * 19349663) ^ (_cityDay * 83492791)) & 0x7FFFFFFF;
                    if ((hsh >> 5) % 16 >= NIGHT_LIT_OF_16) {
                        continue;
                    }
                    dc.setColor(nightColors[(hsh >> 9) % 3], Graphics.COLOR_TRANSPARENT);
                }
                dc.fillRectangle(wx, wy, 2, 1);
            }
        }

        // Glowing outline (walls and roof, not the street edge).
        dc.setPenWidth(1);
        dc.setColor(edge, Graphics.COLOR_TRANSPARENT);
        for (var k = 0; k < pts.size() - 1; k++) {
            dc.drawLine(pts[k][0], pts[k][1], pts[k + 1][0], pts[k + 1][1]);
        }
        if (bare) {
            return;
        }
        // Rooftop extras.
        if (style == 0) {        // antenna with a tip light
            dc.drawLine(x1 - 4, roof, x1 - 4, roof - 7);
            dc.fillRectangle(x1 - 5, roof - 9, 3, 2);
        } else if (style == 3) { // spire
            dc.drawLine(xm - 3, roof, xm, roof - 10);
            dc.drawLine(xm, roof - 10, xm + 3, roof);
        } else if (style == 4) { // water tank on little legs
            dc.drawRectangle(x0 + 2, roof - 6, 6, 4);
            dc.drawLine(x0 + 3, roof - 2, x0 + 3, roof);
            dc.drawLine(x0 + 7, roof - 2, x0 + 7, roof);
        }
    }

    // Night mode: a small crescent moon in the sky above the city.
    function drawMoon(dc as Graphics.Dc, cx as Number) as Void {
        var mx = cx + MOON_DX;
        dc.setColor(blend(COLOR_MOON, 0x000000, 0.8), Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(mx, MOON_Y, MOON_R + 3);                      // faint halo
        dc.setColor(COLOR_MOON, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(mx, MOON_Y, MOON_R);
        dc.setColor(COLOR_BG, Graphics.COLOR_TRANSPARENT);          // bite out the crescent
        dc.fillCircle(mx + 4, MOON_Y - 3, MOON_R);
    }

    // 10,000 steps reached: a neon "10K" sign on a pole above the tallest roof.
    function drawGoalSign(dc as Graphics.Dc, xm as Number, roof as Number) as Void {
        var w = dc.getTextWidthInPixels("10K", _fontSmall) + 8;
        var top = roof - 23;
        var h = 16;
        dc.setPenWidth(1);
        dc.setColor(_cAcc, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(xm, roof, xm, top + h);                         // pole
        dc.setColor(COLOR_BG, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(xm - w / 2, top, w, h);                    // sign board
        dc.setColor(blend(_cAcc, 0x000000, 0.5), Graphics.COLOR_TRANSPARENT);
        dc.drawRectangle(xm - w / 2 - 1, top - 1, w + 2, h + 2);    // glow
        dc.setColor(_cAcc, Graphics.COLOR_TRANSPARENT);
        dc.drawRectangle(xm - w / 2, top, w, h);                    // neon tube
        dc.setColor(_cPri, Graphics.COLOR_TRANSPARENT);
        dc.drawText(xm, top + h / 2, _fontSmall, "10K",
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Night mode: the runner sitting on the edge of a roof at (x, roof), facing right,
    // legs dangling over the side, leaning back on one hand.
    function drawRunnerSitting(dc as Graphics.Dc, x as Number, roof as Number) as Void {
        var hipY = roof - 1;
        var shX = x - 1;
        var shY = roof - 10;
        dc.setPenWidth(2);
        dc.setColor(_cFar, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(shX, shY + 1, x - 5, hipY);                     // arm propped behind
        dc.drawLine(x, hipY, x + 4, hipY - 1);                      // far leg: thigh...
        dc.drawLine(x + 4, hipY - 1, x + 5, hipY + 6);              // ...and shin
        dc.setColor(_cPri, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(3);
        dc.drawLine(x, hipY, shX, shY);                             // body
        dc.fillCircle(shX + 1, shY - 5, 3);                         // head
        dc.setPenWidth(2);
        dc.drawLine(x, hipY, x + 5, hipY);                          // near leg: thigh...
        dc.drawLine(x + 5, hipY, x + 6, hipY + 7);                  // ...and shin
        dc.drawLine(shX, shY + 1, shX + 4, shY + 6);                // arm resting on knee
    }

    // Seconds: a small bright dot that ticks round the outer rim once a minute.
    // Only drawn while the wrist is up (always-on mode never calls this).
    function drawSecondsDot(dc as Graphics.Dc, cx as Number, cy as Number) as Void {
        var a = Math.toRadians(90.0 - System.getClockTime().sec * 6.0);
        var x = cx + (SECONDS_RADIUS * Math.cos(a)).toNumber();
        var y = cy - (SECONDS_RADIUS * Math.sin(a)).toNumber();
        dc.setColor(blend(_cPri, 0x000000, 0.55), Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, 4);
        dc.setColor(_cPri, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, 2);
    }

    // A small, lean running figure with his feet at (x, feetY), facing right: round head,
    // thin limbs, leaning forward, with a few short speed lines behind him while running.
    // frame 0-3 is the running cycle; 4 is a victory jump (arms up); -1 is standing still. The far-side arm and leg are
    // drawn first in a dimmer cyan, then the body, then the near-side arm and leg.
    function drawRunner(dc as Graphics.Dc, x as Number, feetY as Number, frame as Number) as Void {
        // Leg poses: [kneeX, kneeY, footX, footY] from the hip (foot on the ground = +11).
        var front = [5, 4, 4, 11];     // front leg: knee forward, foot planting
        var kick  = [-4, 5, -10, 3];   // back leg: thrown out behind, foot kicked up
        var under = [2, 6, 1, 11];     // leg under the body
        var drive = [6, 1, 4, 7];      // knee driving high
        // Arm poses: [elbowX, elbowY, handX, handY] from the shoulder. Bent at the elbow.
        var up    = [4, 3, 7, -2];     // forward arm, fist up
        var back  = [-4, 4, -7, 1];    // back arm, elbow behind
        var mid   = [1, 5, 5, 4];      // arm passing the body

        var nearLeg; var farLeg; var nearArm; var farArm; var bob = 0;
        if (frame == 0)      { nearLeg = front; farLeg = kick;  nearArm = back; farArm = up; }
        else if (frame == 1) { nearLeg = under; farLeg = drive; nearArm = mid;  farArm = mid; bob = -1; }
        else if (frame == 2) { nearLeg = kick;  farLeg = front; nearArm = up;   farArm = back; }
        else if (frame == 3) { nearLeg = drive; farLeg = under; nearArm = mid;  farArm = mid; bob = -1; }
        else if (frame == 4) {   // victory jump: legs tucked, both arms up in a V
            nearLeg = [3, 5, 0, 9]; farLeg = [-1, 5, -4, 9]; nearArm = [3, -4, 6, -9]; farArm = [-3, -4, -5, -9];
        }
        else {               // standing
            nearLeg = [1, 6, 2, 11]; farLeg = [-1, 6, -2, 11]; nearArm = [1, 5, 1, 9]; farArm = [-1, 5, -1, 9];
        }
        var lean = (frame < 0 || frame == 4) ? 0 : 4;
        var hipX = x;          var hipY = feetY - 11 + bob;
        var shX = x + lean;    var shY = feetY - 20 + bob;

        // A few short speed lines behind him (only while running).
        if (frame >= 0 && frame < 4) {
            dc.setPenWidth(1);
            dc.setColor(_cFar, Graphics.COLOR_TRANSPARENT);
            var lens = [[11, 16, 9], [15, 10, 16], [12, 17, 11], [16, 11, 14]][frame];
            for (var i = 0; i < 3; i++) {
                var ly = feetY - 18 + i * 5 + bob;
                var lx = x - 9 - i;
                dc.drawLine(lx - lens[i], ly, lx, ly);
            }
        }

        dc.setPenWidth(2);
        dc.setColor(_cFar, Graphics.COLOR_TRANSPARENT);
        drawLimb(dc, hipX, hipY, farLeg);
        drawLimb(dc, shX, shY, farArm);

        dc.setColor(_cPri, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(3);
        dc.drawLine(hipX, hipY, shX, shY);                         // body, leaning forward
        dc.fillCircle(shX + 3, shY - 5, 3);                        // head
        dc.setPenWidth(2);
        drawLimb(dc, hipX, hipY, nearLeg);
        drawLimb(dc, shX, shY, nearArm);
    }

    // One two-part limb from (x, y): to the joint, then to the end.
    function drawLimb(dc as Graphics.Dc, x as Number, y as Number, pose as Array<Number>) as Void {
        dc.drawLine(x, y, x + pose[0], y + pose[1]);
        dc.drawLine(x + pose[0], y + pose[1], x + pose[2], y + pose[3]);
    }

    // "PWR 82%": magenta label, light number; the number turns magenta when low.
    function drawBattery(dc as Graphics.Dc, cx as Number) as Void {
        var label = "PWR ";
        var value = (_battery == null) ? "--" : orDashes(_battery) + "%";
        var low = _battery != null && _battery < LOW_BATTERY;
        var lw = dc.getTextWidthInPixels(label, _fontSmall);
        var x = cx - (lw + dc.getTextWidthInPixels(value, _fontSmall)) / 2;
        var just = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(_cAcc, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, Y_PWR, _fontSmall, label, just);
        dc.setColor(low ? _cAcc : COLOR_BODY, Graphics.COLOR_TRANSPARENT);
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
        var color = _cPri;
        if (_dayState == 0) {
            label = "BED IN";
            value = hoursMinutes(_secLeft);
            if (_secLeft < BED_SOON_SEC) {
                color = _cAcc;
            }
        } else if (_dayState == 1) {
            label = "PAST BED";
            value = "+" + hoursMinutes(_secPast);
            color = _cAcc;
        } else {
            label = "WAKE AT";
            value = wakeString();
            color = COLOR_MUTED;
        }

        drawSpacedText(dc, cx, Y_BED_LABEL, _fontSmall, label, 2, (color == COLOR_MUTED) ? COLOR_MUTED : _cAcc);

        var just = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, Y_BED_VALUE, _fontBed, value, just);

        // Angled brackets either side, like a HUD readout: < 6H 40M >
        var half = dc.getTextWidthInPixels(value, _fontBed) / 2 + BED_BRACKET_GAP;
        dc.setPenWidth(2);
        for (var side = -1; side <= 1; side += 2) {
            var x = cx + side * half;
            dc.drawLine(x, Y_BED_VALUE - 14, x + side * 7, Y_BED_VALUE);
            dc.drawLine(x + side * 7, Y_BED_VALUE, x, Y_BED_VALUE + 14);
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

