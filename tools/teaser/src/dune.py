"""Ground height near the boy (crest along x, he faces -y, the slip side)."""
import numpy as np


def sp(x, k): return k * np.logaddexp(0, x / k)                 # smooth max(x, 0)


def crest(x, y):
    """hero crest, metres: brow at y~0, slip face ahead, long back slope behind"""
    yc = y - (.10 * np.sin(x * .23) + .018 * x * np.sin(x * .05))               # the brow wanders
    f = -.24 * sp(-yc, .25) - .36 * sp(-yc - 1.0, .35); b = -.085 * sp(yc, .35) - .055 * sp(yc - 5., 2.)
    return f + b + .012 * np.sin(x * .8 + .4) + .25 * np.log(2) * .24 + .35 * np.log(2) * .085


def dent(x, y):
    """how far his weight presses the sand down: seat, feet"""
    g = lambda cx, cy, sx, sy: np.exp(-(((x - cx) / sx) ** 2 + ((y - cy) / sy) ** 2) ** 1.5)
    return .030 * g(-.01, .035, .20, .17) + .013 * g(.168, -.335, .075, .135) + .013 * g(-.128, -.39, .075, .135)
