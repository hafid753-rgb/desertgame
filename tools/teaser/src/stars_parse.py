"""d3-celestial JSON (BSD-3, (c) 2015 Olaf Frohn) -> cache/stars.npz"""
import json, sys, numpy as np
D, out = sys.argv[1], sys.argv[2]
def load(n): return json.load(open(D + "/" + n))
s = load("stars.8.json")["features"]; ra = np.array([f["geometry"]["coordinates"][0] for f in s], float); de = np.array([f["geometry"]["coordinates"][1] for f in s], float); mag = np.array([f["properties"]["mag"] for f in s], float)
bv = np.array([float(f["properties"].get("bv") or .6) for f in s]); ids = np.array([int(f["id"]) for f in s])
print(len(s), "stars; mag", mag.min(), mag.max(), "bv", bv.min(), bv.max())
def nm(h): i = np.where(ids == h)[0]; return (ra[i[0]], de[i[0]], mag[i[0]]) if len(i) else None
for h, n in ((11767, "Polaris"), (54061, "Dubhe"), (53910, "Merak"), (67301, "Alkaid"), (746, "Caph"), (3179, "Schedar"), (4427, "Gamma Cas"), (6686, "Ruchbah"), (8886, "Segin")): print(n, nm(h))
mw = load("mw.json")["features"]; rings = []; lev = []
for f in mw:
    g = f["geometry"]; polys = g["coordinates"] if g["type"] == "MultiPolygon" else [g["coordinates"]]
    for p in polys:
        for r in p: rings.append(np.array(r, float)); lev.append(f["id"])
print("milky way", [(f["id"], f["geometry"]["type"], len(f["geometry"]["coordinates"])) for f in mw], len(rings))
np.savez_compressed(out, ra=ra, de=de, mag=mag, bv=bv, ids=ids, rings=np.concatenate(rings), rlen=np.array([len(r) for r in rings]), lev=np.array(lev))
