"""The film's head of hair, always grown the same way."""
import numpy as np, curls
N_HAIR = 60000
def make(kid, n=N_HAIR, seed=21): return curls.Curls(kid, np.random.default_rng(seed), n)
