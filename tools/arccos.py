"""Convert a local Arccos Dashboard export into a private Yardage snapshot.

Run python3 tools/arccos.py "/path/to/Dashboard export" /private/history.yardage
The inputs are read-only. The output contains shot coordinates. Keep it outside Git.
"""
import argparse
import csv
import json
import math
import os
from collections import Counter
from datetime import datetime
from pathlib import Path
from tempfile import NamedTemporaryFile

SKILLS = {"driving": "driving", "approaching": "approach", "short": "short", "putting": "putting"}


def check(condition, message):
    if not condition:
        raise ValueError(message)


def table(root, name, *keys):
    """Require a unique join key. Never stack the dashboard and original exports."""
    result = {}
    with (root / (name + ".csv")).open(encoding="utf-8-sig", newline="") as f:
        for i, row in enumerate(csv.DictReader(f), 2):
            check(None not in row and None not in row.values(), f"{name} row {i}: malformed CSV")
            key = tuple(row[k].strip() for k in keys)
            check(all(key), f"{name} row {i}: missing ID")
            check(key not in result, f"{name} row {i}: duplicate key {key}")
            result[key] = row
    return result


def number(x):
    if x is None or x == "":
        return None
    value = float(x)
    check(math.isfinite(value), "Non-finite number")
    return value


def flag(x):
    if x is None or x == "":
        return None
    if x in ("True", "T"):
        return True
    if x in ("False", "F"):
        return False
    raise ValueError("Unrecognized flag")


def seconds(value):
    timestamp = datetime.fromisoformat(value.replace("Z", "+00:00"))
    check(timestamp.tzinfo is not None, "Timestamp lacks a UTC offset")
    return timestamp.timestamp()


def point(row, lat, lng):
    a, b = number(row[lat]), number(row[lng])
    if a is None and b is None:
        return None
    check(a is not None and b is not None and -90 <= a <= 90 and -180 <= b <= 180,
          f"Invalid coordinates in {lat}, {lng}")
    return [a, b]


def label(name):
    if name == "Pitching Wedge":
        return "PW"
    if name.endswith((" Iron", " Wood", " Hybrid")):
        return name.lower()
    return name


def equipment(row):
    check(row["club"].strip() and row["status"] in ("paired", "retired"), "Invalid equipment name or status")
    club = dict(id=row["clubId"], name=label(row["club"]), make=row["make"] or None,
                model=row["model"] or None, retired=row["status"] == "retired",
                smart=number(row["smartDist"]), low=number(row["smartLow"]),
                high=number(row["smartHigh"]), longest=number(row["longest"]),
                sg=number(row["sgPerShot"]), sgCount=int(row["sgShotCount"]) if row["sgShotCount"] else None,
                bias=number(row["biasYards"]))
    check(all(club[k] is None or 0 <= club[k] <= 2000 for k in ("smart", "low", "high", "longest")),
          "Invalid club yardage")
    return club


def event(row, sample):
    end = point(row, "endLat", "endLng")
    skill = SKILLS[row["sgaFacet"]] if row["sgaFacet"] else None
    recovery = flag(row["isRecovery"])
    check(recovery is not None, "Missing recovery flag")
    shot = dict(number=int(row["shotId"]), clubID=row["clubId"] or None,
                club=label(row["club"]), penalties=int(row["noOfPenalties"]), recovery=recovery,
                time=seconds(row["time"]) if row["time"] else None,
                skill=skill, subskill=row["sgaSubFacet"] or None,
                lie=row["startTerrain"] or None, endLie=row["endTerrain"] or None,
                yards=number(row["distanceYards"]), start=point(row, "startLat", "startLng"),
                end=end, sg=number(row["sga"]), toGreen=number(row["startDistanceToCGYards"]),
                # Missing last endpoints can yield a spurious distance to (0, 0).
                remaining=number(row["endDistanceToCGYards"]) if end else None)
    if sample:
        check(sample["clubId"] == row["clubId"], "Sample and shot equipment differ")
        shot.update(included=flag(sample["included"]), sampleSG=number(sample["sga"]),
                    sampleYards=number(sample["distYards"]))
        if shot["sg"] is not None and shot["sampleSG"] is not None:
            check(abs(shot["sg"] - shot["sampleSG"]) < 0.0001, "Sample and event SG disagree")
    check(shot["sg"] is None or abs(shot["sg"]) < 100, "Invalid shot SG")
    check(0 <= shot["penalties"] <= 100 and 0 <= shot["number"] <= 500, "Invalid shot count")
    check(all(shot.get(k) is None or 0 <= shot[k] <= 3000
              for k in ("yards", "sampleYards", "toGreen", "remaining")), "Invalid shot yardage")
    return shot


def verify_sg(shots, published, facets, scale=1):
    """Compare full precision shot sums with rounded source totals and facets."""
    for key, expected in [(None, published), *facets.items()]:
        if expected in ("", None):
            continue
        category = SKILLS[key] if key else None
        values = [s["sg"] for s in shots if category is None or s["skill"] == category]
        check(None not in values and abs(math.fsum(values) * scale - float(expected)) <= 0.00501,
              f"Strokes gained mismatch for {key or 'total'}")


def published_windows(root, rounds):
    dashboard = root / "Dashboard"
    goal_file = dashboard / "goalHandicap.json"
    goal = number(json.loads(goal_file.read_text())["goalHcp"]) if goal_file.exists() else None
    eligible = [r for r in rounds if not r["excluded"]]
    windows = []
    for path in sorted(dashboard.glob("player_*_rounds.json")):
        doc = json.loads(path.read_text())
        overview = doc["player"]["overview"]["data"]["overview"]
        history = overview["sgHistory"]
        count = len(history)
        matches = eligible[:count]
        check(count > 0 and count == overview["nRounds"] == len(matches)
              and {str(r["roundId"]) for r in history} == {r["id"] for r in matches},
              f"{path.name}: window does not match the latest eligible rounds")
        by_id = {r["id"]: r for r in matches}
        total = 0
        holes = 0
        for row in history:
            r = by_id[str(row["roundId"])]
            check(row["holes"] == len(r["holes"]), "Unexpected player window hole count")
            kept = [s for h in r["holes"] for s in h["shots"] if not s["recovery"]]
            verify_sg(kept, row["total"], row["facets"], 18 / len(r["holes"]))
            total += math.fsum(s["sg"] for s in kept)
            holes += len(r["holes"])
        check(math.isclose(holes / 18, overview["nRoundsEquiv"])
              and math.isclose(total * 18 / holes, overview["totalSg"], abs_tol=1e-7),
              f"{path.name}: player SG differs from hole-weighted non-recovery SG")
        pattern = doc["facets"]["approach"]["data"]["detail"]["approach"]["girPattern"]
        hits, attempts = pattern["gir"]["count"], pattern["totalHoles"]
        check(0 <= hits <= attempts, "Invalid approach GIR")
        windows.append(dict(count=count, approachHits=hits, approachAttempts=attempts, goal=goal,
                            roundIDs=[r["id"] for r in matches]))
    return sorted(windows, key=lambda w: w["count"])


def convert(root):
    root = Path(root)
    if (root / "Dashboard export").is_dir():
        root = root / "Dashboard export"
    sources = table(root, "Dashboard rounds", "roundId")
    check(sources, "No rounds")
    inventory = table(root, "Club inventory", "clubId")
    clubs = [equipment(row) for row in inventory.values()]
    rounds = {}
    holes = {}
    for (rid,), row in sources.items():
        excluded = flag(row["excludedFromStats"])
        check(excluded is not None, f"{rid}: missing round exclusion flag")
        rounds[rid] = dict(id=rid, courseID=row["courseId"], course=row["courseName"],
                           time=seconds(row["startTime"]), excluded=excluded, score=int(row["score"]),
                           par=int(row["par"]), holes=[])
        check(row["courseId"].strip() and row["courseName"].strip()
              and 0 <= rounds[rid]["time"] <= 4102444800, f"{rid}: invalid course or timestamp")
    for (rid, hid), row in table(root, "Hole statistics", "roundId", "holeId").items():
        par = int(row["par"])
        hole = dict(number=int(hid), par=par, score=int(row["strokes"]),
                    gir=flag(row["isGir"]), fairway=flag(row["isFairWay"]) if par > 3 else None,
                    upDown=flag(row["isUpDown"]) if flag(row["isUpDownChance"]) else None,
                    pin=point(row, "pinLat", "pinLng"), green=point(row, "greenCenter.lat", "greenCenter.lng"),
                    shots=[])
        check(1 <= hole["number"] <= 36 and 1 <= par <= 10 and 1 <= hole["score"] <= 100,
              f"{rid}, {hid}: invalid hole number, par or score")
        holes[rid, hid] = hole
        rounds[rid]["holes"].append(hole)
    keys = ("roundId", "holeId", "shotId")
    samples = table(root, "Smart Distance shots", *keys)
    counts = Counter()
    for key, row in table(root, "Shot statistics", *keys).items():
        shot = event(row, samples.pop(key, None))
        if shot["clubID"]:
            check((shot["clubID"],) in inventory, f"Unknown equipment on shot {key}")
            counts[shot["clubID"]] += 1
        holes[key[:2]]["shots"].append(shot)
    check(not samples, "Smart Distance sample missing from shot archive")
    for (cid,), row in inventory.items():
        if row.get("distinctShotsInArchive"):
            check(counts[cid] == int(row["distinctShotsInArchive"]), f"Equipment {cid}: shot count mismatch")
    for key, hole in holes.items():
        shots = hole["shots"]
        shots.sort(key=lambda s: s["number"])
        check(len({s["number"] for s in shots}) == len(shots), f"{key}: duplicate shot IDs")
        check(shots and sum(1 + s["penalties"] for s in shots) == hole["score"],
              f"{key}: hole score does not reconcile with shots and penalties")
        hole["putts"] = sum(s["skill"] == "putting" for s in shots)
    for rid, r in rounds.items():
        source = sources[rid,]
        played = r["holes"]
        played.sort(key=lambda h: h["number"])
        check(len(played) == len({h["number"] for h in played}) == int(source["noOfHoles"]) > 0
              and sum(h["score"] for h in played) == r["score"]
              and sum(h["par"] for h in played) == r["par"], f"{rid}: round totals do not reconcile")
        verify_sg([s for h in played for s in h["shots"]], source.get("sg.total"),
                  {k: source.get("sg.facets." + k) for k in SKILLS})
    # A par-3 tee does not offer a conventional fairway opportunity. Check
    # against the exported round-level driving counts when these are supplied.
    if (root / "Driving.csv").exists():
        for (rid,), row in table(root, "Driving", "roundId").items():
            opportunities = [h["fairway"] for h in rounds[rid]["holes"] if h["fairway"] is not None]
            check(sum(opportunities) == int(row["fwyHitCount"]) and len(opportunities) == int(row["fwyTotal"]),
                  f"{rid}: fairway opportunities do not reconcile")
    recent = sorted(rounds.values(), key=lambda r: r["time"], reverse=True)
    return dict(version=1, clubs=clubs, rounds=recent, windows=published_windows(root, recent))


def save(root, output):
    root, output = Path(root).resolve(), Path(output).resolve()
    check(output.suffix == ".yardage" and root not in output.parents, "Choose a .yardage file outside the source")
    check(Path(__file__).resolve().parents[1] not in output.parents, "Keep the private snapshot outside this repository")
    data = convert(root)
    payload = json.dumps(data, ensure_ascii=False, separators=(",", ":"), allow_nan=False).encode()
    check(len(payload) <= 64 * 1024**2, "Snapshot exceeds the app's size limit")
    with NamedTemporaryFile(dir=output.parent, delete=False) as f:
        try:
            f.write(payload)
            f.close()
            os.replace(f.name, output)
        finally:
            Path(f.name).unlink(missing_ok=True)
    return data


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    try:
        data = save(args.source, args.destination)
    except (OSError, KeyError, TypeError, ValueError, csv.Error) as exc:
        parser.error(str(exc))
    rounds = data["rounds"]
    holes = [h for r in rounds for h in r["holes"]]
    shots = [s for h in holes for s in h["shots"]]
    print(f"{len(rounds)} rounds ({sum(not r['excluded'] for r in rounds)} eligible), "
          f"{len(holes)} holes, {len(shots)} shots, {sum(s['penalties'] for s in shots)} penalties, "
          f"{len(data['clubs'])} clubs. Private snapshot includes locations.")
