# 3D enemy experiment (code-built models)

Test 3D versions of the Sandstone Halls enemies (floors 1-2): Sand Sentry, Dune Burrower, Scarab Swarmer.
Not wired into the game yet; the sprites are still what spawns.

- `glb_kit.py`: small toolkit that builds low-poly, flat-shaded, pixel-textured meshes in Python and writes .glb
  (nearest filtering, ~40 texels per metre like the walls, inverted-hull black outline, node hierarchy,
  baked animations). No Blender needed.
- `sentry_body.py`, `sentry_rig.py`: the Sand Sentry in the game (sculpted all round; shapes and colours in the first, skeleton and clips in the second). `python3 sentry_rig.py [out.glb]`.
- `sentry_boss_rig.py`: the Unblinking Sentry (the sandstone boss), the same tower with a crown and shoulders added to `sentry_body`'s and `sentry_rig`'s tables, and its fight's clips. `python3 sentry_boss_rig.py [out.glb]`.
- `scarab_body.py`, `scarab_rig.py`: the Scarab Swarmer in the game (Dec 21 2026). `python3 scarab_rig.py [out folder]`, 8 s, about 39,500
  triangles. Shell, head and belly are sculpted, the rest are rigid parts so its death can crumble it a piece at a time; only the belly
  and the four wings are skinned (each wing on five joints, so it bends and never goes edge-on as a flat card). It faces +Z. Clips `fly`,
  `dive_windup`, `dive`, `crash`, `stunned`, `rise`, `die`. Never name a part `Shell...`: `EnemyModel` draws those as an outline only
  (the old Sentry's blocks), and its back came out flat black in the game while the preview looked right.
- `sun_fx.py`: the Scarab Queen's attack indicators (`assets/models/fx/sun_ring.glb`): sandstone flags, lapis tiles and gold crown rays, with `geodeback_fx.py`'s piece names, so a `GeodeRing` can wear either set.
- `scarab_boss_rig.py`: the Scarab Queen (Dec 22 2026), the Swarmer's builder in other colours with a shovel, sunstones and its own 15
  clips. `python3 scarab_boss_rig.py [out folder]`, 9 s, about 82,000 triangles, half of them the preview outline. Feet on the floor
  are solved to their spots (`plant`).
- `sandstone_enemies.py`: the older three enemies. This Sentry (`sand_sentry()`, now written as `sand_sentry_v3.glb`) is built to the silhouette of `art/sand_sentry_concept.png` and textured with that art: every face that the art shows is projected from it, and the eyes are separate spheres so they can look around. The back and sides use tiles cut from the art. Earlier versions: `sand_sentry_obelisk.glb`, plus `sand_sentry_v2()` in the code.
  `assets/models/enemies/*.glb`. Colours are sampled from the existing sprites.
- Animations: Sentry `idle`, `charge_bolt`, `laser`, `shockwave`, `stunned`, `die`, `die_heavy`; Burrower `idle`, `bite`. The Scarab is `scarab_rig.py`'s (below).
  Godot imports them into an AnimationPlayer.
- Models face +Z (glTF forward). Godot's forward is -Z, so turn the model 180° under the enemy node.
- `preview/`: tiny Godot project that renders shots at 480x270 (copy the .glb files to `preview/models/`,
  the tileset atlas next to `project.godot`, and write a `jobs.json`). It has a `.gdignore` so the game
  project skips it.
- `art_project.py`: the projection step used for the concept-art versions. The model is built in metres so that,
  seen from the art's camera, it covers the drawing. Faces that the art shows (facing that camera and not hidden
  behind another part) get the art. Everything else gets a tile cut from the art.
- The Dune Burrower (v4, Dec 21 2026) keeps the look of `art/dune_burrower_concept.png` (its head points to -X) with nothing
  projected from the drawing. `burrower_body.py` builds the skin (overlapping rings with plates and a keel on the back and folds
  on the belly, and a texture painted from that same relief), the legs, and the mouth: a lobed lip, a ribbed throat, three rows
  of solid teeth and the ridged hooks. `burrower_rig.py` lays it on one chain of joints; under the floor it runs on into a short
  stub (`STUB_DEPTH`) and only the neck and head show. Clips are poses blended as directions along the body, with a lag up from
  the base, travelling bends (`ripple`) and rings of muscle (`squeeze`): `idle`, `bite`, `slither`, `slam` (the Sand Wave: rear up,
  head into the sand at 1.2 s), `burrow`, `erupt`, `stunned`, `die`. The heap (`Hump`) and craters (`Dirt*`) are only shapes: the
  game draws them with `LiveSand`. `python3 tools/models/burrower_rig.py` writes the .glb in about 3 s (numpy, scipy, pillow).
- The Elder Burrower (the sandstone boss, Dec 22 2026) is the same model with another look and more clips: `burrower_boss.py` calls
  `burrower_rig.dune_burrower(look, more)` (bone-grey plates, a crest of horns, wine-red flanks, longer hooks) and adds `scythe_high`,
  `scythe_low`, `scythe_both`, `slam2`, `slam3`, `breach`, `beach`, `beached`, `dive` and `die_beached`. Its times match
  `AbScythe`, `AbSandWave`, `AbHunt` and `AbBeach`. `python3 tools/models/burrower_boss.py` writes it in about 6 s. The plain
  Burrower's .glb doesn't change with it.
- `write_glb(..., mip=True)` asks for smaller copies of the textures at a distance (`EnemyModel` makes them, since the importer
  doesn't for textures kept inside the .glb), so fine detail doesn't flicker.

# Toad Leaper (Grotto, floors 3-4)

- `toad_body.py` (Dec 22 2026, the starved Mossback) sculpts him with `sculpt_kit.py`, the mouth open by `JAW_REST` 26 degrees so it can be
  hollowed out (`mouth`), and paints him by `zones` (skin, moss, stone, pale belly, wounds, bone, eye sockets). He is four sculpts (`PARTS`: trunk and head, arms,
  thighs, shins), because folded limbs that touch in one skin web together when they part. `jaw_lip` gives the skin under the gap wholly
  to the jaw, so the mouth can shut. Teeth, the one eye, five clumps of fungus stalks and the moss tufts are laid on as separate meshes.
- `toad_rig.py` hangs it on 18 joints and writes `assets/models/enemies/toad_leaper.glb` (about 35 s). Clips are made of channels
  (`pose`): hands and feet are placed on the floor and the arms and legs solved to them. His belly rests on the floor, so `grounded`
  presses it flat as he sinks and lifts him only when it can't flatten more. `springy` lets the belly, the throat and each clump of
  stalks lag and wobble. The game's moments: `tongue` and `hop_windup` 1.0 s, `swipe` 1.2 s, `die` bursts at 2.5 s.
- `clip_kit.py`: the key curves and contact shudder he and the Opalbuster share.
- `toad_concepts.py` (Dec 22 2026): three still directions for reworking him (horned, moss, brood), low and wide like a real toad.
  `python3 toad_concepts.py OUT_DIR [--open]`, about 30 s. Not used by the game.

# Spore Puffer (Grotto, floors 3-4)

- `wisp_boss_rig.py`: the Unbroken Wisp (Dec 23 2026), built with the wisp's parts (`wisp_rig.py`, `wisp_concepts.py`), three smooth rings under `Gyro0..2/Spin0..2`
  that `WispBoss` turns. A ring leaves the body at `RELEASE` 1.2 s of its clip. Sounds: `tools/audio/make_wisp_boss_sfx.py`.
- `spore_boss_rig.py`: the Sporemother (Dec 22 2026), built with the puffer's sculpt and rig (`spore_puffer(more)` hands it the clip helpers);
  27 s, about 38,000 triangles. Its clips' times are the consts of `AbPuffer*`. `spore_fx.py` writes her ring's pieces
  (`fx/spore_ring.glb`).
- `spore_body.py` sculpts the head with `sculpt_kit` and builds the tentacles, eyes, lids, teeth and pod; `spore_rig.py` has the
  skeleton and the clips and writes `assets/models/enemies/spore_puffer.glb` (about 25,000 triangles, 11 s), at the sprite's size and
  place (origin = the enemy's hover origin). Eight tentacles on ten-joint chains (`T<i>_0..9`). Clips `float`, `charge_spore` (the pod
  leaves at 1.0 s), `stunned`, `die` and `spin_web` (three pods spat, the front tentacles whirling round to spin the web, then a kick at
  2.4 s; `WEB_*` match `SporeWeb`'s timeline, and its `SPINNERS` name the front tentacles' last two joints). In game:
  `tools/qa/toad_shot.gd` with `QA_ENEMY=puffer QA_FORCE=Spore QA_LOOK=1.7`.
- Tentacle drag (Dec 20 2026; Drayton: "the legs are a bit stiff sometimes"): the clips' sway has a second, faster wobble
  per tentacle, and in game `scripts/Visual/tentacle_drag.gd` (a SkeletonModifier3D, added by `EnemyModel.drag_prefix = "T"`)
  bends every `T<i>_<k>` chain back against the puffer's own movement on a springy lag, so they trail and swing when it
  drifts or stops. Any model can use it: name its chains `<prefix><i>_<k>`. `drag_follow` (seconds a joint) makes the swing run
  down the chain instead of bending it all at once.

# Vine Lasher (Grotto, floors 3-4)

- `toad_boss_rig.py` (Dec 22 2026; needs scipy and scikit-image): the Gulping Mossback, `toad_boss.glb`. The Toad Leaper's body and skeleton
  (`toad_body`, `toad_rig`) with a huge gullet, horns, tusks, a crest and loose cheeks (their own mesh and bones), and its own 20 clips.
- `hydra_rig.py` (Dec 22 2026; needs scipy and scikit-image): the Thorn Hydra, the Grotto boss, built from `vine_rig`'s traps, leaves and bark: `hydra_boss.glb`
  (three necks bound straight, posed in game by `HydraNecks`; keep `ROOTS`, `NECK_N`, `NECK_SEG` in step) and `hydra_parts.glb` (the loose heads and the
  hedge's brambles). About 17 s.
- `vine_rig.py` (Dec 20 2026; needs scipy): writes `assets/models/enemies/vine_lasher.glb` from sprite frame 0, at the sprite's
  size (about 3 m tall, origin on the floor). The Thorn hydra: a flytrap with two lobes hinged at the back (`Upper`, `Lower`
  under `Head`), their skin the drawing's own greens projected straight on, a pink inside from the drawn maw that glows
  toward the throat, interlocking teeth and a crest of spines; a thorny S-shaped stalk (`S0..S4`) with leaves, the bud on
  its branch (`B0`, `B1`), four arched root legs (`L<i>_0..2`), a mossy soil mound with broad leaves, and two barbed whip
  vines (`W0_0..9` on the right/+X, `W1_0..9` on the left, bound straight out along `VINE_AZ`, `VINE_SEG` 0.62 m apart) with
  hooked thorns, leaf tufts and a lesser trap on each end (`W<v>U`/`W<v>L` jaws; `mini_trap`). Vine poses are built with
  `vp`/`vine_q` (per joint inward/pitch/world yaw, mirrored per vine) or, for vines that lie on the floor, `lay` (each
  segment's heading and climb). Its shapes (`Builder`, `sphere`, `cone`, `torus`) are in `rig_shapes.py`. Clips `idle` (sway, one hungry snap, each vine in a
  loop on the floor, neck and lesser trap raised), `whip_l`/`whip_r` and `whip_hl`/`whip_hr` (the High-low whip, low or high first, starting on your
  left/right: the first vine winds alone, the plant crouching for a low sweep (`crouch`) or stretching up for a high one
  (`rise`), and sweeps from 1.2 s; the other winds the other height and sweeps from 2.52 s; both heads bite the floor at
  3.09 s; `W_*` mirror `AbVineWhip`), `stuck` (the vines snaking over the floor to the buried heads, heaves
  running down them), `rip` (tears free by 0.45 s, coiled again at 1.6 s), `latch_0`/`latch_1` (that vine cocks into an S
  and thrusts out at `L_STRIKE` 1.2 s; in game `VineReach` stretches it the rest of the way to the head, then it coils),
  `stunned`, `die` (wilts onto the floor, the vines limp and curling up, `v_limp`; the scene's `death_end` swallow pulls it under). The lobes are built at their rest
  opening (`REST_OPEN`), so clip rotations are offsets from it. `glb_kit.Material.emissive_img` gives a material an
  emission map of its own (the throat glow). `vine_lasher(extra)` takes a hook that adds parts before binding.
  Head detail (Drayton, Dec 21 2026: the open mouth was "just two basic ovals with a clean line around the rim"):
  `build_trap` builds both lobes and everything on them, for the main trap (`main`) and, coarser and with fewer parts,
  the lesser traps. Each lobe is ribbed like a clam (`RIBS` ridges fanning from the hinge, `_ridge`, `RIB_Y`), its rim
  scalloped by them (`deform`, `RIB_R`; shell, inside, lip and teeth all go through it so they meet) and swelling into a
  fleshy edge (`RIM_SWELL`), with a rolled lip over it (`build_lip`, `LIP_R`: green on the shell side, red on the mouth
  side), the drawing's skin blushing red toward the rim (`blush`); curved fangs of mixed sizes (`fang`, every third
  one big) and a row of small raking teeth inside; the inside is a ribbed cup deepening toward a dark throat at the
  hinge (`inner_point`; the throat a glowing ring round a black hole on `Head`), its texture veined from the throat
  out (`maw_texture`, the veins glow: `VEIN`), with glowing glands and trigger hairs (`build_inside`), nectar beads on
  the outside of the rim (`build_beads`) and strands of drool between the lobes skinned to both, so they stretch
  as it opens (`build_drool`); a collar of red-veined sepals cups the back of the trap. Sheet:
  `/mnt/project-files/vine-lasher-3d/head_detail_v1.png`.
- `vine_concepts.py`: the three directions Drayton chose from (a thorn hydra, a strangler bloom, a root warden), as
  `vine_lasher_<a|b|c>.glb` blockouts in a folder you give it (not the game's assets).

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
`EnemyModel` when it dies, then it goes in its own way (`death_end` on the scene's Model node). The older Sentry's
blocks are built from uneven shards (`BlockTop0..`, cells of a jittered lattice, so the cracks don't read as a grid)
so its clip can crumble them one at a time; `crack_seams` paints dark stone cracks along about half the seams, and
each block has an invisible `Shell<Block>` box that only carries the outline. The toad's and the
puffer's clips swell up to the moment they burst (`death_pop`); the toad then melts in a shader (`EnemyModel.MELT_SHADER`).
The Burrower's `Hump` is a round heap (no ridge over the coil) and its `die` keeps the neck's base arching up out of it. See the "3D enemy reactions" note in `notes/enemy-models.md`.

# What floors 5-6 share

- `amethyst_kit.py` (Dec 21 2026; why in `notes/enemies-amethyst.md`): the Wisp's crystal for the Opalbuster, the Geodeback and
  its rings. `quartz_mat(name, glow)` is the material (`glow`: texels up from the root that shine pink), `point` one crystal,
  `soak` the light round its foot in a sculpted skin. The violet is `s0..s7` in `wisp_concepts.PAL`: change it there, then run
  `wisp_rig.py`, `opalbuster_rig.py`, `geodeback_rig.py` and `geodeback_fx.py`.

# Opalbuster (Amethyst, floors 5-6)

- `opalbuster_rig.py` writes `assets/models/enemies/opalbuster.glb`: the skeleton, the parts and the clips. The redesign (Drayton,
  Dec 21 2026: "can you give the 3d model a redesign"; the version before was the drawing cut into 12 rigid balloons) has one skin
  that bends, sculpted with `sculpt_kit.py`:
  - `opalbuster_body.py` (Dec 25 2026; why in `notes/enemies-amethyst.md`): `sculpt` (`masses`, `muscles`, `hands`, then `plates` of
    overlapping stone laid in rows by `shingle`), `free_arms` (cuts the arms loose from what they hang against, or the skin between stretches
    into a web when they rise; `JOINED` lists the bones that may share skin), the dark ramps and `zones` that paint it, `shine` and
    `veins` (the light, painted), then the crystals: `club_crystals`, `shoulder_crystals`, `ridge_crystals`.
    `scripts/Visual/golem_collapse.gd` (`STONES`) lists the pieces he breaks into: check them if the body's shape changes.
  - `opalbuster_face.py`: his eyeless head: a plated muzzle, a trap of a jaw, crooked teeth, horns of crystal (`HORN`). `opalbuster_head.py`:
    the crystal materials (dark ones for his body, the bright one for the spear he throws).
  - The joints (`J`, sprite pixels) and node names are the old model's, so its approved clips carried over. A joint's `pts` are the
    skin's points that follow it: `fists_clear`, `aim_fist` and `grounded` go by them.
  - 68,000 triangles. Builds in ~90 s, most of it the walk's arms (`_evened`, cached until the model changes).
- Clips: idle, walk, charge_windup, charge, slam (strike 0.9), throw (Dec 24 2026, `_throw_keys`: the left fist into the floor at DIG_AT 0.42 drives `HeldShard`, a crystal spear
  (`amethyst`), up out of it; `_spear` is its flight in the model's own space, scale x1000 since it rests at 0.001; the right fist
  hammers it from SPEAR_AT at THROW_AT 1.2, where the game's `ThrownAmethyst` takes over), walk (Dec 21 2026, second version: a knuckle-walk, the trunk pitched KNUCKLE_LEAN forward, feet and fists in a lateral sequence a quarter cycle apart, STRIDE 0.5 over WALK_T 0.9 = 2.1 m/s; the fists plant where they land, solved by `aim_fist` at KNUCKLE_N points and cached in `opalbuster_knuckle.json`), stunned,
  leap_windup and leap_air (the Traverse leap), land, die, die_heavy. `die` lands at DIE_DOWN 1.4 and breaks at DIE_BREAK 2.2, `die_heavy` in the air at 0.34: death end
  "collapse" (`GolemCollapse`).
- Kept from the threat pass (Dec 21 2026; Drayton: "more cartoony than threatening"): the graded plum ramp (`grade_rgb`), the small,
  low, forward head (`HEAD_S`, `HEAD_SHIFT`), the jaw always hanging open (`JAW_REST`), sharp uneven crystals. The scene plays it at `model_scale` 1.25 (`GAME_SCALE`): the Rampage's sweep heights are divided by it.
- Attack clips (Dec 20 2026, with the attack redesign): `rampage` (`ab_rampage.gd`'s timeline, `R_*`: since Dec 23 2026 its wind-ups are the boss's `duel_*` shapes, `_rampage_clear`; before: the right club up and
  down into the floor at R_SLAM, the left club's low sweep from its left across at the shins, the right club's haymaker back at
  head height, then it overbalances into `stunned`) and `wreck_windup` (the Wrecker charge's 2 s wind-up: rears up and roars,
  drops low, scrapes its foot, launches at WRECK_AT). Posed from keys (`keyed`: time, pose, curve), with the clubs' far ends put
  on their paths by `aim_club` (a small solve of the shoulder angles against the game's sweep: SWEEP_HALF either side, the low
  one ~0.4 m up, the high one ~1.7 m).
- Animation pass (Dec 21 2026): `keyed` has overlap (`LAG`), 'flow' keys, `hits` and `jolts`; `drive` brings a club straight into a
  solved contact; `charge` is a gallop. The walk's and gallop's arms are solved in parallel (~15 s) and cached in
  `opalbuster_knuckle.json`; editing the hand-posed clips doesn't invalidate it. Clips bake at `FPS` 30.

- The boss's own clips (Dec 23 2026): `stance` (idle on all fours), `duel_slam`, `duel_plough`, `duel_lunge` (one blow each, strike at `BLOW_AT` 1.2; the slam then
  stays stuck `SLAM_STICK` 1.5, the lunge flies `LUNGE_FLY` 0.5), `floored` (3 s on his back, then up), `paw` (the charge's wind-up on all fours, launches at `PAW_AT` 2.0),
  `quake` (both fists into the floor at QUAKE_AT 1.1), `quake_hold` (loop, stuck and hauling), `quake_free`,
  `clash` (two short knocks, `KNOCKS`, then the fists clapped at CLASH_AT 1.2). `opal_pillar.py` builds his pillars, `assets/models/fx/opal_pillar.glb` (whole, and in the pieces it breaks into; no textures, `shaders/enemy/opal_pillar.gdshader` draws them from UVs in metres):
  one six-sided point with bevelled edges and flat bare faces to kick off, slimmer points grown against its foot.

# Reviewing clips

- `clip_review.py <model>` (Dec 21 2026) reads any enemy's .glb and prints, per clip: the longest freeze, how many joints stop on the
  same frame, the biggest jump in turning speed, the loop seam and the lowest foot. `--sheet out.png --clips slam:0.5:1.1 --step 0.0667`
  draws film strips from the front and the side, `--black` their silhouettes, `--glb old.glb` another version to compare. `--turn out.png`
  draws the model from eight sides with small silhouettes under them.

# Sculpting kit

- `sculpt_kit.py` (Dec 21 2026, from the Opalbuster's redesign) builds a body as one volume from signed-distance parts, lays
  plates on it, roughens it, thins, unwraps and paints it, and works out its skin weights. How to use it:
  `.claude/skills/enemy-sculpting/SKILL.md`; worked examples `opalbuster_body.py` and, with a hollow mouth and paint by area
  (`finish(zones=...)`), `toad_body.py`.

# Crystal Wisp (Amethyst, floors 5-6)

- `wisp_rig.py` writes `assets/models/enemies/crystal_wisp.glb`: the Reliquary eye (Drayton picked it, Dec 20 2026, from
  the three directions `wisp_concepts.py` builds: a reliquary eye, a geode bloom, a shard wraith; sheet
  `/mnt/project-files/wisp-3d/wisp_design_directions.png`; the first pass, a plain cage, "looked very basic"). Sprite size
  and place (origin = the hover origin, core 0.885 m up), the sprite's palette. A pink core with an eye (`Eye` > `Iris`,
  `Pupil`: a dark slit that narrows and dilates), held in a gyroscope of two thin crystal rings (`Gyro0/1` tilt, `Spin0/1`
  turn opposite ways; smooth bands, `ring_mesh`: an octagonal section, one colour per face all the way round, the
  inner face glowing, two flush pink studs each; Drayton found the first, segmented rings janky) with three pink shards riding on them (`Shard0`, `Shard2` on the outer ring, `Shard1` on the inner;
  no clip keys them: the Shard volley hides and regrows them), a crown of spires
  (`Crown` > `Spire0..3`), four shoulder clusters (`Plate0..3`), a `Keel`, and three braided ribbon tails on chains
  `T0..T2_0..8` (`EnemyModel.drag_prefix = "T"`). Shared helpers in `wisp_concepts.py`: `gem()` bevels every facet (a
  rim one step lighter round an inset face) and glows the facets that face a point (the core) from an emission map
  (`PAL`, one strip of colours with their glow); `skinned_strip()` makes the ribbons. Clips (every one keys every rigid
  node, `full()`, so no clip leaves a pose behind): `float`; `sight` (the Sight lance: rings upright round the eye like a
  gunsight, spinning, stopping dead at LANCE_LOCK 0.9 s, fire at LANCE_FIRE 1.2 s, held
  upright while the beam sweeps LANCE_SWEEP 1.4 s, SIGHT_LEN 2.9 s); `ring_throw` (the outer ring tips flat,
  is drawn back to the side and flung at RING_THROW 1.2 s); `volley` (rings half up and whirling, a recoil at each of
  VOLLEY_SHOTS 1.2/1.6/2.0 s); `open` (the Exposed pose: the volley's regrow); `grounded` (2.4 s: tumbles onto its side,
  lies dazed, rights itself from GROUND_RIGHT 1.9 s); `blink_out`/`blink_in` (eye shut, rings folded flat); `die`;
  `charge_bolt` (unused). The game's attack timings mirror these constants (`ab_sight_lance.gd`, `ab_ring_saw.gd`,
  `ab_shard_volley.gd`, `ab_grounded.gd`, `ab_blink.gd`). Wired in `crystal_wisp.tscn` (`death_end` "dry"), with a pink
  `CoreLight`. Since Dec 21 2026 the model itself is `wisp_body.py` (`build_body`: `quartz` crystals with a baked glow at
  the root, the iris, the lids `LidU`/`LidL`, tails of `TAIL_JOINTS` 9), which keeps the concept's parts and joint names; the
  concept file keeps the first version and the shared helpers. In-game shots: `tools/qa/toad_shot.gd` with `QA_ENEMY=wisp QA_LOOK=1.6 QA_DIST=6 QA_FORCE=SightLance`
  (or RingSaw, ShardVolley, Grounded, Traverse).

# Geodeback (Amethyst, floors 5-6)

- Now (Dec 21 2026; it replaces what the bullets below say about legs, tail, neck skin, crown bowl, idle, walk, stunned and
  death; reasons in `notes/enemies-amethyst.md`): `geodeback_body.py` sculpts neck, tail and legs with `sculpt_kit` (so
  `geodeback_rig.py` also needs bpy) and gives the rig `LEGS` (hip, knee, foot), `ANKLE`, `TAIL`, the skin's weights and
  where the leg stones sit (`scutes`). The rig adds `LegStones`, `LegCrystals` on bones `Spur<k>`, the crown (`CROWN`,
  `crown_r`, `build_geode`) and the wandering seams (`warp`, then the borders eased). `pose(feet=)` takes a fourth number
  a foot, how far its toes droop; `reach` solves each leg (Hip, Shin) to its foot; `TUCK` is how far the hiding shell
  drops. About 70k triangles, built in 15 s.
- `geodeback_fx.py` (Dec 21 2026): `assets/models/fx/geode_ring.glb`, the slabs, crystals and shard its ring attacks are made of
  (`scripts/Visual/geode_ring.gd`), in the rig's own stone and crystal textures: rerun it after changing `STONE` or the crystal (`amethyst_kit.py`).
- `geodeback_rig.py` (Dec 20 2026; needs scipy and scikit-image): a full redesign (Drayton didn't like the sprite's art;
  he picked the "cracked geode tortoise" of three blockouts, `/mnt/project-files/geodeback-redesign/three_directions.png`),
  so it is built from parts, not blown up from the drawing, in the sprite's palette. A smooth skinned flesh mesh (head with
  hooked beak and stone brow, elephant legs, tail), a glowing violet heart (`Core`) under ~50 stone plates (a Voronoi
  split of the dome, cracks glowing) in 8 wedges on bones `Plate0..7` (since Dec 21 2026 each stone is its own mesh `Plate<i>S<k>`, see below) (Plate0 over the neck, then round
  toward +x), a crystal cluster under each wedge (`Heart0..7Mesh`, same bone, hidden by the game until that wedge breaks),
  a geode crater on top with nine points (`Crystal0..8`, own bones). Clips idle, walk, stomp (strike 1.0), withdraw (tucked
  by 1.0), emerge, spin, roar (strike 1.0), stunned, die. Wired in `geodeback.tscn` (`model_scale` 0.85, `death_end`
  "sand", a violet `HeartLight`), with `PlateShell` (`scripts/Enemies/plate_shell.gd`) for the plates. In-game shots:
  `tools/qa/toad_shot.gd` with `QA_ENEMY=geodeback QA_DIST=5 QA_LOOK=1.0` (`QA_BREAK=0,1` knocks those plates off first).
- For the Elder Geodeback boss (`geodeback_boss.tscn`, same glb at `model_scale` 1.15): a `Plastron` (the belly: stone
  slabs with wide glowing cracks and the bare heart in the middle) and clips `shell` (shut in, still), `shell_shake`
  (about to burst out), `flip` (pops up, turns over and lands on its back at 0.78 s), `flipped` (on its back, legs
  pedalling, tipped `FLIP_TIP` so the belly faces the player), `right` (rocks and heaves back over, lands at 0.98 s),
  `die_flipped`. `pose(carry=1)` lifts the feet off the floor with the body (they wave in its frame). Shots of the fight:
  `tools/qa/boss_shot.gd`.
- Husk head (Drayton, Dec 20 2026: the tortoise felt "out of theme ... a bit childish"; he picked the "crystal-ridden
  husk" of three blockouts, `geodeback_concepts.py` (`python3 tools/models/geodeback_concepts.py OUT_DIR [a b c]`), "but
  use the current body design"): replaces the turtle face described next. `face_volume` models a bare skull level (the
  `*0` points: `SKULL_C0`, `SOCKETS0`, `NOSTRILS0`) and `head_xf` carries it to its place, tipped `HEAD_PITCH` 30 degrees
  snout-down about `HEAD_AT0` and moved to `HEAD_AT`, on a neck (`NECK_PTS`/`NECK_RAD`, bones
  Neck > Neck2 > Head > Jaw; `pose(sway=)` bends Neck2, which also takes part of the head's turn). Ash-grey bone
  (`BONE`, `bone_tex`), the neck veined (`ASH`, `VEIN`, `veined_tex`), sockets and nostrils `geo_void` (dark, glowing
  violet), pinpoint eyes (`EYES`, `EYE_R`), bone teeth and three crystals on Head (`HeadBits`), lower teeth on Jaw
  (`JawBits`). On its back the neck bends `FLIP_NECK` (25) toward the belly so it arches up instead of into the floor.
- Short neck and rough body (Drayton, Dec 21 2026: the long neck made you stand inside the head to hit it; the heart was
  a flat textured surface and the body too smooth): `NECK_PTS` is short and thick (vertebrae ridges, sinews, hide folds),
  the skull is scaled `HEAD_SCALE` (0.8, now 0.9) in `head_xf` and tucked under the shell lip. `druse()` covers the heart (`Core`,
  0.95 of the old loft) and the plastron's heart with faceted crystal points in three flat emissive violets
  (`geo_druse0..2`). Plates are subdivided twice and lifted by `plate_point` into terraced, lumpy stones with chipped
  rims and 0.16 m walls, flat-shaded. The legs carry raised scutes and spurs (fixed seeds). ~82k tris.
- Look mockups, part by part (Drayton, Dec 21 2026: the fight is good but the design "doesn't mesh well with the rest
  of the game"; he asked for each part mocked up several ways): `geodeback_mockups.py OUT_DIR [name ...]` writes
  static blockouts `mk_<part>_<option>.glb`, each today's design (approximated) with one part swapped: shell, head,
  legs, crystals, surface style, palette (options in its docstring). Sheets, rendered in an Amethyst-floor room, in
  `/mnt/project-files/geodeback-redesign/mockups/`.
- Openings, crumbling stones, livelier clips (Drayton, Dec 21 2026: "add spots in the shell that make the head and legs
  look more natural", legs "really skinny and ... clipped into the ground when it spins", head "a tiny bit small", "very
  stiff through most attacks, especially the stomp", "the shell should slowly crumble away"): the shell rim is cut up
  into arches over the neck and each leg (`ARCHES`: bearing, height, half-width; `rim_y(p)` is the rim's height there);
  plates, druse and heart clusters stop at it. The core is a dome cut at the rim with a dark inward lining
  (`dome_tris`, `geo_lining`) so the arches show shadow, not violet. Hips sit lower and every leg and the neck gets a
  skin skirt of folds filling its arch (`leg<k>s`, `neck_skirt`). `HEAD_SCALE` 0.9. Tucked (withdraw, spin, shell)
  the neck and legs pull into the shell and the feet ride the hips (the foot code used to run only off the floor, so
  spinning left stick legs in the ground). Each stone of a plate is its own mesh `Plate<i>S<k>` on bone `Plate<i>`,
  S0 the farthest from the wedge's middle (the edge goes first; stones per plate 5,4,3,4,6,4,5,4); there are no
  `Plate<i>Mesh` meshes any more. Every clip is a function returning pose kwargs, passed through `follow()`: springs
  driven by the body's height and tilt lag the shell, squash, neck, head and tail behind it (follow-through), looped
  clips settled over three cycles. Stomp reworked (load, rear up pawing, hang, accelerating drop, impact at 1.0,
  head shake), and withdraw (flinch then tuck), emerge (overshoot) and roar (dip, head throw, slam at 1.0). ~85k tris.
- Shell (Drayton, Dec 21 2026: "change the shape of the shell to be more turtle like too"): a low carapace widest at
  the rim (`SHELL_C` y 0.8, `SHELL_R` 1.32/1.12/1.68, `GEODE_DIR` tipped forward), its plates seeded as scutes: 3
  vertebrals down the spine (keel 1: a knob rises in the middle), 4 costals a side (keel 0.7), 24 marginals round the
  rim (keel 0, flaring outward near the rim); `plate_point(.., keel)` sets each stone's height, gaps are an absolute
  width. `FLIP_Y` -0.2 (it lies on its back on the floor). Sheet `/mnt/project-files/geodeback-redesign/shell/`.
- Head (Drayton, Dec 21 2026: the drawing's turtle face kept reading strangely; "forget about the picture and design
  the head like you think it should look to be most fitting with the theme of the game, not cartoonish, scary, and
  profressional"; this replaces the turtle head described in the next bullet): `face_volume` builds an old alligator
  snapper's head gone to stone: `cranium` (low, wedge-shaped), `crest`, `cheek*` (the jaw muscles, its widest part),
  `brow*` ridges, a broad flat `snout`, the upper `beak` (one hard-edged wedge from half-spaces: a V from above and
  from the front, a roof ridge, its front curling down into a short hooked point; it replaced side lobes and a long
  pale hook that read as "balls and a dick", Drayton, Dec 21 2026), `throat` and 26 random `knob*`s; small almond sockets (`SOCKETS0`, `SOCKET_R`), nostrils near the tip,
  the gape cut along each side (dark), the underside hollowed for the lower jaw. The lower jaw: deep rami, a floor, the
  chin turning up behind the hook, knobs along its bottom; `JAW_HINGE` sits further back. Colours: `geo_beak` (dark
  horn) on the beak and the jaw's front, `geo_horn` (pale) only on the cutting edge (`tomium_y`), basalt `geo_rock1`
  plates over the skull, `geo_brow` on the ridges, `geo_core` glowing along `HEAD_CRACKS` and round the crystals'
  roots, `geo_skin` elsewhere. `HeadBits`: narrow glowing eyes slanted in a scowl, the amethyst of `HEAD_CRYSTALS` (a
  cluster out of the back left of the skull, a shard on the right), spines (`spike`) on the brows and down the cheeks;
  `JawBits`: a beard of spines under the jaw. Sheet: `/mnt/project-files/geodeback-redesign/faces/new_head.png`.
- Picked look (Drayton, Dec 21 2026, from the part mockups: "shell A, head B but it needs some work, leg d, crown A,
  surface B (this one should be refined a bit but it makes the enemy feel much more in line with the style)", and "for
  color i like black basalt"): this replaces the husk skull and the smooth textures described above and below. Palette
  black basalt (`STONE`, `SKIN` near-black, `HORN` pale ash for the beak and toenails, `AMETHYST` magenta, `GLOW` its
  emissive). A turtle head like the drawing's (`face_volume`, modelled round `HEAD_C0`, `HEAD_SCALE` 1.1, `HEAD_AT` z 1.2):
  domed crown, a scowling brow band (`geo_brow`, darker), magenta eyes in sockets under it (`EYES`, `SOCKETS0`), jowls,
  throat, and a pale hooked upper beak (`beak*` parts, plus the V the drawing paints over the face, `in_beak`) with a
  groove down it; the lower beak is `JawMesh` on Jaw, shut at rest (its top and the beak's roof are `geo_mouth`); two
  crystals and a small one on the crown (`HeadBits`). No teeth, no `JawBits`. Legs: today's scaly legs without the spurs,
  plus `LegCrystals` (`leg_crystals()`: three at each elbow, two on the forearm), each crystal skinned with the flesh
  weights at its root so it rides the bending leg. Surface: pixel tiles at glb_kit's 40 px/m, unfiltered (`write_glb`
  without `smooth_tex`), painted like the sprites, never single-texel noise: `pix_scales` (staggered round scales, a lit
  cap, dark line low right, lit line high left), `pix_stone` (flat patches in two shades, some outlined, one-pixel
  cracks with a lit lip, pits, rare magenta glints), `pix_horn` (growth bands), `pix_glow` (heart and bowl), `pix_crystal`.
  The smooth tile functions stay for `geodeback_mockups.py`. In game the plate chips, bursts, ring tells and the boss
  bar's broken-plate pips went magenta to match (`PlateShell.STONE`/`HEART`, `ShellBurst.AMETHYST`, `BossBar.C_BROKEN`).
- Face and textures (earlier, the turtle face; Drayton, Dec 20 2026: "the geodeback face needs work, and we need to fix the pixelated textures all
  over it"): the head is its own finer mesh (`face_volume`, `VOX_FACE` 0.02 m, `Face` on the Head bone): a broad skull
  with jowls and a throat, a dark horn beak sheath (`geo_beak`) cut flat at `TOMIUM_Y` with a hook, angled stone brows
  (a scowl) over glowing slit-pupil eyes (`EYES`, `EYE_R`, in carved sockets with dark lids), nostrils; the lower beak is
  `JawMesh` on the Jaw bone (its top is the mouth's inside, `geo_mouth`), and the throat under the beak's edge is
  weighted to the Jaw too, so the mouth opens without a gap. (Never name a mesh like a bone: a mesh called `Jaw` took the
  bone's place in the skin.) Textures are drawn smooth and finer: `glb_kit.PX_PER_M` 80 here and `smooth_tex` (filtered,
  mipmapped), soft value noise (`smooth_noise`) mapped along the sprite's palettes (`palette_map`) with drawn detail:
  domed scales with soft seams, stone with grain, pits, hairline cracks (`crack_mask`) and amethyst glints, streaked horn.
  Each shell plate is projected along its own normal (`pm` in `build_plates`) so its stone runs on across its triangles,
  and the plates are smooth-shaded, rounded stones. Before/after: `/mnt/project-files/geodeback-redesign/face_textures_before_after.png`.
- `chest_rig.py` (Dec 21 2026): `python3 chest_rig.py` writes the seven chests, `assets/models/props/chest_<key>.glb`: the floor
  chest (oak and black iron), bronze, silver and gold (each its own body, trim, feet and lock) and an opal version of each clear
  chest (ice blue opal panels, crystals growing off it). Nodes `Body`, `BodyBits`, `Loot` and `Lid`, whose origin is the hinge: the
  game turns it about X. The textures stay embedded; keep `gltf/embedded_image_handling=3` in the .import files.

# The merchant

- `workbench_rig.py` (Dec 23 2026): `python3 workbench_rig.py` writes `assets/models/props/workbench.glb`, the bench that moves a status between items; empty nodes `Old` and `New` mark where they lie.
- `merchant_rig.py` (Dec 22 2026): `python3 merchant_rig.py` writes `assets/models/props/merchant.glb` (about 31,000 triangles, 25 s), the
  Mirror Trader. The cloak is sculpted wide open and folds shut on three hinges a side (`W<L|R>0..2`); under each a second joint
  (`H..`) carries the loose cloth, which trails behind the arms (`Spring`). Four hooks (`Hook0..3`) carry a cord each (`Ware0..3`); the
  game hangs his stock on them. They swing, are held clear of the cloth in every frame (`Clear`), and are scaled away while the cloak covers them. Clips `wrapped`, `open`, `idle`, `bow`, `close`; each one-off starts and ends on the loops' first
  frames. The textures stay embedded; keep `gltf/embedded_image_handling=3` in the .import file.
- `wares_rig.py` (Dec 22 2026): writes `assets/models/props/wares.glb`, the 36 items that had only an icon (gems, armour, boots, chains,
  gloves, scrolls, flasks, the healing draught), a node each named `<kind>_<type>`, hanging from its origin; about 5 s. Same import setting.
- `merchant_kit.py`: cloth for `sculpt_kit` (sheets, pleats, hoods, sleeves, a woven texture), long hands, and goods: flasks, purses,
  a lantern, coins, and `stock`, which reads the game's own .glb models back in as wares.
- `merchant_concepts.py`: the two designs Drayton didn't pick (a pack peddler, a stall keeper), written to a folder you give it.

# The Opal Mirror (every floor's exit)

- `mirror_rig.py` (Dec 21 2026; numpy, scipy) writes `assets/models/props/opal_mirror.glb`: glass, stone rim (`stone_rim`), plinth and
  crystals, with `chest_rig`'s solids and opal colours. The game draws the glass with `shaders/world/opal_glass.gdshader`.
