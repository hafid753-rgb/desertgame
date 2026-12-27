"""The parts of a long drawing as one row of pictures: join.py OUT_DIR part_dir ...   (parts overlap; they change over where they differ least)"""
import sys, os, glob, numpy as np, cv2
o = sys.argv[1]; parts = [{int(os.path.basename(f)[2:6]): f for f in glob.glob(d + "/a_*.png")} for d in sys.argv[2:]]; os.makedirs(o, exist_ok=True)
for f in glob.glob(o + "/a_*.png"): os.remove(f)
row = dict(parts[0])
for p in parts[1:]:
    both = sorted(set(row) & set(p)); d = {i: float(np.abs(cv2.imread(row[i]).astype(np.float32) - cv2.imread(p[i]).astype(np.float32)).mean()) for i in both}
    print("both have %s: they differ by %s of 255" % (both, ", ".join("%.2f" % d[i] for i in both))); at = min(d, key=d.get)
    row = {i: f for i, f in row.items() if i < at}; row.update({i: f for i, f in p.items() if i >= at}); print("change over at %d" % at)
n = max(row) + 1; gone = [i for i in range(n) if i not in row]; print(n, "pictures, missing:", gone)
for i, f in row.items(): os.link(f, o + "/a_%04d.png" % i)
