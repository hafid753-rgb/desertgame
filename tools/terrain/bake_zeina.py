"""Bake local map geometry. Run from repository root, see docs/TEVRAGH_ZEINA.md."""
import gzip
import json
import math
from pathlib import Path
import sys
import xml.etree.ElementTree as ET
import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates
from shapely import Polygon, LineString, box, union_all, constrained_delaunay_triangles

src = Path(sys.argv[1])
# Local tangent frame rotated to follow the hotel frontage. Local +X points WSW.
def local(lon, lat):
    e = (float(lon) + 15.983465) * 105840
    n = (float(lat) - 18.1083432) * 110687
    return (-.980581*e-.196116*n, 5.65+.196116*e-.980581*n)

def ring(p):
    return np.round(p.exterior.coords[:-1], 2).tolist()

def segments(g):
    return [g] if not hasattr(g, 'geoms') else list(g.geoms)

xml = ET.parse(src/'city.xml')
pts = {n.get('id'):local(n.get('lon'),n.get('lat')) for n in xml.findall('node')}
limit = box(-512,-512,512,512)
roads, areas, buildings, pitches, parking, walls = [], [], [], [], [], []
widths = dict(secondary=14.8, primary=16, tertiary=10, residential=7.2, service=5.2,
              unclassified=7, living_street=5, trunk=16, secondary_link=6, primary_link=6)
for w in xml.findall('way'):
    tags = {t.get('k'):t.get('v') for t in w.findall('tag')}
    line = [pts[n.get('ref')] for n in w.findall('nd')]
    id = int(w.get('id'))
    kind = tags.get('highway')
    if kind in widths:
        width = widths[kind]
        for seg in segments(LineString(line).intersection(limit)):
            if seg.length < 1: continue
            roads.append([id, kind, width, np.round(seg.coords,2).tolist()])
            areas.append(seg.buffer(width/2,quad_segs=4))
    if tags.get('barrier') == 'wall':
        for seg in segments(LineString(line).intersection(box(-250,-250,250,250))):
            if seg.length>2: walls.append(np.round(seg.coords,2).tolist())
    if len(line)<4 or line[0]!=line[-1]: continue
    p=Polygon(line).buffer(0)
    if p.area<12 or not limit.contains(p) or p.geom_type!='Polygon': continue
    if tags.get('building') and tags['building']!='no':
        buildings.append([id,p.simplify(.22),tags.get('building:levels','')])
    if tags.get('leisure')=='pitch': pitches.append([id,ring(p)])
    if tags.get('amenity')=='parking':
        parking.append([id,ring(p)])
        areas.append(p)
road=union_all(areas).intersection(limit).simplify(.05)
reserved=union_all([road,box(-32,-10,32,27)]+[Polygon(p) for i,p in pitches])
footprints=[]
for id,p,floors in buildings:
    if p.intersection(reserved).area>.14*p.area: continue
    footprints.append([id,ring(p),int(floors) if floors.isdigit() else 0])
# Microsoft detections fill gaps only. Do not double-place overlapping OSM structures.
occupied=union_all([reserved]+[Polygon(r) for _,r,_ in footprints])
for k,row in enumerate(gzip.open(src/'ms.gz','rt')):
    if '18.1' not in row: continue
    coords=json.loads(row)['geometry']['coordinates'][0]
    x,z=local(*coords[0])
    if max(abs(x),abs(z))>425: continue
    p=Polygon([local(*v) for v in coords])
    if p.is_valid and 25<p.area<3500 and not p.intersects(occupied):
        footprints.append([-k-1,ring(p),0])
# Surface heights. Smooth roof/pixel noise before sampling at 16 m intervals.
xyz=np.loadtxt(src/'dem.xyz')
nx=len(np.unique(xyz[:,0]))
raw=xyz[:,2].reshape(-1,nx)
dem=gaussian_filter(raw,1.25)
z,x=np.mgrid[-512:513:16,-512:513:16]
lon=(-.980581*x+.196116*(z-5.65))/105840-15.983465
lat=(-.196116*x-.980581*(z-5.65))/110687+18.1083432
heights=map_coordinates(dem,[(xyz[0,1]-lat)*3600,(lon-xyz[0,0])*3600],order=1)
fade=np.clip((np.hypot(x,z)-60)/80,0,1)
baseline=heights[32,32]
heights=(heights-baseline)*fade**2*(3-2*fade)
# Split at terrain cell diagonals so road triangles follow precisely the same planes.
roadmesh=[]
for i in range(-512,512,16):
    for j in range(-512,512,16):
        cell=box(i,j,i+16,j+16)
        if not road.intersects(cell): continue
        for corner in [(i+16,j),(i,j+16)]:
            tri=Polygon([(i,j),corner,(i+16,j+16)])
            for t in constrained_delaunay_triangles(road.intersection(tri)).geoms:
                if t.area>.003: roadmesh.append(ring(t))
data=dict(roads=roads,asphalt=roadmesh,buildings=footprints,pitches=pitches,parking=parking,
          heights=np.round(heights.ravel(),3).tolist(),walls=walls,
          credit='OpenStreetMap contributors, Microsoft Global ML Building Footprints (ODbL), Copernicus DEM GLO-30')
print({k:len(v) for k,v in data.items()},'MS',sum(i<0 for i,p,h in footprints),'datum / min / max',baseline,heights.min(),heights.max())
Path('game/shooter/zeina_map.json').write_text(json.dumps(data,separators=(',',':'))+'\n')
