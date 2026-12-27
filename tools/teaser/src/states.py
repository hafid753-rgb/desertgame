"""The light states of the owner's reference clip, measured from it, as lamps.
az: degrees round him, + = screen left (his right); alt: height.
kind: key / fill light him but not the film or the glitter; rim comes from
behind and skips them too; acc is a mirror light: film, glitter, eyes and the
skin's own sheen see it, nothing diffuse does."""
import numpy as np
#        az   alt  colour              W/m2  size  kind
S = {
 # between two flashes: a breath of moon along his edge, nothing on his face
 "dark":     dict(lamps=[(140, 34, (.34, .52, 1.), .46, .42, "rim"), (-146, 34, (.14, .27, 1.), .46, .42, "rim"), (52, 40, (.30, .42, .80), .045, 1.5, "fill")],
                  A=(.40, .50, 1.), B=(.70, .80, 1.), glit=(1., 1., 1.), wall=((.0036, .0040, .0066), (.0048, .0052, .0098)), glow=(.004, .008, .02)),
 "midnight": dict(lamps=[(84, 18, (.34, .50, 1.), .95, .20, "key"), (70, 26, (.55, .50, 1.), .42, .11, "acc"), (-140, 36, (.04, .17, 1.), 3.6, .20, "rim"), (0, 30, (.20, .24, .60), .025, 1.2, "fill")],
                  A=(.40, .36, 1.), B=(.70, .72, 1.), glit=(1.5, 1.45, 1.8), wall=((.0050, .0050, .0075), (.0065, .0060, .0130)), glow=(.010, .020, .070)),
 "ice":      dict(lamps=[(38, 34, (.84, .92, 1.), .72, .60, "key"), (-24, 14, (.62, .82, 1.), .80, .12, "acc"), (50, 24, (.62, .82, 1.), .50, .12, "acc"), (-138, 42, (.84, .91, 1.), 2.6, .16, "rim"), (-40, 20, (.60, .68, .90), .13, 1.2, "fill")],
                  A=(.30, .66, 1.), B=(.82, .95, 1.), glit=(1.7, 1.8, 1.9), wall=((.028, .033, .041), (.105, .122, .152)), glow=(.05, .08, .12)),
 "pearl":    dict(lamps=[(12, 26, (.98, .97, 1.), .86, .70, "key"), (46, 18, (.90, .93, 1.), .75, .11, "acc"), (-32, 30, (.96, .94, 1.), .60, .12, "acc"), (-150, 46, (.95, .92, .95), 1.1, .25, "rim"), (-60, 10, (.70, .78, .86), .08, 1.2, "fill")],
                  A=(.46, .46, 1.), B=(.96, .94, 1.), glit=(1.7, 1.7, 1.8), wall=((.027, .030, .033), (.070, .085, .102)), glow=(.07, .08, .10)),
 "flash":    dict(lamps=[(1, 5, (1., .97, .98), .98, .10, "key"), (18, 20, (1., .94, 1.), .50, .10, "acc"), (-18, 20, (1., .94, 1.), .50, .10, "acc")],
                  A=(.56, .46, 1.), B=(1., .95, 1.), glit=(1.8, 1.75, 1.8), wall=((.055, .070, .078), (.052, .066, .074)), glow=(.08, .08, .09)),
 "violet":   dict(lamps=[(38, 30, (1., .86, .95), .90, .26, "key"), (16, 26, (.90, .66, 1.), .75, .13, "acc"), (-140, 40, (1., .74, .70), 1.8, .18, "rim"), (-50, 15, (.60, .55, .70), .10, 1.2, "fill")],
                  A=(.52, .20, 1.), B=(.88, .70, 1.), glit=(1.7, 1.55, 1.8), wall=((.108, .100, .130), (.030, .028, .036)), glow=(.09, .07, .12)),
 "rose":     dict(lamps=[(56, 32, (1., .58, .54), .66, .46, "key"), (62, 20, (1., .72, .44), .34, .12, "acc"), (-142, 40, (.92, .58, 1.), 4.2, .18, "rim"), (-40, 10, (.42, .16, .20), .045, 1.2, "fill")],
                  A=(1., .70, .26), B=(1., .82, .66), glit=(1.9, 1.6, 1.5), wall=((.0185, .0110, .0125), (.034, .0190, .0260)), glow=(.09, .035, .05)),
 "gold":     dict(lamps=[(80, 24, (1., .50, .20), .82, .30, "key"), (82, 12, (1., .76, .15), .62, .12, "acc"), (-142, 38, (1., .42, .030), 5.2, .18, "rim"), (0, 20, (.30, .14, .12), .022, 1.2, "fill")],
                  A=(1., .74, .05), B=(1., .86, .26), glit=(1.9, 1.75, .45), wall=((.0165, .0110, .0100), (.0260, .0145, .0110)), glow=(.12, .045, .008)),
 "cool":     dict(lamps=[(14, 27, (.95, .97, 1.), .84, .70, "key"), (48, 16, (.84, .92, 1.), .72, .10, "acc"), (-34, 28, (.90, .93, 1.), .55, .12, "acc"), (-150, 46, (.94, .92, .97), 1.1, .25, "rim"), (-60, 10, (.68, .78, .90), .08, 1.2, "fill")],
                  A=(.40, .48, 1.), B=(.94, .95, 1.), glit=(1.7, 1.7, 1.8), glow=(.06, .08, .11)),
 "dim":      dict(lamps=[(48, 30, (1., .52, .60), .62, .46, "key"), (60, 18, (1., .56, .74), .30, .12, "acc"), (-142, 40, (.62, .36, 1.), 4.4, .18, "rim"), (-40, 10, (.52, .22, .30), .075, 1.2, "fill")],
                  A=(1., .40, .62), B=(1., .74, .86), glit=(1.8, 1.5, 1.7), glow=(.07, .03, .06)),
 "ember":    dict(lamps=[(86, 22, (1., .33, .06), .62, .30, "key"), (84, 12, (1., .60, .04), .80, .12, "acc"), (-142, 38, (1., .15, .015), 6.2, .18, "rim"), (0, 20, (.10, .10, .34), .030, 1.2, "fill")],
                  A=(1., .64, .02), B=(1., .72, .10), glit=(1.9, 1.5, .4), glow=(.10, .025, .006)),
}
# the air behind him, left and right of the frame, read off the clip (display values)
BG = dict(flash=((66, 70, 77), (66, 73, 78)), pearl=((48, 49, 52), (76, 83, 93)), cool=((45, 50, 53), (78, 86, 97)), ice=((52, 57, 65), (91, 100, 115)), violet=((90, 88, 99), (60, 56, 62)), rose=((38, 30, 30), (47, 32, 32)), gold=((38, 30, 28), (50, 35, 29)),
          ember=((32, 27, 33), (35, 28, 38)), dim=((39, 30, 33), (82, 66, 76)), midnight=((27, 26, 30), (30, 29, 41)), dark=((23, 23, 30), (25, 25, 36)))


def air(w):
    """light in the air behind him for a mix of states {name: weight}; in exposed units"""
    import tone
    return sum(k * np.stack([tone.inv(c, True) for c in BG[n]]) for n, k in w.items())


def mix(states):
    """[(name, k)] -> lamps scaled by k, and film / glitter / wall values weighted by k"""
    W = lambda n, k: k * (.03 if n == "dark" else 1.)
    L = []; tot = sum(W(n, k) for n, k in states) + 1e-9; acc = {q: 0. for q in ("A", "B", "glit")}; glow = np.zeros(3)
    for n, k in states:
        s = S[n]; L += [(az, alt, np.array(c), e * k, a, kind) for az, alt, c, e, a, kind in s["lamps"]]
        for q in acc: acc[q] = acc[q] + np.array(s[q]) * W(n, k) / tot
        glow += np.array(s["glow"]) * k
    return dict(lamps=L, glow=glow, **acc)
