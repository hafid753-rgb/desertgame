"""CMU clip -> control signals in the boy's space (faces -Y, z up, his size)."""
import sys, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); import bvh, rig as R
C = __file__.rsplit("/", 2)[0] + "/cache/bvh/"; M = np.array([[1., 0, 0], [0, 0, -1], [0, 1, 0]])


def load(name, t0, t1, fps=24, rg=None, tref=None):
    b = bvh.read(C + name + ".bvh"); n = b["names"]; k = lambda s: n.index(s); fr = np.arange(int(t0 / b["dt"]), min(int(t1 / b["dt"]), len(b["M"]))); X, G = bvh.fk(b, fr); X = X @ M.T; G = M @ G @ M.T; t = fr * b["dt"]
    i0 = np.argmin(abs(t - (t1 if tref is None else tref))); hl = X[i0, k("LeftUpLeg")] - X[i0, k("RightUpLeg")]; a = np.arctan2(hl[1], hl[0]); Z = R.aa([0, 0, 1], -a); X = X @ Z.T; G = Z @ G; G = G @ Z.T if False else G                              # his left on +X
    rg = rg or R.Rig(); src = np.linalg.norm(X[i0, k("LeftUpLeg")] - X[i0, k("LeftLeg")]) + np.linalg.norm(X[i0, k("LeftLeg")] - X[i0, k("LeftFoot")]); s = sum(rg.L["legL"]) / src; X = X * s
    o = (X[i0, k("LeftFoot")] + X[i0, k("RightFoot")]) / 2; o[2] = min(X[i0, k("LeftFoot")][2], X[i0, k("RightFoot")][2]) - rg.j("foot.L")[2]; X = X - o
    # heading removed from the rotations: clip zero pose faces +z (BVH) = -Y here
    H = R.aa([0, 0, 1], -a); out = dict(t=t, X=X, n=n, k=k, pelvis=(X[:, k("LeftUpLeg")] + X[:, k("RightUpLeg")]) / 2, pelvis_R=G[:, k("Hips")], chest_R=G[:, k("Spine1")], head_R=G[:, k("Head")], scale=s)
    for sd, nm in (("L", "Left"), ("R", "Right")):
        out["foot" + sd] = X[:, k(nm + "Foot")]; out["foot%s_R" % sd] = G[:, k(nm + "Foot")]; out["toe" + sd] = X[:, k(nm + "ToeBase")]; out["hand" + sd] = X[:, k(nm + "Hand")]; out["knee" + sd] = X[:, k(nm + "Leg")]; out["elbow" + sd] = X[:, k(nm + "ForeArm")]; out["sh" + sd] = X[:, k(nm + "Arm")]
    return out


if __name__ == "__main__":
    rg = R.Rig()
    for nm, a, b in (("140_08", 3.0, 7.0), ("140_03", 3.4, 7.6), ("111_07", 11.4, 16.0), ("111_06", 8.4, 12.0)):
        m = load(nm, a, b, rg=rg); print(nm, "scale", round(m["scale"], 4))
        for t in np.arange(a, b, .3):
            i = np.argmin(abs(m["t"] - t)); up = lambda Rm: Rm[:, 2]; fw = lambda Rm: -Rm[:, 1]; pit = lambda Rm: np.degrees(np.arctan2(-up(Rm)[1], up(Rm)[2])); yaw = lambda Rm: np.degrees(np.arctan2(fw(Rm)[0], -fw(Rm)[1])); rol = lambda Rm: np.degrees(np.arctan2(up(Rm)[0], up(Rm)[2]))
            print(" %5.2f pelvis %s  lean p%4.0f c%4.0f h%4.0f yaw %4.0f roll %4.0f | footL %s footR %s | handL %s handR %s" % (t, m["pelvis"][i].round(2), pit(m["pelvis_R"][i]), pit(m["chest_R"][i]), pit(m["head_R"][i]), yaw(m["pelvis_R"][i]), rol(m["chest_R"][i]), m["footL"][i].round(2), m["footR"][i].round(2), m["handL"][i].round(2), m["handR"][i].round(2)))
