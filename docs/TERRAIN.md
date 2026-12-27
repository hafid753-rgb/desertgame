# Journey terrain, sand deformation and sword surfing

How the owner's rules (2026-11-29) are implemented. These are procedural
approximations, not an aeolian or granular simulation.

## 1. Dunes (offline bake: `tools/terrain/bake_dunes.py`)

Cross-section, with the wind blowing along +u:

```
Lw = 2H / tan(alpha)   alpha 5-12 deg (5-8 deg near the caravan route)
Ls = H / tan(theta)    theta = 32 deg
h(x) = H (1 + x/Lw)^2      -Lw <= x <= 0
h(x) = H - x tan(theta)     0 < x <= Ls
h(x) = 0                    otherwise
```

Two additions that keep the equations but remove artefacts:
- **Rounded brink:** `h = smin(windward, lee, 0.25 m)` (polynomial smooth-min).
  Without it the brink is a slope discontinuity: a seam in the shading and an
  infinite normal change for the surf controller.
- **Soft toe:** `smax(h, 0, 0.3 m)`, with smax's flat-ground offset removed.

Barchan in 3D:

```
u = (p - c).w      v = (p - c).w_perp
crest(v) = C (v/W)^2          (horns downwind, checked numerically)
H(v) = Hmax max(0, 1 - (v/W)^2)^p
D(u, v) = h(u - crest(v); H(v))
```

Ranges: Hmax 2-16 m (log-normal, scaled by sand supply), W = 5-6.5 Hmax,
C = 0.3-1.0 W, p 0.5-1.0, and per-dune wind veer N(0, 7.5 deg).

- **Field.** Overlapping dunes merge with a smooth max. It blends only where
  both surfaces are substantial, so dune toes don't gain a bump. This gives
  barchanoid ridges instead of doubled heights.
- **Placement.** Poisson-style rejection in wind coordinates (elliptic spacing:
  1.6 W downwind, 1.05 W across).
- **Directional warp.** Crests snake along v (14 m) and lines stagger along u (6 m).
- **Geography.** A sand-supply field S(x, z) picks the dune type:
  - reg plains with isolated barchans (start, ksour)
  - transverse ridges where S > 0.6 (the central and sunset ergs; flat-topped
    along the crest, sinuous, tapering at the ends)
  - seif (longitudinal) ridges along the east flank
- **Base surface.** A low ripple sheet, plus a 2.4 % drop to the north so
  momentum carries.
- **Momentum check.** A 1D surf along the main route (g = 9.81, mu = 0.035,
  c = 0.0025) counts stalls after a descent. Current bake: 2.

Output: `game/journey/data/heights.f32` (1 m grid, 1101², float32) and
`layout.json` (ksar buildings, wells, oasis, spawn, dune counts, slope
histogram, route stats), plus `preview.png`.

## 2. Sand around buildings (same bake)

1. **Rasterise footprints.** Interiors are solid and hold their roof height.
2. **Deposition (approximate).** Each obstacle gets a windward pile-up (an echo
   dune ~1.4 h upwind, Gaussian) and a lee wake (~3 h decay, widening at
   10 deg), scaled by the ksar's sand supply. The buried, windward ksar gets more.
3. **Conservative angle-of-repose relaxation,** 8 neighbours, 260 iterations:
   `dh = k/2 max(0, h_i - h_j - d tan 33 deg)`, `h_i -= dh`, `h_j += dh`, k = 0.5.
   A solid cell can only give the sand above its roof, and receives sand on top
   only once the surroundings reach it. That is what buries roofs and makes
   ramps onto them.
4. **Output.** Terrain under a building stays at the floor unless sand capped
   the roof. All sphere drift meshes are gone.

## 3. Sword surfing (`game/actors/boy/sword_surf.gd`)

```
aSlope = g - (g.N) N                  g = (0, -9.81, 0)
a      = aSlope - mu |g.N| V^ - c |V| V
V     += a dt; V is then kept in the new tangent plane at the same speed
```

- **Static friction.** A board below 0.15 m/s stays put while
  |aSlope| <= 0.25 |g.N| (it holds on slopes up to ~14 deg). Kinetic friction
  can stop the board but never push it backwards.
- **Surface mu.**

  | surface | mu |
  |---|---|
  | loose lee face | 0.03 |
  | windward | 0.045 |
  | flat sand | 0.06 |
  | reg pan | 0.09 |
  | rock | 0.35 |

  Drag c = 0.006: terminal speed ~15 m/s on 10 deg, ~29 m/s on a slip face.
- **Steering and carving** (not in the formula; needed for control). The
  board heading turns toward the stick, slower at speed. Lateral velocity is
  scrubbed by edge grip, and 62 % of it returns as forward speed. A skid drag
  0.12·(yaw rate)²·dt makes aggressive turns cost speed (test: 8.3 vs 4.6 m/s).
- **Brake.** Holding DODGE adds 0.55 to mu and doubles the grip.
- **Crests.** If the surface falls away faster than the board can follow
  (`V.y < vy - g_air dt · 1.15`), the rider launches with his current
  velocity. Board airs use g = 15 (a little float, Journey-like); jumps on foot
  keep g = 24.
- **Landings.** Judged by impact speed and board alignment: clean (< 11 m/s),
  rough (< 16 m/s), otherwise a fall.
- **Starting a surf.** It starts on the tangent plane, so it works on a 36 deg
  slip face.

## 4. Deformation (`game/fx/sand_deform.gd`, `sand_deform_update.gdshader`)

```
Hfinal = Hterrain + Hdef
Hdef(t + dt) = Hdef(t) exp(-lambda dt)      half-life 50 s
             + upwind advection (1.2 cm/s, whole-texel steps) + diffusion
```

Technique after [Flynsarmy/gd-snow-project](https://github.com/Flynsarmy/gd-snow-project)
(MIT): a dense mesh displaced in the vertex shader by a stamped texture, with
Sobel normals in the fragment shader. Added here: decay, wind, displaced rims,
moving toroidal windows, slope prominence, sword carving and a far field.

- **Near field.** 24 m at 2.3 cm, RGBA16F, ping-pong SubViewports. It displaces
  a patch of 2 m tiles: 3.6 cm squares where he and the camera stand, 7 and 14 cm
  toward the rim. The patch rebuilds the terrain bicubically from the bake and
  meets the base mesh's exact triangles at its rim, so there is no crack. Only
  the blocks it lies in carry the shader with the hole (`sand_dunes_hole`).
- **Far field.** 160 m at 16 cm. It shades the base terrain only (Sobel
  normals, disturbed sand), so long trails stay readable.
- **Kernels** (volume-conserving):
  - **Footstep:** an oriented ellipse (heel and toe deeper) with a rim ring that
    spills downslope. Placed by stride distance under the stepping hip.
  - **Sword carve:** a continuous capsule. Width = 0.07 + 0.17 cos(edge angle),
    so an edged carve is narrow and deep. Depth follows the load
    (g cos θ + v²κ)/g. The berm goes to the outside of the turn and grows with v²κ.
  - **Landing crater.**
- **Prominence.** loose × lerp(0.4, 1, smoothstep(3°, 24°, slope)):
  ~1 cm prints on flat reg, ~3-4 cm on a slip face.
- **Collision** is unchanged: the deformation is visual only.

Sand emission (`game/fx/sand_spray.gd`): `E = 4 v + 1.8 v² |κ|` (plus braking),
styled after the owner's wake reference (crisp streaks, no smoke):
- **Wake ribbon** (`wake_ribbon.gdshader`): a bright core streak inside a softer
  sand sheet laid behind the blade. It fades over 1.6 s, widens when braking or
  carving, and spreads as it settles.
- **Spray streaks:** velocity-aligned crossed quads fanned back and to the
  outside of the turn, tighter the harder the carve, plus a few heavier grains
  that arc and fall.

## 5. Look

Forward+ (ADR 0003) with:
- volumetric fog (thin, warm, sun scattering)
- SSAO and SSIL, MSAA 2× plus SMAA
- the desert-drive sand shader revision, with no pixel paths and sparse glints
- the original vegetation and oasis geometry (`world/vegetation.gd`, `world/oasis.gd`)
  with painterly textures (`game/art/painterly/`, generated by
  `tools/art/gen_painterly_veg.py` on the same atlas layouts: smooth vector-painted
  blades, leaflets, reeds, twigs, dates, bark plates, palm leaf scars, ground
  tiles) and smooth-filtered shaders (`veg_card_smooth`, `uv_smooth`), switched
  on by `Vegetation.painterly` in the journey
- a distant dust haze: depth fog that keeps the foreground clear and swallows
  the horizon, a low height layer, sun scattering and thin volumetric fog
- turquoise oasis water with depth fade, edge foam and subtle screen-space
  reflections (`water_smooth.gdshader`)

Pixel-art assets remain only in The Room (`game/main.tscn`).

## Evidence (tools)

- `tools/sand_shots.tscn` (run with `--fixed-fps 30`): prints on flat sand and on a slip face, a carved S-turn, and the same trail after 50 s, plus deformation field dumps.
- `tools/journey_shots.tscn`: stills at each part of the route and time of day.
- `tests/journey_test.tscn`: 33 headless checks covering the bake, surf physics, prints and carving, wells, astronomy and jinn.


## 6. Third-party CC0 assets (journey)

All found on GitHub (the only asset host reachable from the build container),
each with a CREDITS.md next to it in `game/art/third_party/`:

| Asset | Source | License | Use |
|---|---|---|---|
| Mannyquin body + DEF humanoid skeleton | [Cat's Godot 4 Souls-Like Template](https://github.com/fruitiestpunch/cats-godot4-modular-souls-like-template) | Unlicense / CC0 | base of the boy (tools/blender/build_boy2.py) |
| MeleeLib (85 retargeted clips) | same | Unlicense / CC0 | heavy two-handed combo, charge/release, rolls, guard/parry, hurt/death, landings, ladder climbing |
| Rocks, stones, bushes, agave, grass, jars | [Polygonal Mind CC0 (GLB)](https://github.com/ToxSam/cc0-models-Polygonal-Mind) | CC0 | sandstone formations, scatter, agave in the troughs and by the oasis, pottery at the wells and ksour |
| Palms, grass, plants, dead trees, stones, dry bushes | [flo-bit Low Poly Nature Pack](https://github.com/flo-bit/low-poly-asset-packs) | CC0 | oasis grove, reg scatter |
| Takouba | [KayKit Character Pack: Adventurers](https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0) `sword_2handed` | CC0 | narrowed and scaled into the oversized takouba |

The daraa: no CC0 poncho was reachable (Arweave/itch/OpenGameArt are blocked here),
so a poncho is modelled as a rectangle with a head opening, draped over the A-posed
body by Blender's cloth simulation, then styled as a daraa (V-neck, embroidery,
pocket, hem band) and skinned by weight transfer.
