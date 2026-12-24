"""Build offline course layers from OpenStreetMap map.json responses."""
import json, sys
from pathlib import Path
from courses import ROOT, yards
courses=json.loads((ROOT.parent/'iOS/Atlanta.json').read_text())
result={}
for course in courses:
    key=course['id']
    items=json.loads((Path(sys.argv[1])/('map'+key+'.json')).read_text())['elements']
    nodes={x['id']:[x['lat'],x['lon']] for x in items if x['type']=='node'}
    layers=[]
    lines={}
    for x in items:
        if x['type']!='way': continue
        t=x.get('tags',{})
        g=t.get('golf')
        if g=='hole':
            lines[t['ref']]=[nodes[n] for n in x['nodes']]
            continue
        if g=='water_hazard' or t.get('natural')=='water': g='water'
        elif t.get('waterway') in ['river','stream','ditch'] and 'tunnel' not in t: g='stream'
        elif t.get('natural')=='wood' or t.get('landuse')=='forest': g='wood'
        if g not in ('water','stream','wood','bunker','tee','green','fairway','cartpath'):continue
        pts=[nodes[n] for n in x['nodes']]
        if g not in ('cartpath','stream') and pts[0]!=pts[-1]:
            if g=='water':g='stream'
            else:continue
        layers.append(dict(kind=g,points=pts))
    ways={x['id']:x['nodes'] for x in items if x['type']=='way'}
    for r in items:
        if r['type']=='relation' and r.get('tags',{}).get('golf')=='fairway':
            rings={}
            for m in r['members']:
                ring=ways[m['ref']]
                assert ring[0]==ring[-1]
                rings.setdefault(m['role'],[]).append([nodes[n] for n in ring])
            assert len(rings['outer'])==1
            layers.append(dict(kind='fairway',points=rings['outer'][0],cutouts=rings.get('inner',[])))
    order=['wood','fairway','cartpath','stream','water','tee','green','bunker']
    layers.sort(key=lambda x:order.index(x['kind']))
    for h in course['holes']:
        line=lines[str(h['number'])]
        assert yards(line[-1],h['green'])<35 and yards(line[0],h['tee'])<80
    print(key,{k:sum(f['kind']==k for f in layers) for k in order})
    result[key]=dict(lines=lines,layers=layers)
(ROOT.parent/'iOS/Geometry.json').write_text(json.dumps(result,separators=(',',':'))+'\n')
