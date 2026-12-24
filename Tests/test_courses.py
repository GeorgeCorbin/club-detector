import unittest
from tools.courses import targets, yards


class Yardages(unittest.TestCase):
    def test_origin(self):
        self.assertEqual(yards((0, 0), dict(lat=0, lon=0)), 0)

    def test_equator(self):
        self.assertAlmostEqual(yards((0, 0), dict(lat=0, lon=0.001)), 121.60, places=1)

    def test_crossing(self):
        self.assertAlmostEqual(yards((0, 179.999), dict(lat=0, lon=-179.999)), 243.2, places=1)

    def test_partial(self):
        self.assertEqual(targets(dict(green=dict(lat=0, lon=0)), (0, 0)), {"approximate endpoint": 0})
        self.assertEqual(targets({}, (0, 0)), {})

    def test_invalid(self):
        with self.assertRaises(ValueError):
            yards((91, 0), dict(lat=0, lon=0))

    def test_behind_green(self):
        hole = {k: dict(lat=0, lon=i*0.001) for i, k in enumerate(["front","green","back"])}
        self.assertEqual(targets(hole, (0, 0.002)), {"front":243, "center":122, "back":0})
