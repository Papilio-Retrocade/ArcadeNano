#!/usr/bin/env python3
"""Build pacman.rom (25,376 bytes) from the owner's extracted MAME pacman zip.
usage: make_pacman_rom.py <folder with pacman.6e ... 82s126.3m> <out.rom>
Layout: 6e 6f 6h 6j (4 KB each, CPU), 5e 5f (4 KB each, tiles/sprites),
82s123.7f (32), 82s126.4a, 1m, 3m (256 each). Nothing is copied into git."""
import os, sys
src, out = sys.argv[1], sys.argv[2]
order = [('pacman.6e',4096),('pacman.6f',4096),('pacman.6h',4096),('pacman.6j',4096),
         ('pacman.5e',4096),('pacman.5f',4096),
         ('82s123.7f',32),('82s126.4a',256),('82s126.1m',256),('82s126.3m',256)]
blob = b''
for name, size in order:
    d = open(os.path.join(src, name), 'rb').read()
    if len(d) != size: sys.exit(f'{name}: {len(d)} bytes, expected {size}')
    blob += d
open(out, 'wb').write(blob)
print(out, len(blob), 'bytes')
