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
