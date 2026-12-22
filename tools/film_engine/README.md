# The teaser's sword shot, in Godot

Work in progress: the last shot of the teaser film (`tools/teaser`) drawn by the game engine, so that the boy, the dunes and the
sky of the game can look the way they do in the film. Godot ignores this folder (`.gdignore`); it is a working copy that is kept
here for safety until the scene moves into `game/film/`.

- `scene/`: the scene itself. `film_scene.gd` sets everything for a moment of the film, `film_boy.gd` poses and lights the boy on
  the graphics card (`boy/*.glsl`), `film_look.gd` is the film's lens and print (`look/*.glsl`), `film_*.gdshader` are what sand,
  cloth, skin, hair and metal are made of. `match.tscn` renders single moments to be laid beside the film's own pictures.
- `tools/`: the Python that turns the film's data into what the scene loads, and that measures the pictures against the film.
  They expect `FILM_WORK` to name a folder that holds the film's work folder (`tz`) and the engine's (`gm`).

The scene's data (desert, sky, cloth and hair motion, about 700 MB before packing) is not here yet. PC only (Forward+).

Credits are those of the film, see `tools/teaser/README.md`.
