# Galaga port notes (started Dec 17 2026)

## Upstream
MiSTer-devel/Arcade-Galaga_MiSTer (last push Dec 2025): VHDL game core (`rtl/galaga.vhd`, Peter Wendrich /
Daniel Wallner T80, mb88 for Namco 51xx/54xx), `Arcade-Galaga.sv` MiSTer top. Header: "Do not redistribute
synthesized file with roms / Do not redistribute roms whatever the form" -> same policy as Pac-Man: no ROMs,
no bitstreams with ROMs inside; owner supplies the zip. GitHub shows no licence: copy the header notices into LICENSES.md.

## Interface (what the wrapper must provide)
- `clock_18` = 18.432 MHz system clock (MiSTer PLL `clk_sys`); video pixel ce inside the core; `clock_18n` (inverted) is used for ROM read port B.
- ROM download: `dn_addr[15:0]`, `dn_data`, `dn_wr` while `ioctl_index==0`; core is held in reset during download. Address map:
  cpu1 0x0000-0x3FFF, cpu2/cpu3 4K each, gfx, 51xx at 0xA000 (1K), 54xx at 0xA400 (1K) -> the `.rom` is the MRA concatenation.
- DIPs: `ioctl_index==254`, `dsw[0..2]` -> `dip_switch_a/b` (inverted), `self_test`/`service` from `dsw[2]`; MRA defaults `08,68`.
- Inputs: coin1/2, start1/2, up/down/left/right/fire per player (the MiSTer top ties both players to one joystick: fix for 2P).
- Output: 3-3-2 RGB, hs/vs/blank, 16-bit audio; `flip_screen`, `h_offset/v_offset` (signed 4-bit), `pause`, hiscore RAM port (MRA nvram index 4, 51 bytes).
- Native video is 288x224 rotated (vertical cabinet, "rotation vertical cw").

## Fit check (Gowin synthesis only, GW2A-18C, Dec 17 2026)
7,464 LUT (36%), 2,629 REG, 54 SSRAM, **36 / 46 BSRAM (78%)**, 5 MULT-ADD (sound filters). Three T80 + two mb88.
Consequences: logic fits comfortably. BSRAM does not leave room for a 224x288 frame buffer (about 21 blocks
for 6 bpp): rotation must use SDRAM (16-bit W9825G6KH) or a different scheme (e.g. line-based on the fly is
not possible for 90 degrees). Unrotated output = sideways picture, fine only for bring-up.
Timing not known yet (three T80 on one 18.4 MHz clock are far easier than Pac-Man's 48 MHz case).

## Porting issues found
1. Gowin analyses in the file order given: `dpram.vhd` and `gen_ram.vhd` before `galaga.vhd`.
2. `galaga.vhd` uses `work.dpram` as a plain component instantiation; Gowin rejects it (EX4765). Write
   `entity work.dpram` (sed, 9 places).
3. `bgpalette_addr` (galaga.vhd ~595): `'1' & (hcnt(1 downto 0)) xor (flip_hs & flip_hs)` is parsed as `('1' & h) xor f`, unequal lengths
   (Gowin EX4718). Parenthesise: `'1' & (hcnt(1 downto 0) xor (flip_hs & flip_hs))` (what Quartus evidently meant).
4. `dpram.vhd` (altsyncram, Cyclone V) replaced by an inferred true-dual-port RAM with a `shared variable` (warning EX4319 only; all 36 BSRAM inferred).
5. Latch warning on `cs54xx_irq_cnt[3]` (galaga.vhd ~902) and incomplete sensitivity lists in sound_lpf.vhd: check on hardware.
6. `h_offset`/`v_offset` are `signed(3 downto 0)` ports: drive them.

## Still to do
Wrapper top (clocks 18.432 MHz via PLL, SDRAM controller, Companion link, ioctl index demux 0/1/254 from `.rom` on SD),
input mapping (2 players), scandoubler/rotation to 576p HDMI via SDRAM buffer, DIP XML, pin file/SDC (copy from games/pacman),
build, flash, OBS check.

## Wrapper bring-up (Dec 18 2026) - no Galaga ROMs on the bench yet
Source: `games/galaga/` (top.sv, gal_fb.sv SDRAM frame buffer, gal_video.sv capture + scan-out, rom_loader.sv, sysctrl_galaga.v, galaga.xml).
Build: 56% logic, 41/46 BSRAM (90%), Fmax pixel 95 / SDRAM 109 / core 27 MHz against 34.8 / 87 / 18.41.

Verified on the board (SRAM load, WiFi log + OBS):
- Companion link, SD card ready, menu from the core (`Galaga`, Load ROM, Reset, Screen, Video source, DIP switches).
- SDRAM frame buffer end to end: OSD "Video source: Test pattern" shows the pattern at 576x448 (2x) centred in 768x576;
  "Screen: Rotated" turns it 90 degrees clockwise (448x576). Images in `docs/img/`.
- Core runs without ROM (uninitialised tiles on screen).
Not verified: ROM loading (needs galaga.zip + namco51/54 zips -> .rom), game play, sound, inputs, DIP effect.

Lessons:
1. Core PLL VCO: 1107 MHz did not lock (Companion "FPGA not ready", everything in reset). 810 MHz (27*30/1, /2, /22 = 18.409 MHz) works. Keep VCO <= ~960 MHz.
2. A bitstream that holds the FPGA in reset leaves Companion waiting; on v2.2.9 the board then drops off WiFi after ~10 s and only a power cycle recovers it
   (USB serial open only resets the ESP32; `enter_bootloader` over USB wants to clear OTA metadata, do not allow that casually).
3. Inferred BSRAM read (`always @(posedge clk) q <= mem[addr]` plus registered address) adds about 3 clocks beyond the model; line-buffer flags must be delayed to match (DLY=3 in gal_scan).
   Symptom: garbage in the first source pixels of each row, last column cut.
4. Edge columns of the test pattern (x=0 / x=287, y=0) still show occasional dropped pixels in rotated mode: check write lane/dqm and capture of the last pixel.
5. In the OSD, `board_osd` "right" does not change a list; "select" cycles it and sends the value. The OSD remembers the selected row between show/hide.

## Game running (Dec 18 2026)
ROM: `scripts/make_galaga_rom.py <folder with the extracted owner zips> galaga.rom` builds the 43,008 byte `.rom` (MRA order, files found by CRC32:
the parent `galaga.zip` has gg1_* files, the Midway 3200a-3500d/3700g are in the `galagamf` folder and 3600e in `galagamw`, plus namco51/54).
Load: `curl -X POST "http://<board>:3232/rom-load?name=galaga.rom" --data-binary @galaga.rom` (close the OSD first, else it is saved but not mounted),
or pick it in the OSD. The loader streams it into the core, reset is released, attract mode runs. Coin (key 5) and 1P start (key 1) over
`board_send_keys` start a game; rotated (OSD Screen: Rotated) it plays upright. See `docs/img/galaga-playing-rotated.png`.
Fix that mattered: SDRAM read capture at the edge after CL2 data is valid (RD_CAP 6, 7 clock loop); capturing one edge too early dropped edge pixels
and made glyphs speckled. Pac-Man (no SDRAM) shows a similar softness in OBS: part of it is the capture chain scaling 768x576 to 1280x720.
Still open: sound and USB pad/keyboard on hardware, DIP changes, the vertical position of the picture (rows at top/bottom are tight), flashing to the board's flash.

## Sharp-detail check (build 6)

The test pattern now has 1-px column, alternate-row, 2-px column and 1-px checker bands. OBS shows them crisp (white/black, no ghosting), so the SDRAM frame buffer, 2x scan-out and HDMI serializer preserve single-pixel detail. Galaga attract mode zoomed in shows clean 2x2 blocks too (`docs/img/galaga-attract-rotated-build6.png`).

Pitfall: upload ROMs to `/rom-load` with a raw body (`curl --data-binary @galaga.rom`), not `curl -F` (multipart headers end up inside the file, the core then shows tile garbage and never animates).

## Vertical lines through text and sprites: three causes, all in the frame buffer path

The real game picture showed 1-pixel dark lines through glyph strokes, fixed to the *display* columns (they stayed vertical when the picture was rotated). The test patterns (all word-periodic) had missed every one of these:

1. **Pixel select one clock early** (`gal_scan`): within every 4 display columns the 16-bit word's two pixels came out lo, hi, hi, lo instead of lo, lo, hi, hi. Fix: `sel_x` one stage longer than `inimg_x`. Found with a gray ramp (00,49,B6,FF) whose words differ.
2. **FIFO overflow**: single-word row fetch cost 7 clocks/word (1008 clocks per row), the 6.1 Mpixel/s game stream overflowed the 256-entry write FIFO (23,476 dropped pixels per frame, read back from a bit display in the test pattern). Fix: MRS burst length 8 (writes stay single via A9), row fetch as aligned 8-word bursts (14 clocks per 8 words). Drops fell to ~2.5k per frame.
3. **Read data sampling**: bursts back to back exposed a marginal capture edge at 87 MHz (single reads hid it because the bus floated between words). Data is now captured on the **negative** clock edge (`dq_n`), the only phase with a perfectly regular ramp out of four tried (pos, neg+0.5, pos+1, neg-0.5).

Open: about 2.5k pixel drops per frame remain (counter shows as bits under the red block in the test pattern); write cost is 8 clocks per pixel (could merge adjacent pixels into one word write in unrotated mode).

Pac-Man (harbaum base) had its own cause: `video.v` drew odd rows at half brightness (scanline effect) — removed.
Pitfall: upload ROMs with `curl --data-binary`, not `-F`.
