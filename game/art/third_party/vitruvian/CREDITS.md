# The shooter's man (Vitruvian)

Built by `tools/vitruvian/build_man.py` and `tools/vitruvian/build_hair.py`
(no Blender needed for the body; the hair needs the `bpy` module).

- **Body, clothes (T-shirt, trousers, shoes), head, eyes, skin textures**:
  the "Vitruvian" character, **CC0 1.0**, by Sean Buckley and Olaf
  Delgado-Friedrichs (from Antonia Polygon), via
  [CharMorph-Vitruvian](https://github.com/Upliner/CharMorph-Vitruvian) and
  [VitruvianGodot](https://github.com/ibrews/VitruvianGodot) (Agile Lens,
  MIT code; see LICENSE_VitruvianGodot_MIT.txt). Credits in those repos:
  SirMaxim (skin LUT), Upliner (rigging), Mindfront (eyebrows), J Hill
  (lacrimal/sclera textures).
- **Morph** (male, Middle-Eastern/African mix, lean build): CharMorph-Vitruvian's
  CC0 morphs (`morphs/L2`), weights in build_man.py; joints refit with its
  `joints/Mixamo.npz`.
- **Skin**: CharMorph-Vitruvian's light/dark 4K skin maps blended 0.82 dark,
  baked as VitruvianGodot's bake_skin_textures.py does.
- **Hair**: CharMorph-Vitruvian's "SlickedBack" guide strands (CC0) cut to a
  short crop and carded with VitruvianGodot's build_vitruvian_hair.py
  functions; `hair_card.gdshader`, `mouth_interior.gdshader` and
  `vit_hair_atlas.png` / `vit_fabric_n.png` / eye and mouth textures are
  VitruvianGodot's (MIT / CC0).
- VitruvianGodot's Mixamo clips are **not** used (dropped from the body file):
  the man plays AGLS animation only.
- **Weights**: one seam vertex on the right ring fingertip came weighted to the
  little finger's first bone (a needle out of the hand when the fingers
  curled); `tools/vitruvian/fix_weights.py`, which build_man.py runs, gives it
  its twin's weights.
