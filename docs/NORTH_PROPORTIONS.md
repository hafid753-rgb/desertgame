# North: target proportions (2026-12-22)

AGLS's bone lengths stay as they are, or the clips stop fitting. Everything below is mesh, clothing cut and value.

## Sources

- Versluys, Foley, Skylark 2018 (PMC5990728): leg-to-body ratio 0.491 (SD 0.015), rated best 0.3 to 0.5 SD above that; arm length hardly mattered.
- Shoulder-to-waist about 1.57, body fat 12 to 15 percent: the 2025 DXA-image study (China, Lithuania, UK), read through press reports only.
- Valve's Dota 2 character art guide, read through search excerpts only: darkest at the feet, lightest at chest and head; contrast on the upper torso.

## North today (rig v1, in boots)

| | measured | note |
|---|---|---|
| height to the scalp | 183 cm | 185 with hair |
| hip / knee / ankle joint | 95.3 / 53.1 / 13.5 cm | AGLS's mannequin |
| leg-to-body | about 0.465 | estimate: hip joint for the trochanter, ankle bone taken at 10 cm in boots. About 1.7 SD short |
| shirt hem | 93.6 cm | at the crotch, so the legs read shorter still |
| shirt at the waist | 34 to 37 cm wide, 25 to 29 deep | wider at the belt than at the ribs: a barrel |

## Targets

1. Jacket cut at the hip, belt line about 8 cm higher. Legs look longer with the same bones.
2. Waist about 31 cm wide and 23 deep over the shirt; the width goes to shoulders and pack straps.
3. Head: **corrected 2026-12-22.** This note said "unchanged, about 8 heads"; measured chin to crown he was 9.2 (20 cm head on 1.85 m) and the owner said he looked like Slender Man. Now 24.6 cm, 7.5 heads, neck 3 cm shorter. Forearms, neck, waist and fingers thicker (`tools/north/overhaul/proportions.py`, `GIRTH` in `body.py`). AGLS's joints are untouched.
4. Boots and trousers darkest, jacket middle, scarf and bedroll lightest. Detail on chest and pack, thighs plain.
