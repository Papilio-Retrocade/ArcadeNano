#!/usr/bin/env python3
"""Build scramble.rom (MRA order) from the owner's extracted MAME scramble zip.
usage: make_scramble_rom.py <folder with the extracted scramble files> <out.rom>
Files are found by CRC32. Nothing is copied into git."""
import os, sys, zlib
src, out = sys.argv[1], sys.argv[2]
cpu = [('b89207a1','2d'),('e9b4b9eb','2e'),('a1f14f4c','2f'),('591bc0d9','2h'),('22f11b6b','2j'),('705ffe49','2l'),('ea26c35c','2m'),('94d8f5e3','2p')]
order = [(c,n,1) for c,n in cpu] * 2 + [
 ('bcd297f0','ot1.5c',1), ('de7912da','ot2.5d',1), ('ba2fa933','ot3.5e',1), ('ba2fa933','ot3.5e',1),
 ('516e029e','5h',4), ('5f30311a','5f',4), ('4e3caeab','c01s.6e',1)]
found = {}
for r, _, files in os.walk(src):
    for n in files:
        d = open(os.path.join(r, n), 'rb').read()
        found['%08x' % (zlib.crc32(d) & 0xffffffff)] = d
blob = b''
for crc, name, rep in order:
    if crc not in found: sys.exit(f'missing {name} (crc {crc})')
    blob += found[crc] * rep
open(out, 'wb').write(blob)
print(out, len(blob), 'bytes')
