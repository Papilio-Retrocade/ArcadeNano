#!/usr/bin/env python3
"""Build dkong.rom (MiSTer MRA order) from the owner's MAME dkong.zip (or an extracted folder).
usage: make_dkong_rom.py <dkong.zip or folder> <out.rom>
Layout: 32 KB main (8 x 4 KB, doubled as in the MRA) at 0, gfx1 8 KB at 0x8000, gfx2 16 KB at 0xA000, sound 4 KB at 0xE000,
PROMs + padding to 0x10000, then 12 KB of walk/jump samples (dkong_wav.hex, from the MiSTer MRA) at 0x10000.
Files are found by CRC32. Nothing is copied into git."""
import os, sys, zipfile, zlib
src, out = sys.argv[1], sys.argv[2]
def part(crc, n=1): return [(crc, n)]
order = [('ba70b88b',1),('5ec461ec',1),('1c97d324',1),('b9005ac0',1)]*2          # c_5et c_5ct c_5bt c_5at twice
order += [('15e9c5e9',2),('12c8c95d',2)]                                        # v_3pt, v_5h_b, each twice
order += [('59f8054d',2),('672e4714',2),('feaa59ee',2),('20f2ef7e',2)]          # l_4m l_4n l_4r l_4s, each twice
order += [('45a4ed06',1),('4743fe92',1)]                                        # s_3i, s_3j
order += [('e273ede5',2),('d6412358',2),('b869b8f5',1)]                         # c-2k, c-2j, v-5e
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
for crc, n in order:
    if crc not in found: sys.exit('missing file with crc ' + crc)
    blob += found[crc] * n
blob += bytes(0x10000 - len(blob))
if len(blob) != 0x10000: sys.exit('layout error %d' % len(blob))
wav = bytes.fromhex(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'dkong_wav.hex')).read().strip())
blob += wav
open(out, 'wb').write(blob)
print(out, len(blob), 'bytes')
