# Pac-Man on the Retrocade: working notes (raw material for the porting skills)

Phase A (Dec 17 2026): harbaum's Tang Nano 20K Pac-Man, ROMs compiled in, Companion link added.

## What was done, in order
1. Fetched `harbaum/Pacman-TangNano9k` (GPL-3.0). Used `tangnano9k/src` (shared: hdmi, T80, video.v, ram.v,
   gowin_clkdiv) plus the `tangnano20k` top and PLLs (`pll_240m_20k.v`, 1024x576p, 47.8 MHz pixel clock).
2. ROMs: the owner's MAME `pacman.zip` holds the ten files harbaum needs (`pacman.6e/6f/6h/6j/5e/5f`,
   `82s123.7f`, `82s126.1m/3m/4a`). `scripts/make_roms.sh <folder>` runs `bin2v.py` on them -> `src/roms/*.v`
   (gitignored). Run bin2v with **bare file names** from the ROM folder: it names the Verilog module after
   the argument, so a path gives `module C:/...` and a syntax error.
3. Pins: `src/pacman.cst` = clock `H11` (27 MHz), HDMI as LVCMOS33D pairs, ESP32 SPI link `pmod_companion_*`,
   all copied from NanoApple2's Retrocade CST. Buttons/DualShock removed.
4. PLL: the Tang Nano 20K PLL files say `DEVICE = "GW2AR-18C"`; the Retrocade needs `"GW2A-18C"` (otherwise
   warning PA1003 and an undefined VCO setup).
5. Companion link: `mcu_spi.v` and `hid.v` copied unchanged from NanoApple2; new `sysctrl_arcade.v`
   (status, set-value, interrupts, menu XML) written from NanoApple2's `sysctrl.v`. Menu XML is gzip'd to
   `pacman_xml.hex` by `scripts/make_xml_hex.py` and read with `$readmemh`.
6. Inputs: `joystick0/1` bits 0 right, 1 left, 2 down, 3 up, 4..7 action buttons. **Select never reaches the core**:
   Companion uses it to open the OSD (`hid.c`, `sel_idx`). So: button A (0x10) = coin, B (0x20) = 1P start,
   X (0x40) = 2P start. (The earlier plan said Select = coin; that does not work.)
7. DIP switches: five `<list>` entries (ids C, L, B, D, G) -> `dip_a` = port 0x5080 (default 0xC9).

## Build (Gowin 1.9.11.03 Education)
`gw_sh build_retrocade.tcl` in `games/pacman`, about 65 s.
- SDC: the divided pixel clock net is renamed; constrain it with
  `create_clock -name clk_pixel ... [get_pins {clk_div_5/clkdiv_inst/CLKOUT}]`. Without it the pixel clock is
  unconstrained and Gowin reports only the SPI clock. `[get_nets {clk_pixel}]` fails (TA2003).
- Result: logic 4614/20736 (23%), BSRAM 20/46 (44%), clk_pixel 47.85 MHz constraint, Fmax 51.3 MHz.
- Reading timing: `impl/pnr/*_tr_content.html`, section "Max Frequency Summary".

## Board test over WiFi (no HDMI capture available to the agent)
- Core ID 00 -> Companion v2.2.9 reads the XML from the core, draws "Pac-Man" with `board_osd`,
  sets variables C/L/B/D/G, OSD Reset button toggles R (logged).
- The `ready` action never logged "Running action" (cause unknown); the XML therefore does not hold the game
  in reset at power-up.
- `INI: Error opening file` with a garbage name for core ID 0 (`inifile_read(NULL)` name) - settings are not
  saved yet. TODO in Companion.
- OSD overlay is not in the core yet, so the menu is visible only in the log.

## Open
- Visual check of picture and sound, coin/start with a USB pad.
- OSD overlay (`osd_u8g2.v` + hs/vs from the HDMI counters).
- Phase B: ROM from `.rom` file via `loader_sd_card.sv` ioctl.
