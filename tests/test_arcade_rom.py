"""Tests for scripts/arcade_rom.py. Every byte here is made up (seeded noise); no ROM data is used or stored.
Run: python -I -m unittest discover -s tests   (from the repo root)"""
import glob, io, json, os, random, sys, tempfile, unittest, zipfile, zlib
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(ROOT, 'scripts'))
import arcade_rom


def noise(seed, n):
    return random.Random(seed).randbytes(n)


def crc(d):
    return '%08x' % (zlib.crc32(d) & 0xffffffff)


def fake_recipe():
    a, b, c = noise(1, 4096), noise(2, 2048), noise(3, 256)
    r = {'recipe_version': 1, 'game': 'fake', 'rom_file': 'fake.rom',
         'items': [
             {'type': 'part', 'name': 'a.bin', 'crc32': crc(a), 'size': 4096, 'repeat': 1},
             {'type': 'part', 'name': 'b.bin', 'crc32': crc(b), 'size': 2048, 'repeat': 2},
             {'type': 'literal', 'hex': 'aabb', 'repeat': 2},
             {'type': 'fill', 'size': 8, 'value': 0},
             {'type': 'part', 'name': 'c.prom', 'crc32': crc(c), 'size': 256, 'repeat': 1}],
         'patches': [{'offset': 0, 'hex': 'ff'}],
         'variant_byte': {'offset': 0x3FFF, 'value': 3}, 'size': 0x4000}
    return r, (a, b, c)


def write_zip(path, files):
    with zipfile.ZipFile(path, 'w') as z:
        for n, d in files.items():
            z.writestr(n, d)


class Build(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.r, (self.a, self.b, self.c) = fake_recipe()

    def tearDown(self):
        self.tmp.cleanup()

    def expected(self):
        body = bytearray(self.a + self.b * 2 + bytes.fromhex('aabb') * 2 + bytes(8) + self.c)
        body[0] = 0xff
        return bytes(body) + bytes(0x3FFF - len(body)) + b'\x03'

    def test_zip_by_crc_ignores_names(self):
        z = os.path.join(self.tmp.name, 'x.zip')
        write_zip(z, {'renamed1': self.a, 'weird/dir/two': self.b, 'z3': self.c})
        self.assertEqual(arcade_rom.build(self.r, [z]), self.expected())

    def test_two_zips_and_folder(self):
        z1, z2 = os.path.join(self.tmp.name, '1.zip'), os.path.join(self.tmp.name, '2.zip')
        write_zip(z1, {'a': self.a}); write_zip(z2, {'b': self.b})
        d = os.path.join(self.tmp.name, 'f'); os.makedirs(d)
        open(os.path.join(d, 'c'), 'wb').write(self.c)
        self.assertEqual(arcade_rom.build(self.r, [z1, z2, d]), self.expected())

    def test_missing_part_is_named(self):
        z = os.path.join(self.tmp.name, 'x.zip')
        write_zip(z, {'a': self.a, 'b': self.b})
        with self.assertRaises(SystemExit) as e:
            arcade_rom.build(self.r, [z])
        self.assertIn('c.prom', str(e.exception))

    def test_alt_crc_accepted(self):
        other = noise(9, 256)
        self.r['items'][-1]['alt'] = [crc(other)]
        z = os.path.join(self.tmp.name, 'x.zip')
        write_zip(z, {'a': self.a, 'b': self.b, 'c': other})
        out = arcade_rom.build(self.r, [z])
        self.assertEqual(len(out), 0x4000)
        self.assertIn(other, out)

    def test_wrong_size_rejected(self):
        self.r['items'][0]['size'] = 4000
        z = os.path.join(self.tmp.name, 'x.zip')
        write_zip(z, {'a': self.a, 'b': self.b, 'c': self.c})
        with self.assertRaises(SystemExit):
            arcade_rom.build(self.r, [z])

    def test_total_size_checked(self):
        self.r['size'] = 0x5000
        z = os.path.join(self.tmp.name, 'x.zip')
        write_zip(z, {'a': self.a, 'b': self.b, 'c': self.c})
        with self.assertRaises(SystemExit):
            arcade_rom.build(self.r, [z])


class RealRecipes(unittest.TestCase):
    """The committed recipes must be self-consistent (sizes add up); no ROM data needed."""
    def test_every_recipe_adds_up(self):
        files = glob.glob(os.path.join(ROOT, 'games', '**', 'rom-recipe.json'), recursive=True)
        self.assertGreaterEqual(len(files), 9)
        for f in files:
            r = arcade_rom.load_recipe(f)
            total = 0
            for it in r['items']:
                rep = it.get('repeat', 1)
                total += {'part': lambda: it['size'] * rep, 'literal': lambda: len(bytes.fromhex(it['hex'])) * rep,
                          'fill': lambda: it['size']}[it['type']]()
                if it['type'] == 'part':
                    self.assertRegex(it['crc32'], r'^[0-9a-f]{8}$', f)
            vb = r.get('variant_byte')
            if vb:
                self.assertLess(total, vb['offset'] + 1, f)
                total = vb['offset'] + 1
            self.assertEqual(total, r['size'], f)
            self.assertTrue(r['rom_file'].endswith('.rom'), f)

    def test_menu_xml_matches_recipe(self):
        import re
        for rf in glob.glob(os.path.join(ROOT, 'games', '**', 'rom-recipe.json'), recursive=True):
            r = arcade_rom.load_recipe(rf)
            d = os.path.dirname(rf)
            xmls = glob.glob(os.path.join(d, 'src', 'misc', '*.xml')) + glob.glob(os.path.join(d, 'menu.xml'))
            self.assertEqual(len(xmls), 1, rf)
            x = open(xmls[0], encoding='utf-8').read()
            self.assertIn(f'default="/roms/arcade/{r["rom_file"]}"', x, rf)
            ini = 'arcade-' + r['rom_file'][:-4] + '.ini'
            self.assertEqual(x.count(f'file="{ini}"'), 2, rf)
            self.assertIsNotNone(re.search(r'<config name="[^"]+" version="1">', x), rf)

    def test_xml_names_unique(self):
        import re
        names = set()
        for x in glob.glob(os.path.join(ROOT, 'games', '**', '*.xml'), recursive=True):
            m = re.search(r'<config name="([^"]+)"', open(x, encoding='utf-8').read())
            if m and 'dkong' not in x:
                self.assertNotIn(m.group(1), names, x)
                names.add(m.group(1))


if __name__ == '__main__':
    unittest.main()
