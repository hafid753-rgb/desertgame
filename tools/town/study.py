"""How the houses of Nouakchott look, as data: which colours go together, which
doors, gates, windows, vents and tops of walls belong to them, and how often.

Taken from photographs (PHOTOS: files on Wikimedia Commons, looked at for study
only, none of them is in the game). What a photograph shows is said with each
family; how often it comes is an estimate from the street views among them, the
master plan's words on the quarters and houses on sale, not a count.
Colours: the paint itself, not what the camera saw: measured on the picture and
set against the white wall or the sand in the same light.

python3 tools/town/study.py [out.png]    prints what a street of 1000 houses gets; draws the paints"""
import sys

import numpy as np

PHOTOS = dict(
    villa="Nouakchott,Villas1.jpg",                                       # long white villa, bands of lace, cream cornices, a stepped crest, trees and a hedge
    lace="Nouakchott-Standing.jpg",                                       # white lattice on green, grey hoods over the windows, a floor on brackets
    terracotta="Nouakchott-Maison d'inspiration traditionnelle.jpg",      # rough terracotta, pale green vents, brown steel door, a stencilled number
    goats="Nouakchott-Chèvres.jpg",                                       # terracotta street, louvred shutters, spouts, bare blocks at the foot
    press="Nouakchott-Haute Autorité de la presse et de l'audiovisuel.jpg",   # white with ochre, pale steel gate under a flat arch, grey checkers
    unicef="Nouakchott-UNICEF.jpg",                                       # veranda of round arches, their inside blue, clay tiles on the eaves
    court="Portail d'entrée du palais de justice de Nouakchott, Mauritanie.jpg",  # cream arch, brown bricks, black iron with scrolls
    market="Banana sales woman in Morroco market in Nouakchott, Mauritania (45836006835).jpg",  # shops: lilac, pale blue; doors turquoise, salmon, blue grey
    field="Boys playing football in capital.jpg",                         # new villas white and yellow, stair towers, walls of bare blocks
    parking="Nkttparking.jpg",                                            # cream villa with arched windows; white one with a hipped tile roof on top
    block="Nkttbuild.jpg",                                                # ochre flats with pale bands, round balconies
    stadium="Nouakchott olympStadion 20221027 301dpi.jpg",                # yellow wall on a foot of rough stone
    tent="Nouakchott-Khaïma.jpg",                                         # a tent between terracotta and cement walls
    sebkha="Nouakchott,SebkhaW.jpg")                                      # block houses on the salt, leaning poles

# name: how often in Tevragh Zeina / in Le Ksar, and what the family wears. {thing: how often} or a list to choose from.
FAMILIES = dict(
    ochre=dict(seen=('press', 'parking'), share=(17, 9), paint=['f0ece2', 'ebe5d8', 'f4efe4'], trim=['c99c56', 'bf9250', 'd3ab68'], frame=dict(white=3, bronze=2),
               iron=['8c9390', '3b3733', 'c3c0b4'], window=dict(arch=5, frame=3), grille=dict(rings=2, scrolls=2, bars=2, sun=1), shutters=dict(none=9, louvre=1), wood=['8c9390'],
               door=dict(iron=3, wood=2, steel=1, glass=1), doorpaint=['3a3029', '5a4030', '2c2a28'], gate=dict(panels=6, scroll=2, stars=1), gatepaint=['cfccc0', 'b9bdb8', 'd8d2c2', '4a3a2c'],
               vent=['slots', 'rings'], ventpaint=['d3ab68', 'efe9dc'], top=dict(plain=3, vents=1, crest=2), wall=dict(plain=3, vents=2, bays=2), portal=dict(arch=5, beam=2, posts=1), foot=dict(checker=4, stone=1, none=3), pilasters=0.7, front=dict(porch=3, arcade=2, step=1)),
    lace=dict(seen=('villa',), share=(12, 4), paint=['f3efe6', 'eee9de'], trim=['e6cf98', 'dcc48e', 'e9dcb8'], frame=dict(white=3, bronze=1),
              iron=['d8d4c8', '5d7f97', '7c8f86'], window=dict(frame=3, plain=3), grille=dict(diamonds=3, bars=2, rings=1), shutters=dict(none=4, louvre=2), wood=['e6e0d0', '6f93a8', '83988c'],
              door=dict(wood=3, carved=2, iron=2), doorpaint=['6a4630', '4a3626'], gate=dict(panels=3, diamond=2, scroll=2), gatepaint=['d9d4c6', '55788f', '6d8378', '37322d'],
              vent=['diamonds', 'petals', 'stars'], ventpaint=['f3efe6', 'ece0c0'], top=dict(vents=5, crest=3), wall=dict(vents=5, bays=2), portal=dict(posts=3, beam=2, arch=1), foot=dict(none=1), pilasters=0.1, front=dict(porch=3, step=2, arcade=1)),
    yellow=dict(seen=('field', 'parking', 'stadium'), share=(14, 9), paint=['e8cf96', 'e2c384', 'ecd8a8', 'e5c98e'], trim=['f1e8d4', 'b98a50', '8f5a3c'], frame=dict(white=2, bronze=3),
                iron=['3a332d', 'e6e0d2', '6a4632'], window=dict(frame=4, arch=2, hood=1), grille=dict(bars=3, scrolls=2, rings=1), shutters=dict(none=1), wood=['6a4632'],
                door=dict(steel=2, wood=2, iron=2, pierced=1), doorpaint=['5d3f2c', '3d322a', '7a5638'], gate=dict(boards=2, stars=2, scroll=2, panels=1), gatepaint=['4c3627', '2f2b27', '7a4f33', '6b6258'],
                vent=['rings', 'slots', 'petals'], ventpaint=['f1e8d4', 'e2c384'], top=dict(plain=3, rail=2, vents=1), wall=dict(plain=3, bays=2, blocks=2), portal=dict(beam=3, posts=2, roof=2), foot=dict(stone=3, none=3), pilasters=0.3, front=dict(porch=4, step=2)),
    sand=dict(seen=('parking', 'field'), share=(14, 13), paint=['ddcaa8', 'd4bd98', 'e2d2b4', 'cfb893'], trim=['f0e7d6', 'e6d8bc', 'a8845a'], frame=dict(white=3, bronze=2),
              iron=['e2ddd0', '4a4540', '7e6a50'], window=dict(frame=3, plain=2, hood=2, arch=1), grille=dict(bars=4, rings=2, diamonds=1), shutters=dict(none=5, louvre=2), wood=['7a5c42', 'a7a08e'],
              door=dict(steel=3, sheet=1, wood=2), doorpaint=['6b4c36', '7f7a6a', '4f5e57'], gate=dict(panels=2, diamond=2, ribs=2, boards=1), gatepaint=['7d6a54', '8f9a92', '5b4636', 'b7ad98'],
              vent=['petals', 'diamonds', 'rings'], ventpaint=['efe5d0', 'cfb893'], top=dict(plain=3, vents=3, corners=1), wall=dict(plain=4, vents=3, blocks=1), portal=dict(posts=4, beam=2), foot=dict(none=4, stone=1), pilasters=0.25, front=dict(porch=3, step=3)),
    terracotta=dict(seen=('terracotta', 'goats', 'tent'), share=(11, 22), coat=30, paint=['bd7c56', 'b1714c', 'c68a63', 'a96a48', 'c98f68'], trim=['a9654a', 'c08562', 'cdb79a'], frame=dict(iron=3, white=1),
                    iron=['5a463a', '7f9791', '8c8a80'], window=dict(plain=6, frame=1), grille=dict(bars=5, rings=1), shutters=dict(louvre=5, board=2, none=2), wood=['a8a69c', '8b9494', '4f7f9f', '6f9a94'],
                    door=dict(steel=4, sheet=3, louvre=1), doorpaint=['55433a', '4b6f86', '7b8c84', '6a4a3a'], gate=dict(ribs=3, diamond=2, panels=1), gatepaint=['5f4a3c', '5d7f8c', '71877b', '7c6a58'],
                    vent=['diamonds', 'stars', 'rings'], ventpaint=['b9c58e', 'c3cb9c', 'cfc9a8'], top=dict(corners=4, plain=3, vents=1), wall=dict(plain=4, vents=2, blocks=2), portal=dict(posts=3, none=3), foot=dict(none=1), pilasters=0.0, front=dict(step=5, porch=1), spouts=0.8, pipe=0.7),
    cement=dict(seen=('tent', 'field', 'market'), share=(8, 17), coat=0, paint=['aaa39a', '9e978d', 'b3aa9c'], trim=['a49d92', 'b8afa2'], frame=dict(iron=3, white=1),
                iron=['6b6660', '7f5a48', '5f7f88'], window=dict(plain=1), grille=dict(bars=1), shutters=dict(board=4, louvre=2, none=3), wood=['5f8f8c', '5b7f9b', '9a7358', '7d8a80'],
                door=dict(sheet=5, louvre=2, steel=1), doorpaint=['3f8f8c', '4b7ea0', '5d8a70', 'a8604c', '6f7a80'], gate=dict(ribs=5, diamond=2), gatepaint=['5f8480', '4f7690', '6e6a62', '8a5a48'],
                vent=['slots', 'rings'], ventpaint=['b3aa9c'], top=dict(plain=3, corners=1), wall=dict(blocks=4, plain=2), portal=dict(none=4, posts=1), foot=dict(none=1), pilasters=0.0, front=dict(step=1), spouts=0.7, pipe=0.5),
    blue=dict(seen=('unicef', 'field', 'parking'), share=(7, 8), paint=['eff0ec', 'e6ebea', 'f3f1ea'], trim=['7fb0c6', '5f9cbc', 'a9c6cf', '3f86ae'], frame=dict(iron=3, white=2),
              iron=['3f82a8', '4f8fae', '6c98a8'], window=dict(frame=3, arch=3), grille=dict(scrolls=2, bars=2, diamonds=1), shutters=dict(none=3, louvre=2), wood=['3f82a8', '6c98a8'],
              door=dict(steel=3, iron=1, pierced=2), doorpaint=['3a7597', '2f6484', '5f97ad'], gate=dict(diamond=2, panels=2, scroll=1), gatepaint=['3a7597', '4f8fae', 'c9d3d2'],
              vent=['petals', 'stars'], ventpaint=['eff0ec', 'a9c6cf'], top=dict(plain=2, vents=2, tiles=2), wall=dict(plain=2, vents=2, bays=1), portal=dict(posts=2, beam=2, roof=1), foot=dict(star=2, none=2), pilasters=0.2, front=dict(arcade=5, porch=2, step=1)),
    rose=dict(seen=('lace', 'block'), share=(8, 9), paint=['e0bb9c', 'dbb08f', 'e6c8ac', 'd9a987'], trim=['f2e8da', 'e9d9c2', '9c5a40'], frame=dict(white=2, bronze=2),
              iron=['f0e8da', '5a3b2e', '8a5a44'], window=dict(hood=3, frame=3, arch=2), grille=dict(rings=2, sun=1, scrolls=1, bars=1), shutters=dict(none=5, louvre=1), wood=['8a5a44'],
              door=dict(wood=2, iron=2, pierced=2, steel=1), doorpaint=['6a3c2a', '4a2f24', '7f5840'], gate=dict(stars=3, panels=2, scroll=1), gatepaint=['5e3728', '7a4a36', 'cbb9a2'],
              vent=['stars', 'petals'], ventpaint=['f2e8da', 'e0bb9c'], top=dict(crest=2, vents=2, plain=2, tiles=1), wall=dict(plain=2, bays=2, vents=2), portal=dict(beam=2, arch=2, roof=1), foot=dict(brick=2, stone=1, none=2), pilasters=0.4, front=dict(porch=4, arcade=1, step=1)),
    lattice=dict(seen=('lace',), share=(3, 3), coat=40, paint=['3f8f72', '4a8f86', '4f7f9c', 'b0714e'], trim=['9c968c', 'a8a296'], frame=dict(white=1),
                 iron=['e4e1d8', 'cfcbc0'], window=dict(hood=1), grille=dict(bars=1), shutters=dict(none=1), wood=['cfcbc0'],
                 door=dict(steel=1, iron=1), doorpaint=['6e6a62', '4a4640'], gate=dict(panels=1, diamond=1), gatepaint=['8f8c82', '4f7f6c'],
                 vent=['diamonds'], ventpaint=['e8e4da'], top=dict(plain=2, vents=1), wall=dict(plain=1), portal=dict(posts=1), foot=dict(none=1), pilasters=0.0, front=dict(step=2, porch=1)),
    blocks=dict(seen=('sebkha', 'field', 'market'), share=(6, 6), raw=True, paint=['a59c8f'], trim=['a49d92'], frame=dict(iron=1),
                iron=['7a5a48'], window=dict(plain=1), grille=dict(bars=1), shutters=dict(board=3, none=2), wood=['9a7358', '6f8a8c'],
                door=dict(sheet=1), doorpaint=['7d6a58', '5f8480', '6f7a80'], gate=dict(ribs=1), gatepaint=['7a6a5a', '6e7a78'],
                vent=['slots'], ventpaint=['a59c8f'], top=dict(bars=1), wall=dict(blocks=1), portal=dict(none=1), foot=dict(none=1), pilasters=0.0, front=dict(step=1)))
# shops: the ground floor along the street wears its own paint (market, press), the doors any strong colour
SHOP = ['b3a4c0', 'a9c6cd', 'e9e4d6', 'e6cf98', '9fc3b4', 'd9b094', 'f0ece2']
SHUTTER = ['8d9aa0', '6f8fa6', '7a9a86', 'a99a82', '4f9a96', 'b0604a', '9aa3a6']
FLATS = ['d9ac68', 'e6c896', 'dcc4a0', 'e2b98c', 'e9dfcb']               # blocks of three storeys and more (block)
CLAY = ['9a4a2e', 'a85a3a', '8f4630']


def some(rng, what):
    """One of a list, or of {thing: how often}."""
    if isinstance(what, dict):
        k = list(what)
        p = np.array([what[q] for q in k], float)
        return k[int(rng.choice(len(k), p=p / p.sum()))]
    return what[int(rng.integers(len(what)))]


def wear(seed, floors=1, area=200.0, main=False, quarter=0, shops=False, yard=0.0, family=None):
    """What one house wears: the same for the same seed. quarter: 0 Tevragh Zeina, 1 Le Ksar."""
    r = np.random.default_rng(seed * 7 + 3)
    share = {k: f['share'][quarter] for k, f in FAMILIES.items()}
    if area > 330:                                              # the large plots are not the poorer houses
        for k in ('cement', 'blocks', 'terracotta'):
            share[k] *= 0.35
    if area < 90:
        for k in ('ochre', 'lace', 'rose', 'blue'):
            share[k] *= 0.4
    if floors >= 4:
        share = {k: v for k, v in share.items() if k in ('ochre', 'yellow', 'sand', 'rose', 'cement')}
    name = family or some(r, share)
    f = FAMILIES[name]
    w = {k: some(r, f[k]) for k in ('paint', 'trim', 'frame', 'iron', 'window', 'grille', 'shutters', 'wood', 'door', 'doorpaint', 'gate', 'gatepaint', 'vent', 'ventpaint', 'top', 'wall', 'portal', 'foot', 'front')}
    w.update(family=name, coat=f.get('coat', 20), raw=f.get('raw', False), pilasters=bool(r.random() < f['pilasters']), spouts=bool(r.random() < f.get('spouts', 0.12)), pipe=bool(r.random() < f.get('pipe', 0.35)),
             clay=some(r, CLAY), dish=bool(r.random() < 0.55), number=int(r.integers(1, 400)))
    if floors >= 3 and name in ('yellow', 'sand', 'rose', 'ochre') and r.random() < 0.7:
        w['paint'] = some(r, FLATS)
    if shops:
        w['shop'] = some(r, SHOP) if r.random() < 0.6 else w['paint']
        w['front'] = 'step'
    if w['trim'] == w['paint']:
        w['trim'] = 'f0e7d6'
    if yard < 2.9 and w['front'] != 'step':
        w['front'] = 'step'
    if w['front'] == 'arcade' and area < 110:
        w['front'] = 'porch'
    return w


def main():
    import collections
    got = [wear(i, 1 + i % 3, 80 + (i * 37) % 400, yard=5.0) for i in range(1000)]
    for k in ('family', 'window', 'grille', 'shutters', 'door', 'gate', 'top', 'wall', 'portal', 'foot', 'front'):
        print('%-9s' % k, dict(collections.Counter(w[k] for w in got).most_common()))
    print('looks told apart by paint, trim, door, gate, window, top, wall:', len({tuple(w[k] for k in ('paint', 'trim', 'door', 'gate', 'window', 'top', 'wall')) for w in got}), 'of 1000')
    if len(sys.argv) > 1:
        import cv2
        im = np.full((60 + 74 * len(FAMILIES), 1500, 3), 245, np.uint8)
        hx = lambda h: tuple(int(h[i:i + 2], 16) for i in (4, 2, 0))
        for i, (n, f) in enumerate(FAMILIES.items()):
            y = 50 + 74 * i
            cv2.putText(im, n, (8, y + 36), cv2.FONT_HERSHEY_SIMPLEX, 0.6, (30, 30, 30), 1, cv2.LINE_AA)
            for x, k in ((130, 'paint'), (400, 'trim'), (640, 'iron'), (820, 'wood'), (1020, 'doorpaint'), (1220, 'gatepaint')):
                for j, c in enumerate(f[k]):
                    cv2.rectangle(im, (x + j * 50, y), (x + j * 50 + 46, y + 60), hx(c), -1)
                if i == 0:
                    cv2.putText(im, k, (x, 36), cv2.FONT_HERSHEY_SIMPLEX, 0.55, (30, 30, 30), 1, cv2.LINE_AA)
        cv2.imwrite(sys.argv[1], im)


if __name__ == '__main__':
    main()
