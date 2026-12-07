# DAYBURN: Connect IQ Store listing

**App name:** DAYBURN
**Type:** Watch face
**Category:** Watch faces → Digital
**Price:** Free

## Short description
A neon cyberpunk watch face that shows how many waking hours you have left before bed.

## Description
DAYBURN turns your day into a glowing neon dial.

THE DAY RING
A 24-hour ring around the edge, with noon at the top and midnight at the bottom. Your night (bedtime to wake-up) is a dim indigo block. Your waking hours glow teal, then electric blue, then magenta as bedtime gets close. A white needle marks the time now, and the waking hours behind it go dark. The lit stretch is exactly the time you have left.

BED IN COUNTDOWN
A big readout under the time shows how long until bed, for example "BED IN 6H 40M". It turns magenta in the last two hours. After bedtime it shows "PAST BED +0H 25M", and overnight it shows when you'll wake.

THE ROOFTOP CITY
Ten neon buildings rise along the bottom of the screen, one for every 1,000 steps. They light up magenta, then violet, blue and cyan as you head for 10,000. When you raise your wrist, a tiny runner sprints across the rooftops to where your step count is.

ALSO ON THE FACE
- Big, tall 24-hour time with a chromatic neon edge and a short glitch on every wrist raise
- Date and battery (battery turns magenta below 20%)
- Faint scanlines

ALWAYS-ON MODE
When your wrist is down, DAYBURN shows only the time, the bedtime countdown and battery in dim colours on black. It uses under 1% of screen brightness and shifts position every minute to protect your AMOLED screen.

SETUP
Bedtime is 21:00 and wake-up is 04:00 to start with. Change them in 30-minute steps:
- On the watch: hold the watch face (or hold UP), then pick Watch Face, DAYBURN, Customize
- Or in the Garmin Connect app / Connect IQ app under DAYBURN's settings
You can also switch on "Use profile times" to use the sleep times from your watch's user profile.

PERMISSIONS
- User profile: used only when "Use profile times" is on, to read your bedtime and wake time. Nothing leaves your watch.

## What's new (version 1.1.0)
- New rooftop city: 10 buildings, one per 1,000 steps, with a runner that hops across the roofs when you raise your wrist
- Bedtime and wake-up settings (default 21:00 / 04:00), editable right on the watch under Customize or in the Connect IQ app
- Bigger, taller clock and a larger BED IN countdown under the time
- Heart line and old skyline replaced by the rooftop city
- Faster, smaller release build

## Screenshots (in this folder)
1. screenshot_1_morning.png: morning, 10H 45M left, 7,240 steps
2. screenshot_2_evening.png: 38 minutes before bed (magenta), 10,000+ steps
3. screenshot_3_always_on.png: always-on mode

## Package
bin/DAYBURN.iq (built with: monkeyc -e -r -f monkey.jungle -o bin/DAYBURN.iq -y <developer key>)
