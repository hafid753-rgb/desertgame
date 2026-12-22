import sys,numpy as np
sys.path.insert(0,__import__("os").environ["FILM_WORK"] + "/gm/tools")
from cmp import raw
a=raw(sys.argv[1]); n=np.isnan(a[...,:3]).any(2); print("nan",int(n.sum()),"inf",int(np.isinf(a[...,:3]).any(2).sum()),"max",np.nanmax(np.where(np.isinf(a),0,a)[...,:3]).round(3), "body px mean", np.nanmean(a[355:362,418:430,:3],axis=(0,1)).round(4) if a.shape[1]==960 else "")
