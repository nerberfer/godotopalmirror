# 3D enemy experiment (code-built models)

Test 3D versions of the Sandstone Halls enemies (floors 1-2): Sand Sentry, Dune Burrower, Scarab Swarmer.
Not wired into the game yet; the sprites are still what spawns.

- `glb_kit.py`: small toolkit that builds low-poly, flat-shaded, pixel-textured meshes in Python and writes .glb
  (nearest filtering, ~40 texels per metre like the walls, inverted-hull black outline, node hierarchy,
  baked animations). No Blender needed.
- `sandstone_enemies.py`: the three enemies. The Sentry is built to the silhouette of `art/sand_sentry_concept.png` and textured with that art: every face that the art shows is projected from it, and the eyes are separate spheres so they can look around. The back and sides use tiles cut from the art. Earlier versions: `sand_sentry_obelisk.glb`, plus `sand_sentry_v2()` in the code.
  `assets/models/enemies/*.glb`. Colours are sampled from the existing sprites.
- Animations: Sentry `idle`, `charge_bolt`; Burrower `idle`, `bite`; Scarab `fly`, `dive_windup`.
  Godot imports them into an AnimationPlayer.
- Models face +Z (glTF forward). Godot's forward is -Z, so turn the model 180° under the enemy node.
- `preview/`: tiny Godot project that renders shots at 480x270 (copy the .glb files to `preview/models/`,
  the tileset atlas next to `project.godot`, and write a `jobs.json`). It has a `.gdignore` so the game
  project skips it.
- `art_project.py`: the projection step used for the concept-art versions. The model is built in metres so that,
  seen from the art's camera, it covers the drawing. Faces that the art shows (facing that camera and not hidden
  behind another part) get the art. Everything else gets a tile cut from the art.
- The Dune Burrower follows `art/dune_burrower_concept.png`, which is a side view. The model's +Z side is that view,
  and its head points to -X. `burrower_rig.py` (v3) skins it on a spine of joints; the tail and coil lie BURY m under
  the floor so only the neck and head show, out of a sand mound (`Hump`). Clips `idle`, `bite`, `slither`, `slam` (the
  Sand Wave: rear up, head into the sand at 1.2 s), `burrow`, `erupt`, `die`.

# Spore Puffer (Grotto, floors 3-4)

- `spore_rig.py` (Dec 19 2026): writes `assets/models/enemies/spore_puffer.glb` from sprite frame 0, at the sprite's size and
  place (origin = the enemy's hover origin). The head ellipsoid is painted from the drawing (straight on at the front, the same
  skin with the eye band painted out at the back, part of the drawn light taken out), with a crown of green spikes, three eye
  balls with glowing pupils, a mouth underneath, and eight tentacles on six-joint chains. One skinned mesh; clips `float`,
  `charge_spore` (pod leaves at 1.0 s), `stunned` and `spin_web` (the spore web: three pods spat, the front tentacles whirling round to spin it, then a kick at 2.4 s; `WEB_*` match `SporeWeb`'s timeline). `tools/qa/toad_shot.gd` with `QA_ENEMY=puffer QA_FORCE=Spore QA_LOOK=2.4`
  shows it in game.
- Tentacle drag (Dec 20 2026; Drayton: "the legs are a bit stiff sometimes"): the clips' sway has a second, faster wobble
  per tentacle, and in game `scripts/Visual/tentacle_drag.gd` (a SkeletonModifier3D, added by `EnemyModel.drag_prefix = "T"`)
  bends every `T<i>_<k>` chain back against the puffer's own movement on a springy lag, so they trail and swing when it
  drifts or stops. Any model can use it: name its chains `<prefix><i>_<k>`.

# Arcanist hands and staffs

- `arcanist_rig.py` (Dec 15 2026, workshopped with Drayton): run with no arguments to write the Arcanist's hands
  (`assets/models/hands/hand_arcanist_*.glb`, the Scholar glove Drayton picked) and the four staffs
  (`assets/models/staff/staff_<ash|bone|crystal|storm>.glb`). `concepts DIR` writes the other hand directions
  (rune-marked, artificer) for comparison. `hands_rig.py`'s `arcanist` builds the same Scholar glove.
- Staffs: origin at the middle of the grip, shaft along +Y, turned so their face (gem bezel, skull, cradle, leaves)
  looks at the player as `Offhand3D.STAFF_BASIS` holds them. Nodes `GemSocket` (the game sets the equipped staff gem
  there) and `Tip` (the spell-coloured cast glow). Drayton: no scrolls shown on the staff, and a thinner outline
  (`STAFF_OUT`) than the hands and weapons.

# Deaths (Dec 20 2026)

Every 3D enemy's rig script also writes a `die` clip (the Sentry a `die_heavy` too), played once and held by
`EnemyModel` when it dies, then it goes in its own way (`death_end` on the scene's Model node). The Sentry's
blocks are built from uneven shards (`BlockTop0..`, cells of a jittered lattice, so the cracks don't read as a grid)
so its clip can crumble them one at a time; the toad's and the
puffer's clips swell up to the moment they burst (`death_pop`). See the "3D enemy reactions" note in CLAUDE.md.

# Opalbuster (Amethyst, floors 5-6)

- `opalbuster_rig.py` (Dec 20 2026): writes `assets/models/enemies/opalbuster.glb` after the sprite. Unlike the toad and puffer
  it isn't projected from the art: the sprite is a faceted crystal brute, so every part is a faceted lump (the convex hull of a
  jittered ellipsoid, needs scipy) coloured from the sprite's palette by which way each facet faces (lit lavender plate on top,
  plum body on the sides, shadow underneath), plus six-sided crystals (the back ridge, the crown, the gauntlets of crystal rubble).
  Rigid parts on a hierarchy: Hips > Torso > Head > Jaw, ShoulderR/L > ForeR/L (HeldShard in the right fist), BackShard on the left
  shoulder; LegR/L > ShinR/L > FootR/L, feet planted by a two-bone solve (`leg_ik`). `fists_clear` keeps the gauntlets out of the
  floor and `grounded` lays the death poses on it. `--check` prints the lowest foot and fist point per clip.
- Clips: idle, walk, charge_windup, charge, slam (strike 0.9), throw (rips BackShard off and hurls it, release 0.85), stunned,
  leap_windup and leap_air (the Traverse leap), land, die, die_heavy. Death end "shatter" (`EnemyModel._shatter_step`).
