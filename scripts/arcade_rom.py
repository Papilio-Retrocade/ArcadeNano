#!/usr/bin/env python3
"""Build a Retrocade arcade .rom from a games/<game>/rom-recipe.json and the owner's MAME zips.

usage: arcade_rom.py <recipe.json> <zip, folder, or several of them> -o <out.rom>
       arcade_rom.py <recipe.json> --check <zip or folder ...>     (report which parts are found, write nothing)

The recipe lists the parts in order (name, CRC32, size, repeat), literal bytes, patches, the final size and
the variant byte. Parts are found by CRC32 inside the zips (merged sets with sub-folders work, zip names do not matter)
or inside plain folders. A part may list "alt" CRCs of other sets that were verified to be interchangeable.
The recipes hold names, sizes and CRCs only. No ROM data is ever stored in git.

Importable: build(recipe, sources) -> bytes, find_parts(recipe, sources) -> (found, missing)."""
import json, os, sys, zipfile, zlib


def crc_hex(data):
    return '%08x' % (zlib.crc32(data) & 0xffffffff)


def load_recipe(path):
    with open(path, 'r', encoding='utf-8') as f:
        r = json.load(f)
    if r.get('recipe_version') != 1:
        raise SystemExit(f'{path}: unsupported recipe_version')
    return r


def scan_sources(sources):
    """Map crc32 -> bytes for every file in the given zips / folders / single files."""
    found = {}

    def add(data):
        found[crc_hex(data)] = data

    def add_zip(zf):
        for i in zf.infolist():
            if i.is_dir() or i.file_size == 0:
                continue
            add(zf.read(i))

    for s in sources:
        if os.path.isdir(s):
            for root, _, files in os.walk(s):
                for n in files:
                    p = os.path.join(root, n)
                    if n.lower().endswith('.zip'):
                        try:
                            with zipfile.ZipFile(p) as zf:
                                add_zip(zf)
                        except zipfile.BadZipFile:
                            pass
                    else:
                        with open(p, 'rb') as f:
                            add(f.read())
        elif zipfile.is_zipfile(s):
            with zipfile.ZipFile(s) as zf:
                add_zip(zf)
        else:
            with open(s, 'rb') as f:
                add(f.read())
    return found


def part_crcs(item):
    return [item['crc32'].lower()] + [c.lower() for c in item.get('alt', [])]


def find_parts(recipe, sources):
    have = scan_sources(sources)
    got, missing = {}, []
    for it in recipe['items']:
        if it['type'] != 'part':
            continue
        for c in part_crcs(it):
            if c in have:
                if len(have[c]) != it['size']:
                    raise SystemExit(f"{it['name']}: found {len(have[c])} bytes, recipe says {it['size']}")
                got[it['crc32'].lower()] = have[c]
                break
        else:
            if it['name'] not in [m[0] for m in missing]:
                missing.append((it['name'], it['crc32']))
    return got, missing


def build(recipe, sources):
    got, missing = find_parts(recipe, sources)
    if missing:
        raise SystemExit('missing: ' + ', '.join(f'{n} (crc {c})' for n, c in missing))
    blob = bytearray()
    for it in recipe['items']:
        rep = it.get('repeat', 1)
        if it['type'] == 'part':
            blob += got[it['crc32'].lower()] * rep
        elif it['type'] == 'literal':
            blob += bytes.fromhex(it['hex']) * rep
        elif it['type'] == 'fill':
            blob += bytes([it.get('value', 0)]) * it['size']
        else:
            raise SystemExit(f"unknown item type {it['type']}")
    for p in recipe.get('patches', []):
        data = bytes.fromhex(p['hex'])
        if p['offset'] + len(data) > len(blob):
            raise SystemExit(f"patch at {p['offset']:#x} is outside the ROM stream")
        blob[p['offset']:p['offset'] + len(data)] = data
    vb = recipe.get('variant_byte')
    size = recipe.get('size')
    if vb:
        if len(blob) > vb['offset']:
            raise SystemExit('ROM stream runs into the variant byte')
        blob += bytes(vb['offset'] - len(blob))
        blob.append(vb['value'])
    if size is not None and len(blob) != size:
        raise SystemExit(f"built {len(blob)} bytes, recipe says {size}")
    return bytes(blob)


def main(argv):
    out = None
    check = False
    args = []
    i = 1
    while i < len(argv):
        if argv[i] == '-o':
            out = argv[i + 1]; i += 2
        elif argv[i] == '--check':
            check = True; i += 1
        else:
            args.append(argv[i]); i += 1
    if len(args) < 2 or (not check and not out):
        sys.exit(__doc__)
    recipe = load_recipe(args[0])
    if check:
        got, missing = find_parts(recipe, args[1:])
        n = len([1 for it in recipe['items'] if it['type'] == 'part'])
        print(f"{recipe['game']}: {len(got)} of {len({it['crc32'] for it in recipe['items'] if it['type']=='part'})} distinct parts found")
        for name, crc in missing:
            print(f'  missing {name} (crc {crc})')
        sys.exit(1 if missing else 0)
    data = build(recipe, args[1:])
    with open(out, 'wb') as f:
        f.write(data)
    print(f"{out}: {len(data)} bytes ({recipe['game']})")


if __name__ == '__main__':
    main(sys.argv)
