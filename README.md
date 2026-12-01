# Night City OS

An original cyberpunk watch face for the Garmin Forerunner 265.

## Build

```bash
SDK=$(cat "$HOME/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg")
"$SDK/bin/monkeyc" -f monkey.jungle -d fr265 -o bin/NightCityOS.prg -y ~/.garmin-keys/developer_key.der -w
```

## Run in the simulator

```bash
"$SDK/bin/connectiq" &
"$SDK/bin/monkeydo" bin/NightCityOS.prg fr265
```

## Install on the watch

1. Plug the watch into the Mac with its USB cable.
2. Copy `bin/NightCityOS.prg` into the watch's `GARMIN/APPS/` folder.
3. Unplug, then pick "Night City OS" from the watch's watch-face list.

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
