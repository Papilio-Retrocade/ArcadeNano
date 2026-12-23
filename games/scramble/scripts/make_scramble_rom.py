#!/usr/bin/env python3
"""Build scramble.rom from the owner's MAME zip(s) or an extracted folder, using the game's rom-recipe.json.
usage: make_scramble_rom.py <zip or folder> [more zips/folders] <out.rom>
The recipe lists part names, sizes and CRC32; parts are found by CRC32. Nothing is copied into git."""
import os, sys
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(here, '..', '..', '..', 'scripts'))
import arcade_rom
if len(sys.argv) < 3: sys.exit(__doc__)
arcade_rom.main([sys.argv[0], os.path.join(here, '..', 'variants', 'scramble', 'rom-recipe.json'), *sys.argv[1:-1], '-o', sys.argv[-1]])
