"""Runtime side-data for the AGLS motion matcher (rewrite spec phase 4).

    python3 tools/agls/mm_runtime.py /path/to/AGLS

Reads what mm_data.py wrote (index.json, features.bin, schemas.json) and the
AGLS skeleton, and writes into game/art/third_party/agls/mm/ (gitignored):

  pca.bin    float32: per database, the rows projected on its first
             PCA_COMPONENTS principal components (UE PoseSearchMode default
             PCAKDTree, NumberOfPrincipalComponents 4)
  runtime.json
    pca:      {db: {byte, comps, mean[dims], basis[comps][dims]}}
    family:   {clip: glb family}   (agls_mmdb_<family>.glb, same rule as mm_data)
    ue_rest:  {bone: [[x axis], [y axis], [z axis]]}  UE component-space rest
              axes of the bones the schemas read by orientation (heading,
              bone_rot), in Godot body space (unit vectors)
"""
import glob, json, os, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, 'study'))
ZOMBIE = '--set=zombie' in sys.argv          # the zombie's set (mm_data.py --set=zombie)
ROOT = sys.argv[1] if len(sys.argv) > 1 else '/home/claude/agls'
CA = ROOT + '/Content/AdvancedLocomotionV4/CharacterAssets'
SK = CA + '/MannequinSkeleton/ALS_Mannequin_Skeleton.uasset'
OUT = os.path.join(HERE, '../../game/art/third_party/agls/mm' + ('_zombie' if ZOMBIE else ''))
PCA_COMPONENTS = 4


def qmat(q):
    x, y, z, w = q
    n = (x * x + y * y + z * z + w * w) ** 0.5 or 1.0
    x, y, z, w = x / n, y / n, z / n, w / n
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def to_body_dir(v):
    v = np.asarray(v, float)
    b = np.array([-v[0], v[2], -v[1]])
    return b / (np.linalg.norm(b) or 1.0)


def main():
    index = json.load(open(OUT + '/index.json'))
    schemas = json.load(open(OUT + '/schemas.json'))
    feats = open(OUT + '/features.bin', 'rb').read()
    pca, blobs, off = {}, [], 0
    for dn, d in sorted(index['dbs'].items(), key=lambda kv: kv[1]['byte']):
        n, k = d['rows'], d['dims']
        if n == 0:
            continue
        F = np.frombuffer(feats, np.float32, n * k, d['byte']).reshape(n, k).astype(np.float64)
        mean = F.mean(0)
        _, _, vt = np.linalg.svd(F - mean, full_matrices=False)
        c = min(PCA_COMPONENTS, vt.shape[0])
        basis = vt[:c]
        P = ((F - mean) @ basis.T).astype(np.float32)
        pca[dn] = {'byte': off, 'comps': c, 'mean': [round(float(x), 6) for x in mean],
                   'basis': [[round(float(x), 6) for x in row] for row in basis]}
        blobs.append(P.tobytes())
        off += P.nbytes
    with open(OUT + '/pca.bin', 'wb') as f:
        for b in blobs:
            f.write(b)

    files = {}
    for p in glob.glob(CA + '/**/*.uasset', recursive=True):
        files.setdefault(os.path.basename(p)[:-7], p)
    family = {}
    for nm in index['clips']:
        rel = os.path.relpath(files[nm], CA + '/AnimsMM').split(os.sep)
        family[nm] = 'zombie' if ZOMBIE else rel[0].lower() if not rel[0].startswith('..') else 'other'

    from upkg import read_skeleton
    bones = read_skeleton(SK)
    want = sorted({sc['bone'] for s in schemas.values() for sc in s['subchannels']
                   if sc['kind'] in ('heading', 'bone_rot')} | ({'neck_01', 'head'} if ZOMBIE else set()))   # (+ its LookAt nodes' axes)
    R = [None] * len(bones)
    rest = {}
    for i, b in enumerate(bones):
        r = qmat(b['rot'])
        R[i] = R[b['parent']] @ r if b['parent'] >= 0 else r
        if b['name'].lower() in want:
            rest[b['name'].lower()] = [list(map(float, to_body_dir(R[i][:, a]))) for a in range(3)]
    json.dump({'pca': pca, 'family': family, 'ue_rest': rest}, open(OUT + '/runtime.json', 'w'),
              separators=(',', ':'))
    print(len(pca), 'databases,', off, 'bytes of PCA rows;', len(family), 'clips;', 'rest axes for', list(rest))
    # how much of the variance 4 components keep (diagnostic)
    ev = []
    for dn, d in index['dbs'].items():
        if d['rows'] < 10:
            continue
        F = np.frombuffer(feats, np.float32, d['rows'] * d['dims'], d['byte']).reshape(d['rows'], d['dims'])
        s = np.linalg.svd(F - F.mean(0), compute_uv=False) ** 2
        ev.append(s[:PCA_COMPONENTS].sum() / s.sum())
    print('variance kept by %d components: median %.2f, min %.2f' % (PCA_COMPONENTS, np.median(ev), min(ev)))


if __name__ == '__main__':
    main()
