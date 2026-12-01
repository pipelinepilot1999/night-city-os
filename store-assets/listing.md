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
A big readout shows how long until bed, for example "BED IN 6H 40M". It turns magenta in the last two hours. After bedtime it shows "PAST BED +0H 25M", and overnight it shows when you'll wake.

ALSO ON THE FACE
- Big 24-hour time with a chromatic neon edge
- Date and battery
- A heart-monitor line that beats at your real heart rate for a few seconds after you raise your wrist
- A neon city skyline and faint scanlines
- A short glitch on the time, and the ring sweeping up and back, every time you raise your wrist

ALWAYS-ON MODE
When your wrist is down, DAYBURN shows only the time, the bedtime countdown and battery in dim colours on black. It uses under 1% of screen brightness and shifts position every minute to protect your AMOLED screen.

SETUP
DAYBURN reads the sleep schedule (bedtime and wake time) from your Garmin Connect profile, including different times for different days. Set it in Garmin Connect under your sleep settings. If no schedule is set, it uses 07:00 to 23:00.

PERMISSIONS
- User profile: used only to read your bedtime and wake time from your sleep schedule. Nothing leaves your watch.

## What's new (version 1.0)
First release.

## Screenshots (in this folder)
1. screenshot_1_morning.png: morning, 13 hours left
2. screenshot_2_evening.png: last hour before bed, readout in magenta
3. screenshot_3_always_on.png: always-on mode

## Package
bin/DAYBURN.iq (built with: monkeyc -e -r -f monkey.jungle -o bin/DAYBURN.iq -y <developer key>)
