import json
from courses import ROOT, yards

tile = json.loads((ROOT / 'v1/tiles/33_-85.json').read_text())
result = []
for key, name in [('w34772857','Alfred “Tup” Holmes'), ('w34772909','Chastain Park'), ('w34772849','Browns Mill')]:
    holes = [h for g in tile[key] for h in g['holes']]
    assert [h['number'] for h in holes] == list(range(1,19))
    for h in holes:
        origin = (h['tee']['lat'],h['tee']['lon'])
        distances = [yards(origin,h[k]) for k in ('front','green','back')]
        if not (50 < distances[0] < distances[1] < distances[2] < 700):
            print('Check',name,h['number'],distances)
    print(name,sum(h['par'] for h in holes), [round(yards((h['tee']['lat'],h['tee']['lon']),h['green'])) for h in holes])
    result.append(dict(name=name,id=key,holes=holes))
(ROOT.parent/'iOS/Atlanta.json').write_text(json.dumps(result,indent=2)+'\n')
