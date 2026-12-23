"""Where their clothes are torn and their flesh is open, in the bind pose, metres."""
import numpy as np, noise3 as nz
nrm = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12)
def ss(a, x, y): t = np.clip((np.asarray(a, float) - x) / (y - x), 0, 1); return t * t * (3 - 2 * t)


def hole(P, c, r, seed, amp=.38, mm=30):
    """Metres to the ragged rim of a hole round c (below 0: inside)."""
    r = np.broadcast_to(np.asarray(r, float), 3); return (np.linalg.norm((P - np.asarray(c, float)) / r, axis=1) - 1 + amp * nz.fbm(P, mm, 4, seed)) * r.min()


def limb(P, A, a, b): u = nrm(A[b] - A[a]); return (P - A[a]) @ u


def left(name, part, P, A):
    """Metres of cloth to the nearest tear; below 0 it is gone."""
    r = [np.full(len(P), .5)]; x, z = P[:, 0], P[:, 2]; n1, n2 = nz.fbm(P, 60, 3, 11), nz.fbm(P, 16, 3, 12); L = lambda a, b: np.linalg.norm(A[b] - A[a]); far = lambda m, v: np.where(m, v, .5)
    if (name, part) == ('worker', 'shirt'):
        r += [far(x < -.20, L('upperarm_r', 'lowerarm_r') * .60 - limb(P, A, 'upperarm_r', 'lowerarm_r') + .040 * n1 + .012 * n2)]                         # the right sleeve torn off
        r += [far(x > .33, .150 - limb(P, A, 'lowerarm_l', 'hand_l') + .045 * n1 + .012 * n2)]                                                               # the left one ragged below the elbow
        r += [hole(P, (.115, -.085, 1.235), (.060, .090, .085), 21), hole(P, (-.075, .150, 1.330), (.040, .080, .060), 22), hole(P, (.205, .060, 1.470), (.040, .060, .035), 23), hole(P, (-.02, -.070, 1.515), (.040, .070, .055), 24, .25)]
        r += [z - .985 + .045 * n1 + .012 * n2]
    if (name, part) == ('worker', 'pants'):
        r += [far(x > 0, z - .370 + .060 * n1 + .014 * n2), far(x <= 0, z - .455 + .055 * n1 + .014 * n2), hole(P, (-.135, -.085, .600), (.050, .070, .055), 25), hole(P, (.120, -.070, .770), (.028, .060, .060), 26)]
    if (name, part) == ('guard', 'shirt'):
        r += [hole(P, (-.190, .040, 1.480), (.060, .080, .050), 31), hole(P, (.060, -.120, 1.130), (.055, .080, .040), 32), hole(P, (.440, .070, 1.215), (.045, .050, .035), 33), z - 1.005 + .012 * n1]
        r += [far(x < -.28, .020 - limb(P, A, 'lowerarm_r', 'hand_r') + .022 * n1 + .008 * n2)]
    if (name, part) == ('guard', 'pants'):
        r += [hole(P, (.135, -.075, .800), (.038, .070, .075), 34), hole(P, (-.150, -.050, .520), (.040, .070, .045), 35)]
    if part == 'wrap': r += [hole(P, (.10, .03, 1.80), (.030, .05, .022), 71, .5, 14), hole(P, (-.09, .11, 1.76), (.025, .05, .030), 72, .5, 14)]
    if part == 'veil': r += [z - 1.50 + .03 * n1 + .01 * n2]
    if (name, part) == ('elder', 'robe'):
        r += [z - .300 + .070 * n1 + .016 * n2, far(x > .20, L('upperarm_l', 'lowerarm_l') * .92 - limb(P, A, 'upperarm_l', 'lowerarm_l') + .040 * n1 + .012 * n2)]
        r += [hole(P, (-.080, -.120, 1.215), (.060, .100, .075), 61), hole(P, (.120, .160, 1.300), (.055, .090, .100), 62), hole(P, (.160, -.140, .720), (.060, .120, .130), 63), hole(P, (-.190, -.060, .560), (.050, .100, .140), 64), hole(P, (-.205, .070, 1.470), (.045, .060, .040), 65)]
    if (name, part) == ('merchant', 'daraa'):
        r += [z - .565 + .050 * n1 + .014 * n2, hole(P, (.070, -.150, 1.110), (.075, .110, .070), 66), hole(P, (-.110, .150, 1.180), (.045, .090, .070), 67), hole(P, (-.150, -.140, .780), (.050, .110, .100), 68), far(x < -.20, L('upperarm_r', 'lowerarm_r') * .30 - limb(P, A, 'upperarm_r', 'lowerarm_r') + .035 * n1 + .012 * n2)]
    if (name, part) == ('herder', 'daraa'):
        r += [z - .640 + .080 * n1 + .016 * n2, hole(P, (.150, -.080, 1.360), (.070, .090, .100), 73), hole(P, (-.060, .150, 1.260), (.080, .100, .110), 74), hole(P, (-.120, -.140, .860), (.050, .110, .090), 75), far(x > .18, L('upperarm_l', 'lowerarm_l') * .22 - limb(P, A, 'upperarm_l', 'lowerarm_l') + .030 * n1 + .012 * n2)]
    if part == 'pants' and name in ('elder', 'merchant', 'herder'):
        r += [far(x > 0, z - {'elder': .470, 'merchant': .330, 'herder': .420}[name] + .060 * n1 + .014 * n2), far(x <= 0, z - {'elder': .400, 'merchant': .300, 'herder': .520}[name] + .055 * n1 + .014 * n2), hole(P, (-.130, -.080, .590), (.045, .070, .050), 76)]
    return np.minimum.reduce(r)


def small(P, seed, much=.55):
    """Moth holes and worn spots: metres to the nearest one's rim."""
    d, _, k = nz.cells(P, 95, seed); s = np.where(k > much, .006 + .010 * (k - much) / (1 - much), -1); return np.where(s > 0, d * .095 - s + .004 * nz.fbm(P, 9, 3, seed + 1), .5)


def wounds(name, J):
    """[centre on his skin (roughly), radii, depth in mm, seed]. J: Reom's landmarks on the fitted body."""
    e, ch = J['eye.L_head'], J['chin_head']; L3 = lambda *a: np.array(a, float)
    nk = J['neck_head'][1] - .020 if 'neck_head' in J else .03
    if name == 'elder':
        return [(L3(-.046, ch[1] + .024, ch[2] + .034), (.017, .022, .015), 2.0, 81), (L3(.050, nk, 1.560), (.030, .036, .024), 3.0, 82), (L3(-.080, -.110, 1.215), (.042, .050, .034), 4.0, 83), (L3(.400, .085, 1.230), (.028, .034, .044), 3.2, 84), (L3(-.205, .070, 1.470), (.034, .040, .030), 3.0, 85), (L3(.150, .0, .420), (.030, .036, .050), 3.0, 86)]
    if name == 'merchant':
        return [(L3(.050, e[1] + .014, e[2] - .046), (.030, .036, .026), 3.2, 91), (L3(.070, -.140, 1.110), (.052, .060, .042), 4.6, 92), (L3(-.330, .100, 1.330), (.030, .036, .044), 3.4, 93), (L3(-.560, .02, 1.12), (.018, .022, .026), 2.0, 94), (L3(-.060, nk, 1.550), (.028, .034, .024), 2.6, 95)]
    if name == 'herder':
        return [(L3(-.034, e[1] - .012, e[2] + .058), (.024, .028, .014), 1.6, 97), (L3(.150, -.080, 1.360), (.050, .056, .060), 4.4, 98), (L3(.330, .100, 1.330), (.028, .034, .050), 3.4, 99), (L3(.046, ch[1] + .020, ch[2] + .026), (.018, .022, .015), 2.2, 100), (L3(-.142, .02, .470), (.030, .036, .060), 3.2, 101)]
    if name == 'worker':
        return [(L3(.044, ch[1] + .022, ch[2] + .030), (.020, .024, .017), 2.2, 41), (L3(-.052, J['neck_head'][1] - .020 if 'neck_head' in J else .03, 1.555), (.036, .040, .028), 3.4, 42), (L3(.112, -.075, 1.235), (.040, .050, .026), 4.0, 43),
                (L3(-.395, .085, 1.235), (.030, .036, .046), 3.4, 44), (L3(.030, e[1] - .010, e[2] + .062), (.022, .026, .012), 1.5, 45), (L3(.560, .02, 1.12), (.018, .022, .026), 2.0, 46)]
    return [(L3(-.050, e[1] + .012, e[2] + .040), (.026, .030, .028), 2.0, 51), (L3(-.190, .040, 1.480), (.046, .050, .040), 4.0, 52), (L3(.060, -.120, 1.130), (.045, .060, .034), 4.5, 53), (L3(.028, ch[1] + .010, ch[2] + .022), (.018, .022, .015), 2.0, 54),
            (L3(-.060, .050, 1.560), (.030, .034, .030), 2.6, 55), (L3(.440, .070, 1.215), (.028, .034, .030), 2.4, 56)]
