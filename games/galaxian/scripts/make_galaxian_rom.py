#!/usr/bin/env python3
"""Build galaxian.rom (MRA order, 24,608 bytes) from the owner's extracted MAME galaxian zip.
usage: make_galaxian_rom.py <folder with the extracted galaxian files> <out.rom>
Files are found by CRC32. Nothing is copied into git."""
import os, sys, zlib
src, out = sys.argv[1], sys.argv[2]
order = [  # (crc, name) as in "Galaxian (Namco, Set 1).mra", index 0
 ('745e2d61','galmidw.u'), ('9c999a40','galmidw.v'), ('b5894925','galmidw.w'), ('6b3ca10b','galmidw.y'),
 ('1b933207','7l'), ('1b933207','7l'), ('1b933207','7l'), ('1b933207','7l'),
 ('39fb43a4','1h.bin'), ('39fb43a4','1h.bin'),
 ('7e3f56a2','1k.bin'), ('7e3f56a2','1k.bin'),
 ('c3ac9467','6l.bpr')]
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
