# The grades (read by lut.py). Unreal's own names: `all`, `shadows`, `midtones`,
# `highlights`, each with sat, con, gam, gain, off; `film` slope, toe, shoulder.
#
# `day` is set by the reference's picture (Terminal War, 25 December 2026):
# shadows neutral to cool, everything lit warm, true blacks, colour held back
# where it is brightest, and the plaster in the sun not burnt out.
add('ue')                                  # Unreal's film curve and nothing else
add('day', expose=0.88, all=dict(sat=1.16, con=1.08),
    shadows=dict(gain=(0.84, 1.0, 1.24), sat=0.9), lo=0.14,
    midtones=dict(gain=(1.0, 1.0, 1.03)),
    highlights=dict(sat=0.9), hi0=0.35,
    film=dict(slope=0.86, toe=0.50, shoulder=0.32))
