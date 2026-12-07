# DAYBURN

An original neon-cyberpunk watch face for Garmin watches that shows how many waking
hours you have left before bed. (Developed under the working name "Night City OS".)

Supported: Forerunner 265, Venu 2 / 2 Plus, epix (Gen 2) / Pro 47mm, fēnix 8 43mm,
fēnix 9 / 9 Pro 43mm, fēnix E, Instinct 3 AMOLED 50mm, D2 Air X10, D2 Mach 1,
Approach S72 43mm (every Garmin with a 416x416 round AMOLED screen and Connect IQ 5+).

## What's on the face

**Raised wrist (high power)**
- **Date** and a big **24-hour time** in cyan, with magenta/teal "chromatic" edges.
- **Day ring** around the edge: a glowing 24-hour dial (noon at the top, midnight at the
  bottom). Your night (bedtime → wake-up) is a dim indigo block; your waking hours are
  neon (teal → electric blue → magenta). The white needle is now; waking time behind it
  goes dim, so the lit stretch is the time left before bed. Longer bars mark each hour.
- **Bedtime readout**: `BED IN` + a big `6H 40M`, cyan, turning magenta in the last 2 hours.
  After bedtime it shows `PAST BED +0H 25M`; overnight `WAKE AT 04:00`.
- **Rooftop city**: 10 buildings along the bottom, one per 1,000 steps, lit magenta →
  violet → blue → cyan as you head for 10,000. On a wrist raise a small runner sprints
  across the roofs to your step count. Faint scanlines over everything.
- **Battery**: `PWR 82%` between the top of the dial and the date; the number turns magenta below 20%.
- **On wrist raise**: a 2.4 s glitch on the time while the runner crosses the rooftops.

**Extras**
- **Colour themes**: Cyan/Magenta, Acid Green/Orange, Gold/Purple, Blood Red/White
  (Customize on the watch, or the Connect IQ app).
- **A new skyline every day**: the date picks today's roof heights and building shapes.
- **Night mode** from 1 hour before bedtime (20:00 with the default 21:00 bedtime): scattered lit windows, a crescent moon, and the runner
  sitting on the edge of his roof.
- **10K celebration**: a neon `10K` sign on the tallest roof, and two victory jumps on
  wrist raise.
- **Seconds dot** ticking round the outer rim while the wrist is up.
- **Live weather** (rain, snow, fog) from the watch's weather data, refreshed every 10 min.
- **Real moon phase**, and an orange **sunrise glow** for the first hour after wake-up.
- **Low battery** (under 15%): windows go dark and the billboard flashes `LOW PWR`.
- **Billboard** by the street cycling `MSG`, `HR` and `ALM ON/OFF` every 3 s.
- **Heartbeat antennas** blinking at your heart rate.
- **Flying car** crossing the sky on wrist raise.
- **Workout glow**: headband and neon trail after 10+ vigorous minutes today.
- **Streak tower**: one light per day in a row at 10,000 steps (up to 8).
- **Seasonal**: snow in December, fireworks on New Year's Eve, a pumpkin on Halloween.
- **Glitch strength** setting: Off, Subtle or Full.

**Wrist down (always-on, low power)**: black screen, thin dim time, `BED 6H40` and
`PWR 82%`, nudged a few pixels every minute. Uses under 1% of screen brightness
(Garmin's AMOLED limit is 10%) and passes the simulator's 24-hour burn-in test.

**Where the data comes from**: bedtime and wake-up come from DAYBURN's own settings
(default 21:00 and 04:00; editable on the watch under Customize, or in the Garmin
Connect / Connect IQ app for store installs). On the Forerunner 265 the profile sleep times a watch face can read
don't follow the sleep schedule, so they're only used if "Use watch profile sleep times"
is switched on. Steps from the watch's step counter; battery from the watch.

Permissions: `UserProfile` (only used when "Use watch profile sleep times" is on).

**Changing bedtime on the watch**: touch and hold the watch face (or hold UP) → Watch Face →
DAYBURN → Customize → Colour theme / Bedtime / Wake-up time (30-minute steps) / Use profile times.

Settings worth knowing, all at the top of `source/NightCityView.mc`: colours, positions,
`GLITCH_MODE` (set to `GLITCH_OFF` to switch the glitch off), `WALK_ANIM_MS`,
`BED_SOON_SEC`, and the default wake/bed times.

## Build

```bash
SDK=$(cat "$HOME/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg")
"$SDK/bin/monkeyc" -r -f monkey.jungle -d fr265 -o bin/NightCityOS.prg -y ~/.garmin-keys/developer_key.der -w
```

`-r` makes a release build (about 35 KB instead of about 140 KB), which starts faster on the watch.

## Run in the simulator

```bash
"$SDK/bin/connectiq" &
"$SDK/bin/monkeydo" bin/NightCityOS.prg fr265
```

## Install on the watch

1. Plug the watch into the Mac with its USB cable.
2. Copy `bin/NightCityOS.prg` into the watch's `GARMIN/Apps/` folder. The watch uses MTP,
   so on a Mac use OpenMTP (`brew install --cask openmtp`).
3. Unplug, then pick "DAYBURN" from the watch's watch-face list.

The developer key lives in `~/.garmin-keys/`, outside this project. Never commit it.

## Fonts

The time uses **Orbitron** and the small text uses **Share Tech Mono**, both free
Google Fonts under the SIL Open Font License (licence files in `fonts-src/`).
The watch needs bitmap fonts, so `tools/make_fonts.py` turns the `.ttf` files in
`fonts-src/` into the `.fnt`/`.png` pairs in `resources/fonts/`. Re-run it after
changing a font size:

```bash
python3 tools/make_fonts.py
```

## Connect IQ Store

```bash
"$SDK/bin/monkeyc" -e -r -f monkey.jungle -o bin/DAYBURN.iq -y ~/.garmin-keys/developer_key.der
```

Upload `bin/DAYBURN.iq` on the Connect IQ developer site (version 1.0.0 approved Dec 2026;
1.1.0 adds the rooftop city and bedtime settings). Listing text, the 500x500 icon
and screenshots are in `store-assets/`. `tools/make_icon.py` redraws the icons.
Every update must be signed with the same developer key, so keep a backup of it.
