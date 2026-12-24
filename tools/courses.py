"""Offline lookup and horizontal distances to fixed mapped green targets."""
import argparse
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / ".data"
CREDIT = "© OpenStreetMap contributors • ODbL 1.0 • https://www.openstreetmap.org/copyright"


def point(lat, lon):
    if not (-90 <= lat <= 90 and -180 <= lon <= 180):
        raise ValueError("Invalid GPS position")
    return math.radians(lat), math.radians(lon)


def yards(origin, target):
    a, b = point(*origin)
    c, d = point(target["lat"], target["lon"])
    h = math.sin((a-c)/2)**2 + math.cos(a)*math.cos(c)*math.sin((b-d)/2)**2
    return 2 * 6371008.8 * math.asin(min(1, math.sqrt(h))) / 0.9144


def targets(hole, origin):
    complete = all(hole.get(k) for k in ("front", "green", "back"))
    keys = ("front", "green", "back") if complete else ("green",)
    return {("center" if complete else "approximate endpoint") if k == "green" else k:
            round(yards(origin, hole[k])) for k in keys if hole.get(k)}


def load():
    catalog = {}
    for line in (ROOT / "courses.tsv").read_text().splitlines():
        k, lat, lon, flag, *names = line.split("\t")
        catalog[k] = " / ".join(dict.fromkeys(filter(None, names)))
    courses = {}
    for tile in (ROOT / "v1/tiles").glob("*.json"):
        courses.update(json.loads(tile.read_text()))
    return catalog, courses


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("query", nargs="?", help="course name fragment or exact ID")
    p.add_argument("--nine", type=int, help="1-based group index")
    p.add_argument("--hole", type=int)
    p.add_argument("--gps", nargs=2, type=float, metavar=("LAT", "LON"))
    args = p.parse_args()
    print(CREDIT)
    if not (ROOT / "courses.tsv").exists():
        p.error("Run bash tools/fetch.sh first")
    names, courses = load()
    if not args.query:
        holes = [h for groups in courses.values() for g in groups for h in g["holes"]]
        full = sum(all(h.get(k) for k in ("front", "green", "back")) for h in holes)
        print(f"{len(names)} listings, {len(courses)} with hole records, {len(holes)} holes, {full} with all three targets")
        return
    if args.query not in names:
        matches = [k for k,v in names.items() if args.query.casefold() in v.casefold()]
        if not matches:
            p.error("No course found in this snapshot")
        for k in matches:
            print(k, names[k], sum(len(g['holes']) for g in courses.get(k, [])), "mapped holes")
        return
    groups = courses.get(args.query, [])
    if not groups:
        p.error("Course listed without hole geometry")
    print(names[args.query])
    if args.nine is None and args.hole is None:
        for i,g in enumerate(groups, 1):
            print(i, g.get("label"), "holes", [h.get("number") for h in g["holes"]])
        return
    if not args.nine or not 1 <= args.nine <= len(groups) or not args.hole:
        p.error("Select both --nine INDEX and --hole NUMBER")
    holes = [h for h in groups[args.nine-1]["holes"] if h.get("number")==args.hole]
    if len(holes)!=1:
        p.error("Missing or ambiguous hole")
    h = holes[0]
    origin = args.gps or (h["tee"]["lat"], h["tee"]["lon"])
    try:
        result = targets(h, origin)
    except ValueError as e:
        p.error(str(e))
    if not result:
        p.error("Missing green")
    print("From supplied GPS" if args.gps else "Demo from mapped tee", "• straight-line yards", result)


if __name__ == "__main__":
    main()
