#!/usr/bin/env python3
"""Build centipede.rom (MRA order) from the owner's MAME centiped.zip (or an extracted folder).
usage: make_centipede_rom.py <centiped.zip or folder> <out.rom>
Layout: 4 x 2 KB program | 2 x 2 KB gfx | 256 byte PROM. Files are found by CRC32. Nothing is copied into git."""
import os, sys, zipfile, zlib
src, out = sys.argv[1], sys.argv[2]
order = [('c4d995eb','136001-407.d1'),('bcdebe1b','136001-408.e1'),('66d7b04a','136001-409.fh1'),('33ce4640','136001-410.j1'),
         ('880acfb9','136001-211.f7'),('b1397029','136001-212.hj7'),('6fa3093a','136001-213.p4')]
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
for crc, name in order:
    if crc not in found: sys.exit(f'missing {name} (crc {crc})')
    blob += found[crc]
open(out, 'wb').write(blob)
print(out, len(blob), 'bytes')
