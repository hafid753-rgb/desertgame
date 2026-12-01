# ADR 0003 — Godot 4.7.2 and Forward+ for the journey demo

**Status:** accepted, 2026-11-29 (owner: "use what you deem fit"; "yes, do the switch")

## Decision

- Move from Godot 4.6.3 to **4.7.2-stable** (supersedes the version line in ADR 0001).
  4.7 adds `DrawableTexture2D` (GPU stamping used by the sand deformation, after
  Flynsarmy/gd-snow-project, MIT) and the desert-drive work already ran on 4.7.2.
- Desktop renderer: **Forward+** (volumetric fog, SSAO/SSIL, TAA, better shadows) for the
  journey demo's look. `rendering_method.mobile` stays `mobile` so Android exports still
  use the Mobile renderer; mobile tuning is deferred by the owner.

## Verification

Headless suites on 4.7.2: combat 97/97, village 29/29. CI pins 4.7.2.
