"""Small synthetic dashboard fixtures. No player data or credentials required."""
import csv
import json
import tempfile
import unittest
from pathlib import Path

from tools import arccos


class ArccosTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name) / "Dashboard export"
        self.dashboard = self.root / "Dashboard"
        self.dashboard.mkdir(parents=True)
        self.output = Path(temp.name) / "snapshot.yardage"
        self.club = dict(clubId="A", club="Putter", make="Example", model="", status="paired",
                         smartDist="", smartLow="", smartHigh="", longest="", sgPerShot=0.12,
                         sgShotCount=2, biasYards="")
        self.round = dict(roundId="R", courseId="C", courseName="Links, West", noOfHoles=1,
                          startTime="2025-05-01T15:30:00Z", score=4, par=3, excludedFromStats=False)
        self.hole = dict(roundId="R", holeId=11, par=3, strokes=4, isGir=False, isFairWay=False,
                         isUpDownChance=True, isUpDown=False, pinLat=10, pinLng=-10,
                         **{"greenCenter.lat": 10, "greenCenter.lng": -10})
        self.shot = dict(roundId="R", holeId=11, shotId=1, clubId="A", club="Putter",
                         noOfPenalties=2, isRecovery=True, sga=-1.25, sgaFacet="short",
                         sgaSubFacet="sand", startTerrain="rough", endTerrain="green",
                         distanceYards=12.5, startLat=10.001, startLng=-10, endLat=10, endLng=-10,
                         startDistanceToCGYards=14, endDistanceToCGYards=1.5, time="2025-05-01T15:30:05Z")
        self.last = dict(self.shot, shotId=4, noOfPenalties=0, isRecovery=False, sga=0.5,
                         sgaFacet="putting", sgaSubFacet="", startTerrain="green",
                         endLat="", endLng="", endDistanceToCGYards=9999999)
        self.sample = dict(roundId="R", holeId=11, shotId=1, clubId="A", included=False,
                           distYards=12.543, sga="")
        self.write("Club inventory", self.club, dict(self.club, clubId="B", status="retired"))
        self.write("Dashboard rounds", self.round)
        self.write("Hole statistics", self.hole)
        self.write("Shot statistics", self.last, self.shot)
        self.write("Smart Distance shots", self.sample)

    def write(self, name, *rows):
        with (self.root / f"{name}.csv").open("w", encoding="utf-8-sig", newline="") as f:
            writer = csv.DictWriter(f, fieldnames=rows[0].keys())
            writer.writeheader()
            writer.writerows(rows)

    def test_conversion_preserves_measurement_and_sample_scopes(self):
        arccos.save(self.root, self.output)
        data = json.loads(self.output.read_bytes())
        self.assertEqual(data["version"], 1)
        self.assertEqual([c["retired"] for c in data["clubs"]], [False, True])
        r = data["rounds"][0]
        self.assertEqual(r["course"], "Links, West")
        h = r["holes"][0]
        self.assertEqual((h["number"], h["putts"], h["score"]), (11, 1, 4))
        self.assertIsNone(h["fairway"])
        self.assertIs(h["upDown"], False)
        first, last = h["shots"]
        self.assertEqual([first["number"], last["number"]], [1, 4])
        self.assertEqual(first["time"] - r["time"], 5)
        self.assertEqual(first["sg"], -1.25)
        self.assertEqual(first["lie"], "rough")
        self.assertEqual(first["subskill"], "sand")
        self.assertIsNone(first["sampleSG"])
        self.assertIs(first["included"], False)
        self.assertEqual((first["yards"], first["sampleYards"]), (12.5, 12.543))
        self.assertIsNone(last.get("included"))
        self.assertIsNone(last["end"])
        self.assertIsNone(last["remaining"])

    def test_player_window_filters_before_normalizing(self):
        newer = dict(self.round, roundId="S", startTime="2025-06-01T15:30:00Z", excludedFromStats=True)
        self.write("Dashboard rounds", self.round, newer)
        self.write("Hole statistics", self.hole, dict(self.hole, roundId="S"))
        self.write("Shot statistics", self.shot, self.last,
                   dict(self.shot, roundId="S"), dict(self.last, roundId="S"))
        history = [dict(roundId="R", holes=1, total=9, facets={"putting": 9, "short": 0})]
        overview = dict(nRounds=1, nRoundsEquiv=1/18, totalSg=9, sgHistory=history)
        gir = dict(gir={"count": 0}, totalHoles=1)
        doc = {"player": {"overview": {"data": {"overview": overview}}},
               "facets": {"approach": {"data": {"detail": {"approach": {"girPattern": gir}}}}}}
        path = self.dashboard / "player_1_rounds.json"
        path.write_text(json.dumps(doc))
        (self.dashboard / "goalHandicap.json").write_text('{"goalHcp": -5}')
        result = arccos.convert(self.root.parent)
        self.assertEqual([r["excluded"] for r in result["rounds"]], [True, False])
        self.assertEqual(result["windows"], [dict(count=1, approachHits=0, approachAttempts=1, goal=-5, roundIDs=["R"])])
        history[0]["roundId"] = "S"
        path.write_text(json.dumps(doc))
        with self.assertRaisesRegex(ValueError, "eligible"):
            arccos.convert(self.root)

    def test_duplicate_shot_cannot_replace_previous_file(self):
        self.output.write_bytes(b"prior snapshot")
        self.write("Shot statistics", self.last, self.shot, self.last)
        with self.assertRaisesRegex(ValueError, "duplicate"):
            arccos.save(self.root, self.output)
        self.assertEqual(self.output.read_bytes(), b"prior snapshot")

    def test_score_mismatch_and_unlinked_sample(self):
        self.write("Shot statistics", self.shot)
        with self.assertRaisesRegex(ValueError, "score"):
            arccos.convert(self.root)
        self.write("Smart Distance shots", dict(self.sample, shotId=8))
        with self.assertRaisesRegex(ValueError, "missing from shot archive"):
            arccos.convert(self.root)

    def test_fairway_opportunities_use_par(self):
        self.write("Driving", dict(roundId="R", fwyHitCount=0, fwyTotal=0))
        self.assertIsNone(arccos.convert(self.root)["rounds"][0]["holes"][0]["fairway"])
        self.write("Driving", dict(roundId="R", fwyHitCount=0, fwyTotal=1))
        with self.assertRaisesRegex(ValueError, "fairway"):
            arccos.convert(self.root)

    def test_invalid_values_and_source_protection(self):
        for change in [dict(startLat=-100), dict(isRecovery="Maybe"), dict(distanceYards="nan")]:
            with self.subTest(change=change), self.assertRaises(ValueError):
                arccos.event(dict(self.shot, **change), None)
        with self.assertRaisesRegex(ValueError, "outside the source"):
            arccos.save(self.root, self.root / "snapshot.yardage")
