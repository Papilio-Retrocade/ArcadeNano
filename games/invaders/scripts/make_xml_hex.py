#!/usr/bin/env python3
"""gzip -n the menu XML and write it one hex byte per line (what sysctrl_arcade.v reads)."""
import gzip, sys, io
src, dst = sys.argv[1], sys.argv[2]
raw = open(src, 'rb').read()
buf = io.BytesIO()
with gzip.GzipFile(fileobj=buf, mode='wb', mtime=0, compresslevel=9) as g:   # mtime 0 = like gzip -n
    g.write(raw)
data = buf.getvalue()
assert len(data) <= 2048, f"{len(data)} bytes does not fit the 2048 byte table"
open(dst, 'w', newline='\n').write(''.join(f"{b:02x}\n" for b in data))
print(f"{src}: {len(raw)} -> {len(data)} bytes gzip")
