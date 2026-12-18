#!/usr/bin/env python3
"""Build invaders.rom (MRA layout) from the owner's MAME invaders.zip (or an extracted folder).
usage: make_invaders_rom.py <invaders.zip or folder> <out.rom>
Layout: invaders.h/g/f/e (4 x 2 KB) | 8 KB zero | 2 KB colour overlay map (from the MiSTer MRA) | mod byte 0.
ROM files are found by CRC32. Nothing is copied into git."""
import os, sys, zipfile, zlib
src, out = sys.argv[1], sys.argv[2]
roms = [('734f5ad8','invaders.h'),('6bfaca4a','invaders.g'),('0ccead96','invaders.f'),('14e538b0','invaders.e')]
found = {}
if os.path.isdir(src):
    for r, _, files in os.walk(src):
        for n in files:
            d = open(os.path.join(r, n), 'rb').read(); found['%08x' % (zlib.crc32(d) & 0xffffffff)] = d
else:
    z = zipfile.ZipFile(src)
    for i in z.infolist():
        if i.file_size: d = z.read(i); found['%08x' % (zlib.crc32(d) & 0xffffffff)] = d
blob = b''
for crc, name in roms:
    if crc not in found: sys.exit(f'missing {name} (crc {crc})')
    blob += found[crc]
blob += bytes(8192)
here = os.path.dirname(os.path.abspath(__file__))
blob += bytes.fromhex(open(os.path.join(here, 'invaders_color.hex')).read().strip())
blob += bytes(1)     # mod byte: 0 = Space Invaders
open(out, 'wb').write(blob)
print(out, len(blob), 'bytes')
