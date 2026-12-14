# 3D enemy experiment (code-built models)

Test 3D versions of the Sandstone Halls enemies (floors 1-2): Sand Sentry, Dune Burrower, Scarab Swarmer.
Not wired into the game yet; the sprites are still what spawns.

- `glb_kit.py`: small toolkit that builds low-poly, flat-shaded, pixel-textured meshes in Python and writes .glb
  (nearest filtering, ~40 texels per metre like the walls, inverted-hull black outline, node hierarchy,
  baked animations). No Blender needed.
- `sandstone_enemies.py`: the three enemies. The Sentry follows the bleeding-eyes concept art; the first obelisk version is kept as `sand_sentry_obelisk.glb`. `python3 tools/models/sandstone_enemies.py` writes
  `assets/models/enemies/*.glb`. Colours are sampled from the existing sprites.
- Animations: Sentry `idle`, `charge_bolt`; Burrower `idle`, `bite`; Scarab `fly`, `dive_windup`.
  Godot imports them into an AnimationPlayer.
- Models face +Z (glTF forward). Godot's forward is -Z, so turn the model 180° under the enemy node.
- `preview/`: tiny Godot project that renders shots at 480x270 (copy the .glb files to `preview/models/`,
  the tileset atlas next to `project.godot`, and write a `jobs.json`). It has a `.gdignore` so the game
  project skips it.
