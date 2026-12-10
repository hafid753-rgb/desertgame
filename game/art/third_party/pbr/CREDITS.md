# Photoscanned PBR materials (realistic shooter look)

All CC0 (public domain). Used by `game/shooter/pbr_materials.gd`.

| Files | Source | Licence | Fetched from |
|---|---|---|---|
| `aerial_beach_01_diff_2k.jpg`, `aerial_beach_01_rough_2k.jpg` | Poly Haven, "Aerial Beach 01" (downscaled from 4K) | CC0 | github.com/DetectiveToaster/DesertGodot `Textures/Desert1` |
| `aerial_beach_01_nor_gl_2k.png` | Derived from the same set's CC0 displacement map (`aerial_beach_01_disp_4k.png`) with Godot's own `Image.bump_map_to_normal_map` (scale 32, run by `tools/realism/bump_to_normal.tscn`; checked against ambientCG Rock023's own OpenGL normal map); the set's own EXR normal uses a compression Godot cannot read | CC0 | same |
| `clay_plaster_diff_2k.jpg`, `clay_plaster_arm_2k.jpg`, `clay_plaster_nor_gl_2k.jpg` | Poly Haven, "Clay Plaster" | CC0 | github.com/idoraz1/ValTrainer `ValTrainerGodot/assets/textures/clay_plaster` |
| `rough_linen_diff_1k.jpg`, `rough_linen_arm_1k.jpg`, `rough_linen_nor_gl_1k.jpg` | Poly Haven, "Rough Linen" (the daraa and hawli weave, `game/shooter/character_realism.gd`) | CC0 | github.com/jacob-sabella/gd-dawlings `assets/textures/rough_linen` |
| `rock023_alb.png`, `rock023_nrm.png`, `rock023_rough.png` | ambientCG, "Rock023" (split from Terrain3D's packed `rock023_alb_ht` / `rock023_nrm_rgh`) | CC0 | github.com/TokisanGames/Terrain3D `project/demo/assets/textures` |

The sky is Sky3D (`addons/sky_3d`, MIT, TokisanGames); its own third-party
textures are listed in `addons/sky_3d/ThirdParty.md` (Milky Way panorama by
ESO/S. Brunier, CC BY 4.0; moon map, MIT).
