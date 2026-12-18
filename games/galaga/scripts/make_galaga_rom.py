#!/usr/bin/env python3
"""Build galaga.rom (MRA order, 43,008 bytes) from the owner's extracted MAME zips.
usage: make_galaga_rom.py <folder with extracted galaga/galagamw/galagamf/namco51/namco54 files> <out.rom>
Files are found by CRC32 (names differ between the parent set and the clones). Nothing is copied into git."""
import os, sys, zlib
src, out = sys.argv[1], sys.argv[2]
order = [  # (crc, name) as in "Galaga (Midway, Set 1).mra", index 0
 ('3ef0b053','3200a'), ('1b280831','3300b'), ('16233d33','3400c'), ('0aaf5c23','3500d'),   # cpu 1
 ('bc556e76','3600e'), ('b07f0aa4','3700g'),                                                # cpu 2, cpu 3
 ('ad447c80','2800l'), ('dd6f1afc','2700k'),                                                # gfx 2 (sprites)
 ('58b2f47c','2600j'), ('58b2f47c','2600j'),                                                # gfx 1 (background)
 ('c2f57ef8','51xx'), ('ee7357e0','54xx')]                                                  # namco mcus
found = {}
for r, _, files in os.walk(src):
    for n in files:
        d = open(os.path.join(r, n), 'rb').read()
        found['%08x' % (zlib.crc32(d) & 0xffffffff)] = d
blob = b''
for crc, name in order:
    if crc not in found: sys.exit(f'missing {name} (crc {crc})')
    blob += found[crc]
open(out, 'wb').write(blob)
print(out, len(blob), 'bytes')
