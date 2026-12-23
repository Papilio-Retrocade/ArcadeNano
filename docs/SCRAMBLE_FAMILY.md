# Scramble family: Scramble, Amidar, Frogger, Super Cobra (one core, one bitstream per game)

**SD card (Dec 23 2026):** each game now has its own bitstream built from the same RTL (`scripts/build_scramble_variants.sh`; menu XML in `variants/<game>/menu.xml`). It starts the game from `/roms/arcade/<game>.rom` (`scramble`, `amidar`, `frogger`, `scobra`) and keeps its settings in `arcade-<game>.ini`. The `.rom` is built from `variants/<game>/rom-recipe.json` with `scripts/arcade_rom.py` (part names and CRC32 only; the MAME zips are yours). The text below describes the older single-bitstream flow; the `.rom` format has not changed.

One bitstream (`games/scramble`) runs the Konami/Stern Scramble hardware. The game is chosen by the `.rom` file,
like picking a cartridge: pick it in the on-screen menu or upload it with `/rom-load`. No ROMs are in this repo.

## Making a .rom
```
py -I games/scramble/scripts/make_rom_from_mra.py <game.mra> <folder with your MAME zips> <out.rom>
```
Use the MRA files from the MiSTer `Arcade-Scramble_MiSTer` repository (`releases/`). The script reads the part list,
repeat counts and patches (Frogger's bug-fix patches included), finds the files by CRC in your zips and writes a
65536-byte image. The **last byte (offset 0xFFFF) is the MiSTer `mod` byte** (0 Scramble, 1 Amidar, 2 Frogger,
3 Super Cobra). The wrapper reads it while loading, clears it at the start of every load (so an old 57376-byte
`scramble.rom` still means Scramble), and sets the hardware variant. Other `mod` values of the same core
(Moon War, Anteater, ...) need their own button mapping in `top.sv` before they will play properly.

## DIP switches
The menu has one generic list per option; the core turns it into the DIP bit layout of the loaded game
(bits as in the MRAs). Settings are read by the game at reset, so press Reset (or reload the ROM) after changing one.

| Option | Scramble | Amidar | Frogger | Super Cobra |
|---|---|---|---|---|
| Coinage | 1c/1cr .. 1c/4cr | 1c/1cr, 2c/1cr | 1c/1cr, 2c/1cr | free, 1c/1cr, 2c/1cr, 4c/3cr |
| Lives | 3 / 4 / 5 / 255 | 3 / 4 / 5 / 255 | **3 / 5 / 7** / 256 (the MRA labels say 3/4/5; the real DIP is 3/5/7, seen on the board) | 3 or 4 (setting 4 and up = 4) |
| Cabinet | yes | yes | yes | yes |
| Amidar bonus | - | 30K 70K / 50K 80K | - | - |
| Cobra continue | - | - | - | no / 4 times |

Options a game does not have are ignored; coinage choices a game does not have fall back to 1 coin 1 credit.

## Checked on the board (Dec 18 2026)
Frogger, Amidar and Super Cobra boot and draw correctly, rotated upright; Frogger and Amidar play from the keyboard
(coin 5, start 1). Frogger's Lives setting takes effect after a reset. Not yet checked: sound on all four games,
controller play, the other DIP options, Super Cobra gameplay.

## Sound and controls (Dec 19 2026)
Sound: the core's 10-bit unsigned output is now low-pass filtered, DC-blocked, amplified and held stable across to
the HDMI clock before it goes out; before this the Scramble family was silent on HDMI. Confirmed by ear on Scramble.

Gamepad (Xbox pad over Bluetooth; the Companion firmware turns Y, LB and RB into D-pad directions, so they cannot be
used): View/Select = coin, left stick click or B = 1P start, right stick click = 2P start, A = bomb, X = laser.
Keyboard: 5 coin, 1/2 start, Space laser, Z bomb, arrows move.

The laser is a stream of single-pixel dots (the shell hardware draws 1 pixel). The original core adds only a
half-intensity value for them, the same as the background stars, so on HDMI they were nearly invisible; the shell is now
drawn at full intensity in `core/scramble_video.vhd`. Gameplay was never affected (lasers were destroying enemies).
