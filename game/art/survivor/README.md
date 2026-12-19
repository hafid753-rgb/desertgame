# North | Tevragh Zeina

The GLB includes a portrait texture, custom head and kit, and the original 52-joint shooter skin. Keep North.glb.import beside it for Godot humanoid retargeting. The downloadable model contains the character likeness. Keep it private unless you want to distribute it.

## Preview

Open Showcase.tscn in Godot 4.7.2. Drag to rotate. F switches between portrait and full body. Space cycles through the reach, retargeted rest and relaxed poses. These are pose checks. No animation clips or facial controls are embedded.

## Shooter

The local shooter uses North for ShooterHero. Raiders retain the original Vitruvian character. Launch with -- classic_hero to select the original player. A full shooter run still needs the original project's private AGLS exports. The test uses empty animation libraries to isolate rig and material setup.

    godot --headless tests/survivor_rig_test.tscn

To regenerate from the root of desertgame, use Python with NumPy and SciPy. The generator reads the embedded portrait from the existing GLB. An optional PNG argument replaces that texture. UVs are calibrated for the supplied portrait.

    python -B tools/vitruvian/build_survivor.py

The portrait and costume are artistic interpretations. Only the body is rigged. Scarf and bag follow bones without cloth simulation. Inspect the shoulder strap and pouches during rolls and ledge grabs before shipping. The model has not been profiled on a phone.

The body, original garments and rig derive from the Vitruvian CC0 assets by Sean Buckley and Olaf Delgado-Friedrichs via CharMorph-Vitruvian and VitruvianGodot. See game/art/third_party/vitruvian/CREDITS.md in desertgame.
