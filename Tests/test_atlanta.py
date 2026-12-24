import json
import unittest
from tools.courses import ROOT, yards

class OfflineMap(unittest.TestCase):
    def test_all_holes(self):
        root = ROOT.parent / 'iOS'
        courses = json.loads((root/'Atlanta.json').read_text())
        maps = json.loads((root/'Geometry.json').read_text())
        self.assertEqual(len(courses), 3)
        for course in courses:
            layout = maps[course['id']]
            self.assertEqual(len(layout['lines']), 18)
            kinds = {x['kind'] for x in layout['layers']}
            self.assertTrue({'fairway','bunker','green','tee','water'} <= kinds)
            for layer in layout['layers']:
                if layer['kind'] not in ('stream','cartpath'):
                    self.assertEqual(layer['points'][0], layer['points'][-1])
            for hole in course['holes']:
                line = layout['lines'][str(hole['number'])]
                self.assertLess(yards(line[-1],hole['green']),35)
                self.assertLess(yards(line[0],hole['tee']),80)
                self.assertTrue(50 < yards(list(hole['tee'][k] for k in ['lat','lon']), hole['green']) < 700)
