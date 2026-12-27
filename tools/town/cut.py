"""The larger town's map, once, from open data to the game's metres:
python3 cut.py <folder with building, segment, place .geojson and dem.tif> -> map.json
In: Overture Maps (OpenStreetMap, Google and Microsoft outlines) and the
Copernicus GLO-30 heights. Out: the metres of the ruined city
(tools/ruins/city.py, "the right way round"): the hotel at 0, 0; the
town's grid along x and z; lengths in decimetres.
(c) OpenStreetMap contributors, Overture Maps Foundation, ODbL 1.0; includes
modified Copernicus data."""
import json
import math
import os
import sys

import numpy as np
import shapely
from shapely.geometry import shape

LAT, LON = 18.1083432, -15.983465
BOX = (-15.99825, 18.10118, -15.9559, 18.1300)              # west, south, east, north: the square the player asked for
KX, KY = 111320 * math.cos(math.radians(LAT)), 110700.0
WIDE = dict(trunk=13.0, primary=12.0, secondary=10.0, tertiary=8.0, unclassified=6.5, residential=6.0, service=4.0, track=3.5)


def place(lon, lat):
    x, y = (np.asarray(lon) - LON) * KX, (np.asarray(lat) - LAT) * KY
    return 0.9809 * x + 0.1961 * y, 0.1962 * x - 0.9805 * y + 5.65


def back(X, Z):
    Z = np.asarray(Z) - 5.65
    d = 0.9809 * -0.9805 - 0.1961 * 0.1962
    return (-0.9805 * X - 0.1961 * Z) / d / KX + LON, (-0.1962 * X + 0.9809 * Z) / d / KY + LAT


if __name__ == '__main__':
    import cv2
    src = sys.argv[1]
    load = lambda n: json.load(open(os.path.join(src, n + '.geojson')))['features']
    turn = lambda g: shapely.transform(shapely.force_2d(g), lambda c: np.stack(place(c[:, 0], c[:, 1]), 1))
    dm = lambda c: np.round(np.asarray(c)[:, :2] * 10).astype(int).reshape(-1).tolist()
    m = 0.0008
    frame = shapely.box(BOX[0] - m, BOX[1] - m, BOX[2] + m, BOX[3] + m)
    homes, roads, places = [], [], []
    for b in load('building'):
        g = shape(b['geometry'])
        if not frame.contains(g.centroid):
            continue
        g = turn(g).buffer(0)
        g = max(g.geoms, key=lambda q: q.area) if g.geom_type == 'MultiPolygon' else g
        if g.geom_type != 'Polygon' or g.area < 8:
            continue
        p = b['properties']
        homes.append([int(p['id'].replace('-', '')[:7], 16), int(p.get('num_floors') or 0), p.get('class') or p.get('subtype') or '', (p.get('names') or {}).get('primary') or '', dm(g.simplify(0.2).exterior.coords[:-1])])
    for s in load('segment'):
        g, p = shape(s['geometry']).intersection(frame), s['properties']
        if p.get('class') in WIDE:
            for q in (g.geoms if hasattr(g, 'geoms') else [g]):
                if q.geom_type == 'LineString' and not q.is_empty:
                    roads.append([p['class'], WIDE[p['class']], (p.get('names') or {}).get('primary') or '', dm(turn(q).coords)])
    for q in load('place'):
        g, p = shape(q['geometry']), q['properties']
        if frame.contains(g) and (p.get('confidence') or 0) > 0.4:
            x, z = place(g.x, g.y)
            places.append([(p.get('names') or {}).get('primary') or '', p.get('basic_category') or '', round(float(x), 1), round(float(z), 1)])
    # the ground: a surface model sees roofs, so only its broad shape is kept
    dem = cv2.imread(os.path.join(src, 'dem.tif'), cv2.IMREAD_UNCHANGED).astype(np.float32)
    n = dem.shape[0]
    low = cv2.erode(cv2.GaussianBlur(dem, (0, 0), 0.8), np.ones((3, 3)))
    low = cv2.GaussianBlur(low, (0, 0), 3.5)
    x0, z0, step, nx, nz = -1700, -2700, 32, 160, 128
    gx, gz = np.meshgrid(x0 + np.arange(nx) * step, z0 + np.arange(nz) * step)
    lon, lat = back(gx, gz)
    H = cv2.remap(low, ((lon + 16) * dem.shape[1] - 0.5).astype(np.float32), ((19 - lat) * n - 0.5).astype(np.float32), cv2.INTER_LINEAR)
    lon, lat = back(np.array(0.0), np.array(0.0))
    zero = float(cv2.remap(low, np.float32([[(lon + 16) * dem.shape[1] - 0.5]]), np.float32([[(19 - lat) * n - 0.5]]), cv2.INTER_LINEAR)[0, 0])
    out = dict(credit='(c) OpenStreetMap contributors, Overture Maps Foundation (ODbL 1.0); modified Copernicus GLO-30 data', homes=homes, roads=roads, places=places,
               ground=dict(x0=x0, z0=z0, step=step, nx=nx, nz=nz, cm=np.round((H - zero) * 100).astype(int).reshape(-1).tolist()))
    f = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'map.json')
    json.dump(out, open(f, 'w'), ensure_ascii=False, separators=(',', ':'))
    print(len(homes), 'buildings', len(roads), 'roads', len(places), 'places; ground %.1f .. %.1f m' % ((H - zero).min(), (H - zero).max()), os.path.getsize(f) // 1024, 'KB')
