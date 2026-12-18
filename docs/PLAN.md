# Retrocade classic arcade pack + porting skills — plan

## Context
The Retrocade (Tang Primer 20K module, GW2A-LV18, ESP32-S3 running FPGA-Companion) already runs ports of C64Nano, A2600Nano, NanoApple2 (and NES/Atari ST/Amiga work in progress). Arcade is the product's namesake and has no cores yet. Two deliverables:
1. A classic arcade pack from MiSTer arcade cores, starting with Pac-Man.
2. Reusable skills so later ports (arcade, console, computer) don't rediscover the steps.

Plan only. `business/tasks.md` is not touched (tracked in Duet).

## Findings from exploration (what the plan is built on)
- **Existing skill found:** `tools/skills/papilio-core-porting/SKILL.md`, commit `999398a` (in papilio-works, on the `worktree-bridge-cse_01B9…` branches; **not yet on main**). It covers only ROM/data in the 8 MB SPI flash: the `fpga_flash_id/read/write` MCP tools, flash map (`0x300000`+ safe, `0x200000-0x2FFFFF` is erased by Companion core writes), "install a ROM" steps, licence rules. The tools themselves are on `papilio-loader-data-flash`, branch `feature/mcp-data-flash-tools` (`11cbd7a`, `apps/desktop/src/main/data-flash-tools.ts`); bootloader side is `papilio-esp-bootloader-data-flash` (v0.1.4). It is a narrow data skill, not a porting workflow — so **build on it, don't duplicate or rewrite it.**
- **Ports to copy from:** `C:\development\NanoApple2\RETROCADE.md` (best written record: generated top via `scripts/port_retrocade_top.py`, `build_retrocade.tcl`, PLL, SDRAM, CST from C64Nano Retrocade pins, Companion XML menu), C64Nano `retrocade` branch, A2600Nano, `C:\development\nestang` (Retrocade NES: SPI ROM streaming via `iosys_retrocade.v`, DDR3 use).
- **Companion** (`C:\development\FPGA-Companion-core-xml`, branch `feature/core-xml-menu`, `9c1b346`+`fdc6c95`): already supports a menu XML read from the core (`SPI_SYS_READ_CFG`), `<list id=…>` option values sent to the core via `sys_set_val`, `<fileselector ext= index=>` mounting images, ini save/load, `/rom-load` HTTP upload to `/roms/`, raw HID key passthrough, joystick reports. Core IDs in `sysctrl.h` run to `0x07` (NES). This branch is not released (v2.2.8 lacks it) — the arcade work depends on it merging.
- **ROM-load building block already in tree:** `NanoApple2/src/loader_sd_card.sv` reads a mounted SD image and emits MiSTer-style `ioctl_download/ioctl_addr/ioctl_data/ioctl_wr/ioctl_wait`. MiSTer arcade cores consume exactly that interface, so it is the natural replacement for `hps_io` ioctl downloads.
- **harbaum/Pacman-TangNano9k** (GPL-3.0, has a `tangnano20k/` variant; MikeJ-derived): ROMs are **converted to Verilog ROM modules at build time** (`src/roms/bin2v.py`), not loaded at runtime; it generates its own 1024x576p (or 768x576p) HDMI video, so no scandoubler or rotation is needed; inputs are buttons/PSX pad, USB joystick via a separate M0S-Dock. Pac-Man ROM set is about 24 KB, trivially inside block RAM.
- Not verified yet (do in step 0): exact licence headers per core, MiSTer `Arcade-Pacman_MiSTer` structure and whether it uses altsyncram/altpll, which parts of the survey's per-core fit claims hold after synthesis.

## 1. Arcade pack

### Repos and cores to start from
| Role | Source |
|---|---|
| Phase A base (Pac-Man) | `harbaum/Pacman-TangNano9k`, `tangnano20k/` (same GW2A-18 fabric; HDMI via hdl-util; native 576p) |
| Phase B generic arcade core path | `MiSTer-devel/Arcade-Pacman_MiSTer` (MikeJ), then Galaga, Galaxian/Scramble, Space Invaders, Donkey Kong, Centipede MiSTer cores. Check each header's licence first |
| Retrocade scaffolding | NanoApple2 `retrocade` branch (top generator script, `build_retrocade.tcl`, PLL, CST, `loader_sd_card.sv`), C64Nano Retrocade CST (`95ab772`) |
| Scandoubler / HDMI | MiSTeryNano scandoubler + hdl-util HDMI (as C64Nano and NanoApple2 use) |
| ROM conversion | open `mra` tool (mra-tools-c) from the owner's MAME zips; Papilio Loader later |
| Repo layout | one new Papilio-Retrocade repo `ArcadeNano` (branch `retrocade`) with one top per game plus a shared `arcade_wrapper/`; per-game licence file |

### Wrapper design (one-time work, `arcade_wrapper/`)
- **Clocks/reset:** one PLL module (Gowin rPLL settings from NanoApple2 `gowin_rpll_retrocade`), clk_sys per game; reset held by Companion `R` variable like the other XML cores.
- **Control link:** ESP32 SPI on the PMOD pins (as C64Nano/NanoApple2) via MiSTeryNano `sysctrl`, `hid`, `sdc` modules. No BL616 pieces.
- **Menu:** core serves its own XML (`<fileselector ext="rom">`, one `<list>` per DIP group, `<list>` for controller assignment, scanlines/aspect options, Reset, Save). DIP bytes arrive as `sys_set_val` values, assembled into `dip_a/dip_b` exactly where MiSTer's `status[]` would feed the core.
- **Inputs:** USB pad 1/2 from Companion joystick reports into `joystick_0/1`; fixed mapping: Select = Coin, Start = 1P Start, second pad Start = 2P Start, plus a keyboard fallback (5/1/2). Per-game button remap through XML lists.
- **ROM loading:** `.rom` file chosen in the OSD → Companion mounts it as an SD image → `loader_sd_card.sv` streams it as `ioctl_*` into the core's ROM RAM (BRAM first; SDRAM via a small `ioctl → sdram` write path for bigger sets). Core is held in reset while `ioctl_download`. `.rom` files are what the `mra` tool makes from owner's zips (header-less concatenation in MRA order), also uploadable with the existing `/rom-load` endpoint. Game is auto-selected through a default-image ini entry.
- **Alternative for single-game builds:** ROM read from SPI flash at `0x300000`+ using the existing `papilio-core-porting` flow (no SD needed). Kept as fallback, not the default.
- **Video:** Phase A uses harbaum's native 576p generator (Pac-Man is vertical and already upright). Phase B cores output 15 kHz: MiSTeryNano scandoubler → HDMI. Vertical games after Pac-Man: rotation line/frame buffer in SDRAM (or the unused 128 MB DDR3, as nestang does) — later, behind a per-game flag; horizontal games first.
- **Memory budget:** per game write a table (BRAM bits, SDRAM use) at first synthesis; BRAM limit is about 828 Kbit. Williams games get ROM + video RAM in SDRAM (16-bit W9825G6KH, reuse the NanoApple2 `sdram.v`). CPS/Cave/Neo Geo/System 16 are out of scope.
- **Altera replacement:** altpll → Gowin rPLL, altsyncram → gowin_sp/dpb/sdpb or inferred RAM, dcfifo → Gowin FIFO or small custom async FIFO; `sys/` and `hps_io` removed; `ascal` dropped.
- **High scores:** MiSTer saves nvram via ioctl upload. Plan: after Pac-Man works, a small mounted `.nv` image (index 1) written through the SDC write path (`SPI_SDC_MCU_WRITE`); save on a timer or OSD "Save". Needs a decision (below).

### Companion changes (FPGA-Companion)
1. Merge/release `feature/core-xml-menu` first (arcade depends on it).
2. New `CORE_ID_ARCADE = 0x08` (or `0x09…` per game) in `sysctrl.h` plus `core_arcade.c` for key map, default images, no legacy menu. Reuse `core_nes.c`/`core_atari2600.c` as the template.
3. Joystick report check: Select/Start must reach the core as distinct bits; two USB pads on the hub (v2.2.5 hub crash fixed).
4. `.rom` extension handling in the `/rom-load` path (`rom_load_kind`) and in `sdc.c` (no copier-header strip for arcade, like the existing fix).
5. Optional: ship per-game `config/*.xml` examples in `config/` for SD-card override.

### Loader changes (papilio-loader)
- None required for the first game (Loader already writes cores and `/rom-load` exists in Companion).
- Later: an "Arcade games" panel, or MCP tool, that takes a MAME zip + MRA, runs the mra conversion and uploads. Use `fpga_flash_write` only for the flash-ROM fallback. Defer until 3 games work.
- Add a `.rom` entry to Saved Files Library types if the Loader categorises by extension (check at implementation).

### Licensing/distribution
Each core's header and repo licence is recorded in `ArcadeNano/LICENSES.md` before any code is pulled. Free downloads, owner-supplied ROMs, nothing preloaded on boards sold. darfpga = educational use only; Donkey Kong non-commercial; jtcores GPL3 without ROMs. Retrocade is a commercial product, so any "non-commercial" core is download-only and not bundled into official release assets without Jack's say-so.

### Order of games
Pac-Man (A: harbaum 20K base, ROM in BRAM; B: ioctl/Companion-loaded `.rom`, DIPs, coin/start, 2P) → Galaga → Galaxian/Scramble → Donkey Kong → Space Invaders → Centipede. A second game also proves the wrapper is reusable; stop and fix wrapper issues before adding more.

## 2. Skills

### Decision: three skills, layered (one existing + two new)
| Skill | Status | Scope |
|---|---|---|
| `papilio-core-porting` | exists (other session, `999398a`) | ROM/data in SPI flash, flash MCP tools. **Left as is** (cross-link only, after coordination) |
| `papilio-port-core` | new | the general MiSTer/MiSTle-core → Retrocade workflow; covers **console and computer** ports (they share every step: pins, PLL, SDRAM, Companion XML, image loading, build, flash, verify) |
| `papilio-port-arcade` | new | arcade deltas only; says "do `papilio-port-core` first" |

Why not one skill: arcade adds a distinct body (ioctl/MRA/DIP/coin/rotation/licence) that would bury the common steps. Why not separate console and computer skills: every existing port (C64, A2600, Apple II, NES) fits the same steps; differences are short sections (console: cartridge loaders and gamepad mapping; computer: keyboard passthrough, disk images, boot ROMs) and can split later if the file passes ~300 lines.

### Outline: `papilio-port-core`
1. Pick the Tang Nano 20K/Primer top as base; list what is replaced (BL616, buttons/LEDs, DualShock → Companion link).
2. Top-file generation or hand port (NanoApple2 `port_retrocade_top.py` pattern, anchored edits that fail loudly).
3. Pins: Retrocade CST (C64Nano `95ab772`), MSPI/SSPI conflict warning (A2600 note), clk rename.
4. PLL (rPLL for GW2A-18C), SDRAM wiring, DDR3 availability.
5. Companion side: core ID, XML menu from the core, fileselector/ini, key passthrough, `/rom-load`.
6. Build: `gw_sh` project/tcl, utilisation and timing checks, expected numbers.
7. Test on board: flash OTA (`flash_device_ota`), loader MCP tools, `wifi_log`, `board_osd`, `board_send_keys`; rollback.
8. ROMs/BIOS in flash → hand off to `papilio-core-porting`.
9. Console/computer sections; pitfalls list (filled from real logs).

### Outline: `papilio-port-arcade`
1. Fit check: BRAM/SDRAM budget, which classes fit.
2. Licence check and distribution policy.
3. Replace MiSTer pieces (table: `sys/`, `hps_io`, ioctl, ascal, altpll/altsyncram/dcfifo → what we use).
4. ROM loading: MAME zip → MRA → `.rom` → Companion → `loader_sd_card` → ioctl; endianness/order pitfalls.
5. DIP switches → XML lists; coin/start/2P mapping; saves.
6. Video: 15 kHz scandoubler, vertical-screen options, sound path to HDMI.
7. Per-game checklist and a ROM-set/repo layout.
8. Verification steps.

### When they are written
**After** Pac-Man runs on the board (end of step B), from the commands, pin files, build numbers and failures actually seen — not before. A short stub with the layer split can go in earlier only if Jack wants it. Skills go in `tools/skills/<name>/SKILL.md` in papilio-works, direct to main (journey/tools/non-code rule), after the `papilio-core-porting` commit is on main.

## Test list
1. Companion build with `core_arcade` + XML; core ID reported; menu draws from core XML (OSD via `board_osd`).
2. Phase A Pac-Man: HDMI picture, audio, attract mode, USB pad coin/start, game playable; build numbers (LUT%, BRAM%, Fmax).
3. `.rom` conversion: mra output byte-identical to the harbaum bin2v inputs (diff the ROM contents).
4. Runtime ROM load: `/rom-load` upload, OSD pick, reset; wrong/short file fails cleanly (no hang, core stays in reset).
5. DIP changes (lives, bonus, difficulty) take effect after OSD reset and persist across power cycle (ini save).
6. 2 players, both pads; hot-unplug a pad; hub with keyboard + pad (regression for v2.2.5 hub crash).
7. Boot from SPI flash after power cycle with the ROM picked from SD.
8. Regression: C64Nano, A2600Nano, NanoApple2 still boot on the new Companion.
9. Second game (Galaga): proves wrapper reuse; SDRAM ROM path tested with one SDRAM game if available.
10. Skill check: a fresh session follows each skill start-to-end on a small throwaway port and every command works; `papilio-core-porting` description still triggers separately.
11. Flash fallback path: `fpga_flash_write` Pac-Man ROM at `0x300000`, read back SHA-256 matches.

## Critical files
- `C:\development\FPGA-Companion-core-xml\src\{sysctrl.h,core.c,core_nes.c,sdc.c,esp32\net_recovery.c,menu.c}`, `config\*.xml`
- `C:\development\NanoApple2\{RETROCADE.md,build_retrocade.tcl,scripts\port_retrocade_top.py,src\loader_sd_card.sv,src\sdram.v}`
- `C:\development\nestang\src\iosys\iosys_retrocade.v` (SPI streaming, DDR3)
- `harbaum/Pacman-TangNano9k` `tangnano20k/`
- `tools\skills\papilio-core-porting\SKILL.md` (read-only here), new `tools\skills\papilio-port-core\`, `papilio-port-arcade\`

## Needs Jack's decision
1. **Pac-Man base:** harbaum 20K top first (fast, native 576p, ROM in BRAM, then convert to loaded ROM) vs straight to MiSTer `Arcade-Pacman_MiSTer` with scandoubler. Recommended: harbaum first.
2. **ROM loading default:** Companion `.rom` from SD/`/rom-load` (recommended, multi-game) vs ROM in SPI flash (single game, no SD).
3. **High-score save:** `.nv` file on SD (recommended) vs skip for v1.
4. **New repo `ArcadeNano`** under Papilio-Retrocade, or a branch of an upstream core per game.
5. **Non-commercial cores (Donkey Kong, darfpga):** download-only, outside official release assets?
6. **Skill names/split:** accept `papilio-port-core` + `papilio-port-arcade`, and leave `papilio-core-porting` untouched (or rename it e.g. `papilio-core-flash-data`, which needs the other session's agreement).
7. **Companion dependency:** is `feature/core-xml-menu` OK to merge and release first (v2.2.9)?

## Step 0 results (Dec 17 2026, read-only)
Decisions: Jack accepted all recommendations. Survey copy of the MiSTer Pac-Man top: `C:\development\scratch-arcade-survey\top.sv`.

- **MiSTer cores exist and are active** (last push): Pacman Jul 2026, Galaxian Aug 2026, Scramble Oct 2026, DonkeyKong May 2026, SpaceInvaders Jun 2026, Galaga Dec 2025, Centipede Jul 2025. GitHub shows **no declared licence** on any of them, so per-file headers are the only licence source.
- **Arcade-Pacman_MiSTer layout:** `Arcade-Pacman.sv` (top, 590 lines) + `rtl/` (`pacman.vhd` MikeJ, T80, `pacman_video/audio`, sn76489, ym2149, `hiscore.v`, `dpram.vhd`, `pll`) + `sys/` (hps_io, ascal, arcade_video, ...). Cleanly separable: `sys/` and `pll` get replaced; `rtl/` is the portable game.
- **Licences:** MikeJ files = BSD-style "redistribution permitted, keep notice, no endorsement" (also in synthesised form: notice must be reproduced). `hiscore.v` = GPL-3. The core itself notes "Papilio release by Jack Gassett" (v005) in its history. T80 and sn76489 carry their own notices (copy them into `LICENSES.md`).
- **Altera pieces to replace:** only `rtl/dpram.vhd` (`altsyncram`) and `rtl/pll*` (altpll) in rtl/; everything else is in `sys/`.
- **ioctl contract (what the wrapper must provide):** `ioctl_index 0` = ROM bytes (`dn_addr` is 16 bits, so a 64 KB window), `index 1` = `mod` byte (selects the variant: Ms. Pac-Man, Crush Roller, Jr. Pac-Man (WIP), ...), `index 254` = DIP switch bytes (`sw[0..7]`), hiscore up/down via `ioctl_din`/`ioctl_upload`. So one core covers a whole Pac-Man family, and the `.rom` file must carry or be paired with the `mod` and DIP defaults. MRA files do exactly that, so the `mra` tool output is the right `.rom` source; add the `mod` byte to the file header or send it through an XML list.
- **Outputs:** MiSTer core outputs 15 kHz video + rotation flag, so Phase B needs the scandoubler/rotation path (Phase A keeps harbaum's native 576p).
- **Consequence for plan:** the wrapper needs an `ioctl_index` demux (0 ROM / 1 mod / 254 DIP) in addition to `loader_sd_card.sv`, which only emits a single stream. Add as wrapper task.

Not yet done (waiting for go-ahead because they are outward-facing): create `Papilio-Retrocade/ArcadeNano` repo; merge/release Companion `feature/core-xml-menu` as v2.2.9.
