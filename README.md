# ArcadeNano

Classic arcade cores for the [Papilio Retrocade](https://papilioworks.com) (Tang Primer 20K, GW2A-LV18 + ESP32-S3 running FPGA-Companion).

Status: planning (Dec 17 2026). First game: Pac-Man.

## Layout
- `arcade_wrapper/` shared wrapper: clocks, Companion SPI link, ioctl demux (0 ROM / 1 variant / 254 DIP), inputs, video out
- `games/<name>/` one top and project per game
- `docs/` port notes
- `LICENSES.md` licence of every core and library used, checked before code is added

## ROMs
No ROMs are included. Games load a `.rom` file made from your own MAME zips (open `mra` tool and the core's MRA). Pick it in the on-screen menu or upload with Companion's `/rom-load`.

## Plan
See `docs/PLAN.md`.
