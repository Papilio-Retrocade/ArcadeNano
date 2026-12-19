#!/usr/bin/env python3
"""Build a Retrocade .rom for the Scramble-family core from a MiSTer MRA file and the owner's MAME zips.

usage: make_rom_from_mra.py <game.mra> <folder with the MAME zips (or extracted files)> <out.rom>

The .rom is 65536 bytes: the ROM stream of <rom index="0"> (parts in order, repeat counts, patches
applied) followed by zero padding, with the game byte of <rom index="1"> (the core's `mod`) in the
LAST byte (offset 0xFFFF). The Scramble wrapper reads that byte while loading and picks the game.
Files are found by CRC32, so zip names do not matter. Nothing from the MRA or the ROMs goes into git."""
import os, re, sys, zipfile, zlib
import xml.etree.ElementTree as ET

def main():
    mra, src, out = sys.argv[1], sys.argv[2], sys.argv[3]
    found = {}
    def add(data):
        found['%08x' % (zlib.crc32(data) & 0xffffffff)] = data
    for root, _, files in os.walk(src):
        for n in files:
            p = os.path.join(root, n)
            if n.lower().endswith('.zip'):
                try:
                    with zipfile.ZipFile(p) as z:
                        for i in z.infolist():
                            if not i.is_dir():
                                add(z.read(i))
                except zipfile.BadZipFile:
                    pass
            else:
                add(open(p, 'rb').read())

    tree = ET.parse(mra).getroot()
    rom0 = None; mod = 0
    for r in tree.iter('rom'):
        idx = r.get('index')
        if idx == '1':
            txt = ''.join(x.text or '' for x in r.iter('part')).split()
            mod = int(txt[0], 16)
        elif idx == '0':
            rom0 = r
    if rom0 is None:
        sys.exit('no <rom index="0"> in the MRA')

    blob = bytearray()
    patches = []
    for el in rom0:
        if el.tag == 'part':
            rep = int(el.get('repeat', '1'))
            crc = el.get('crc')
            if crc:
                crc = crc.lower().zfill(8)
                if crc not in found:
                    sys.exit(f"missing {el.get('name')} (crc {crc})")
                blob += found[crc] * rep
            else:
                blob += bytes(int(h, 16) for h in (el.text or '').split()) * rep
        elif el.tag == 'patch':
            off = int(el.get('offset'), 0)
            patches.append((off, bytes(int(h, 16) for h in (el.text or '').split())))
    for off, data in patches:
        if off + len(data) > len(blob):
            sys.exit(f'patch at {off:#x} is outside the ROM stream')
        blob[off:off + len(data)] = data

    if len(blob) > 0xFFFF:
        sys.exit(f'ROM stream is {len(blob)} bytes, does not fit below the game byte')
    img = bytes(blob) + bytes(0xFFFF - len(blob)) + bytes([mod])
    open(out, 'wb').write(img)
    print(f'{out}: ROM stream {len(blob)} bytes, game byte {mod}, total {len(img)} bytes, {len(patches)} patches')

main()
