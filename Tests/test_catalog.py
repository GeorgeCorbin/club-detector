import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]/"iOS"


class DirectoryTests(unittest.TestCase):
    def test_directory(self):
        ids = {c['id'] for c in json.loads((ROOT/'Atlanta.json').read_text())}
        playable = {}
        with (ROOT/'Courses.pack').open('rb') as pack:
            for row in (ROOT/'Courses.tsv').read_text().splitlines():
                ident, name, lat, lon, count, start, size, *_ = row.split('\t')
                self.assertNotIn(ident, ids)
                ids.add(ident)
                self.assertEqual(int(start), pack.tell())
                if count == '0':
                    self.assertEqual(int(size), 0)
                    continue
                course = json.loads(pack.read(int(size)))
                self.assertEqual((course['id'], course['name']), (ident, name))
                holes = course['holes']
                self.assertIn(len(holes), (9,18))
                self.assertEqual(int(count), len(holes))
                for hole in holes:
                    self.assertTrue(2 <= hole['par'] <= 7)
                    for k in ['tee','green','front','back']:
                        if k in ['front','back'] and not hole.get(k):
                            continue
                        self.assertTrue(-90 <= hole[k]['lat'] <= 90)
                        self.assertTrue(-180 <= hole[k]['lon'] <= 180)
                playable[ident] = len(holes)
            self.assertFalse(pack.read(1))
        self.assertEqual(playable['w25587469'], 18)
        self.assertEqual(playable['w34772896'], 18)
        self.assertIn(9, playable.values())
