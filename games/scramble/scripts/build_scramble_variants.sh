#!/bin/bash
# usage: build_scramble_variants.sh [scramble amidar frogger scobra]   (default: all four)
# Builds one bitstream per game from the same Scramble-family core. Each differs only in the menu XML
# (variants/<game>/menu.xml): name, default ROM /roms/arcade/<game>.rom and settings file arcade-<game>.ini.
# Output: impl/pnr/<game>_retrocade.bin
set -e
PY=$(command -v python3 >/dev/null && python3 -c "" 2>/dev/null && echo python3 || echo python)
here="$(cd "$(dirname "$0")" && pwd)"; game="$(dirname "$here")"
GW=${GW_SH:-/c/Gowin/Gowin_V1.9.11.03_Education_x64/IDE/bin/gw_sh}
vs=("$@"); [ ${#vs[@]} -eq 0 ] && vs=(scramble amidar frogger scobra)
cd "$game"
for v in "${vs[@]}"; do
  "$PY" -I scripts/make_xml_hex.py variants/$v/menu.xml src/misc/scramble_xml.hex
  VARIANT=$v "$GW" build_retrocade.tcl > build-$v.log 2>&1 || { echo "$v: build failed, see build-$v.log"; exit 1; }
  echo "$v: built impl/pnr/${v}_retrocade.bin"
done
"$PY" -I scripts/make_xml_hex.py variants/scramble/menu.xml src/misc/scramble_xml.hex   # leave the committed hex = scramble
