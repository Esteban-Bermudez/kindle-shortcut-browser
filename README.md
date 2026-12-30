## Shortcut Browser (Fork)

Fork of [mitchellurgero/kindle-shortcut-browser](https://github.com/mitchellurgero/kindle-shortcut-browser) with reliable exit handling, proper quoting, and UI recovery.

**For Kindle Firmwares 5.16.4+ ONLY**

## What Changed in This Fork
- Fixed power-button exit: upstream called `exit 0` inside its loop before killing `kindle_browser` or restarting `lab126_gui`.
- Added `trap cleanup EXIT INT TERM HUP` so any exit always stops `kindle_browser` and restores the Kindle UI.
- Watches both `lipc-wait-event PowerButtonQuickPress` and an auto-detected `KEY_POWER` `/dev/input/event*` device (16- and 24-byte events, `hexdump` or `od`).
- Properly quotes URLs and `--user-agent` (fixes URLs containing `;`, `&`, or spaces).
- Removed unused `UtildHF`/`UtildSF` binary copying into `/var/local/kmc/`.
- Added optional local config at `/mnt/us/shortcutbrowser/config.sh` so updates don't overwrite your URL.
- Fixed `shortcut_stop.sh` to stop the launcher, kill `kindle_browser`, and restore the Kindle UI.
- Fixed `shortcut_example.sh` to invoke `shortcut_browser.sh` relative to its own directory.
- Added logging to `/mnt/us/shortcutbrowser/shortcut_browser.log` and mocked tests in `tests/test_shortcut_browser.sh`.

## Using
1. Copy `documents/shortcut_browser.sh` and `documents/shortcut_stop.sh` into `/mnt/us/documents/` or `/mnt/us/documents/Shortcut Browser/`.
2. Copy `documents/shortcutbrowser/engine.sh` to `/mnt/us/shortcutbrowser/engine.sh`.
3. Optionally copy `documents/shortcutbrowser/config.sample.sh` to `/mnt/us/shortcutbrowser/config.sh`. By default `GO_FULLSCREEN=true` stops `lab126_gui` (hiding the Kindle top bar/X for a full-screen viewport) and restarts `kb` for the on-screen keyboard (pass `-w` / `GO_FULLSCREEN=false` if you prefer keeping Kindle's top bar visible).

## Adding Sites (Define Once, Launch Two Ways)

Define every site **once** in `/mnt/us/shortcutbrowser/sites.conf` (`Name|URL`, one per line; see `documents/shortcutbrowser/sites.sample.conf`):

```text
Calendar|https://calendar.google.com/calendar/u/0/gp?hl=en#~calendar:view=a
Home Assistant|https://homeassistant.local:8123
Wikipedia|https://en.m.wikipedia.org
```

You never have to type the URL twice:

### Method 1 — 2-click picker (no Library clutter)
Just leave the site in `sites.conf` and tap **Shortcut Browser** in your Library. It generates a fast, zero-JS e-ink card menu (`launcher.html`) from `sites.conf` — tap a site to open it directly.

### Method 2 — Optional 1-tap Library shortcut
For sites you want pinned directly in your Kindle Library, copy `documents/shortcut_example.sh` (e.g. to `documents/Shortcut Browser/calendar.sh`) and point `-n` at the exact name in `sites.conf`:

```bash
#!/bin/bash
# Name: Calendar
# Icon: data:image/jpeg;base64,...   # optional custom cover
# Author: your-name
# DontUseFBInk

exec /bin/bash /mnt/us/shortcutbrowser/engine.sh -n "Calendar"
```

Because it resolves the URL by name from `sites.conf`, changing a URL in `sites.conf` updates both the picker and the Library tile automatically. (`-u "https://..."` is still supported for one-off overrides.)

## Exiting
- **Short-press the power button** to close the browser and return to the Kindle UI.
- Optional: set `EXIT_ON_SCREENSAVER=true` in `config.sh` to also exit on sleep.
- Optional: pass `-t` (`HIDE_TOOLBAR=false`) to keep the browser toolbar visible.
- Emergency recovery: run **Stop Shortcut Browser** from your Library (or via SSH).

## Flags
```
shortcut_browser.sh [-u url | -n site_name] [-s scale] [-f|-w] [-t] [-h]
```

## Custom Icons
Each `.sh` scriptlet supports a custom Library cover via an `# Icon:` header comment with a base64-encoded PNG or JPEG:

```sh
# Icon: data:image/png;base64,<BASE64_DATA>
```

To generate the line from an image on Linux/macOS (portrait ~333×500 or ~600×900 works well):

```sh
magick my-icon.png -resize 600x900 -quality 85 /tmp/icon.jpg
printf '# Icon: data:image/jpeg;base64,%s\n' "$(base64 -w 0 /tmp/icon.jpg)"
```

Replace the `# Icon:` line near the top of `shortcut_browser.sh` (or any copy like `shortcut_example.sh`) and reopen/refresh your Library.

## Tests
```sh
bash tests/test_shortcut_browser.sh
```
