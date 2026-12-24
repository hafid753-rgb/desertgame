# Agents (Codex, Claude): read first

- **AGLS animation data.** The shooter needs the private AGLS Godot export in `game/art/third_party/agls/` (gitignored, never committed here). Install it with `bash tools/codex_setup.sh`. It pulls branch `godot-export` of the private repo `hafid753-rgb/agls`, which needs read access to that repo. Without it, `shooter.tscn` has no animations and `tevragh_zeina.tscn` opens as a map survey.
- **Work branch:** `shooter-realism`. The full state and history are in `docs/AGENT_HANDOFF.md`.
- **Never commit AGLS assets** (GLBs, curves JSON, `mm/`) to this public repo.
- **Tests:** `godot --headless --fixed-fps 30 --path . res://tests/climb_test.tscn`, `res://tests/shooter_test.tscn` and `res://tests/stride_test.tscn` (that one with `--fixed-fps 60` too).
