"""Build a compact, offline directory and seekable course pack from the pinned OSM extract."""
from courses import ROOT, load, yards
import json
from pathlib import Path

out = ROOT.parent / "iOS"
_, courses = load()
local = {c["id"]: c for c in json.loads((out/"Atlanta.json").read_text())}
count = 0
active = 0

def complete(h):
    return (all(h.get(k) for k in ("tee", "green"))
            and h.get("par") in range(2, 8) and isinstance(h.get("number"),int)
            and 20 < yards((h["tee"]["lat"], h["tee"]["lon"]),h["green"]) < 950)

def options(groups):
    holes = [h for g in groups for h in g["holes"]]
    if len(holes)==18 and [h.get('number') for h in holes]==list(range(1,19)) and all(map(complete,holes)):
        return [("",holes)]
    return [(g.get("label") or str(i+1),g["holes"]) for i,g in enumerate(groups)
            if len(g["holes"])==9 and all(map(complete,g["holes"])) and
            [h['number'] for h in g['holes']] in [list(range(1,10)), list(range(10,19))]]

with (out/"Courses.pack").open("wb") as pack,(out/"Courses.tsv").open("w") as index:
    for line in (ROOT/"courses.tsv").read_text().splitlines():
        key, lat, lon, _, name, *alt = line.split("\t")
        if key in local: continue
        variants=options(courses.get(key,[]))
        active+=bool(variants)
        for i,(label,holes) in enumerate(variants or [("",[])]):
            ident=key+("."+str(i) if label else "")
            title=name+(" · "+label if label else "")
            start=pack.tell()
            if holes:
                count+=1
                pack.write(json.dumps(dict(id=ident,name=title,holes=holes),separators=(',',':')).encode())
            print(ident,title,lat,lon,len(holes),start,pack.tell()-start," ".join(alt),sep="\t",file=index)
print(active+len(local),"playable listings,",count+len(local),"layouts")
