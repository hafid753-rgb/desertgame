"""The Milky Way as it is: NASA/Goddard SVS "Deep Star Maps 2020" (svs.gsfc.nasa.gov/4851), drawn from 1.7 billion Gaia DR2 stars. Public domain;
credit: NASA/Goddard Space Flight Center Scientific Visualization Studio. Gaia DR2: ESA/Gaia/DPAC. Read here from the 16k cubemap in pyvista/data, galactic axes.

build(): cache/deep.npz: six faces split into light (the glow and its dust) and grain (single stars). view(M, f, W, H): both, through a lens."""
import sys, numpy as np, cv2
C = __file__.rsplit("/", 2)[0] + "/cache/"; SRC = __file__.rsplit("/", 2)[0] + "/dl/gaia16k/"
FACES = ("nz", "pz", "px", "nx", "py", "ny")


def build():
    from PIL import Image; Image.MAX_IMAGE_PIXELS = None; out = {}
    for n in FACES:
        a = np.asarray(Image.open(SRC + {"p": "pos", "n": "neg"}[n[0]] + n[1] + ".jpg").convert("RGB")); med = cv2.medianBlur(a, 5); g = cv2.GaussianBlur(np.minimum(a, cv2.add(med, (10, 10, 10, 0))).astype(np.float32), (0, 0), 1.6)      # the glow, single stars lifted out of it
        s = np.clip(a.astype(np.float32) - cv2.GaussianBlur(a.astype(np.float32), (0, 0), 7) - 3., 0, 255); out[n + "g"] = np.clip(g * 128 + .5, 0, 65535).astype(np.uint16); out[n + "s"] = s.astype(np.uint8); print(n, "glow", g.mean((0, 1)).round(1), "grain", s.mean((0, 1)).round(2), flush=True)
    np.savez(C + "deep.npz", **out)


_F = None
def faces():
    global _F
    if _F is None: z = np.load(C + "deep.npz"); _F = {k: z[k] for k in z.files}
    return _F


def look(d, what):
    """d: galactic unit vectors (..., 3): +x the galaxy's heart, +z its north pole"""
    F = faces(); x, y, z = d[..., 0], d[..., 1], d[..., 2]; ax, ay, az = np.abs(x), np.abs(y), np.abs(z); out = np.zeros(d.shape, np.float32)
    for n, m, u, v, w in (("nz", (x > 0) & (ax >= ay) & (ax >= az), -y, -z, ax), ("pz", (x <= 0) & (ax >= ay) & (ax >= az), y, -z, ax), ("px", (y > 0) & (ay > ax) & (ay >= az), x, -z, ay), ("nx", (y <= 0) & (ay > ax) & (ay >= az), -x, -z, ay), ("py", (z > 0) & (az > ax) & (az > ay), y, -x, az), ("ny", (z <= 0) & (az > ax) & (az > ay), y, x, az)):
        if not m.any(): continue
        ii, jj = np.where(m); a0, a1, b0, b1 = ii.min(), ii.max() + 1, jj.min(), jj.max() + 1; q = m[a0:a1, b0:b1]; t = np.maximum(w[a0:a1, b0:b1], 1e-6); I = F[n + what]; N = I.shape[0]
        s = cv2.remap(I, ((u[a0:a1, b0:b1] / t + 1) * N / 2 - .5).astype(np.float32), ((v[a0:a1, b0:b1] / t + 1) * N / 2 - .5).astype(np.float32), cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE).astype(np.float32); out[a0:a1, b0:b1][q] = s[q]
    return out / (128. * 255. if what == "g" else 255.)


def view(M, f, W, H, ss=1):
    """M: 3x3, camera axes (right, up, back) -> galactic; f: focal length in px. Returns glow, grain (H, W, 3), linear"""
    jj, ii = np.meshgrid((np.arange(W * ss) + .5) / ss, (np.arange(H * ss) + .5) / ss); r = np.stack([(jj - W / 2) / f, -(ii - H / 2) / f, -np.ones_like(jj)], -1).astype(np.float32); r /= np.linalg.norm(r, axis=-1, keepdims=True); d = r @ M.T.astype(np.float32); o = []
    for k in "gs": a = look(d, k); o.append(cv2.resize(a, (W, H), interpolation=cv2.INTER_AREA) if ss > 1 else a)
    return o


if __name__ == "__main__": build()
