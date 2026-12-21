---
name: enemy-sculpting
description: Create, redesign or refine the 3D model of an enemy, boss or creature for Opal Mirror (body, face, armour, surface texture), or fix one that looks blobby, too smooth, cut up, cartoony or lifeless.
---

# Enemy sculpting (Opal Mirror)

The craft rules come from "Sculpt Models" by CodePawl (MIT licence, Copyright (c) 2026 CodePawl, github.com/codepawl/creator-generalist), cut down to creatures and rewritten for this game: models are built by Python scripts in `opalmirror_v2/tools/models/`, painted in pixel ramps, and seen in first person in dark rooms. For how the model moves, use the `enemy-animation` skill.

## Before building anything

1. Read the enemy's notes (`notes/enemies-*.md`, `notes/enemy-design.md`, `notes/enemy-models.md`) and its section in `opalmirror_v2/tools/models/README.md`. List what Drayton already approved or rejected about its look, and keep it.
2. Look at the original art, enlarged: the 2D sprite in `assets/sprites/` or a concept in `tools/models/art/`. Write down the pose, the proportions, and where it is light and dark. A redesign still has to be recognisable as that enemy.
3. Look at the current model from every side: `python3 tools/models/clip_review.py <model> --turn /tmp/turn.png` (from `opalmirror_v2/`). Say in words what is wrong.
4. Keep the skeleton of a model that already has clips: same joint names, same rest positions. Then its approved animations carry over.

## Order of work

Never add detail to a shape whose silhouette hasn't passed.

1. **Masses.** Build the body from a few big volumes merged into one. Give it a line of action: hips and ribcage tilted against each other, a lean, a hunch. Mix two or three real animals and keep their joints (the Opalbuster: a gorilla's arms under a bison's hump). Exaggerate one proportion and keep the rest plain.
2. **Silhouette check.** `--turn` draws eight sides with small black silhouettes. Each must read as this creature at that size. Front view matters most, and the side view is where a body usually turns out to be a column.
3. **Muscles and landmarks.** Three to five shapes a limb, placed where they work: the outer thigh, the calf behind, biceps and triceps, elbow and knee bones, ribs, shoulder blades.
4. **Plates, claws, crystals.** Put them where the body takes blows, bigger ones over the bigger forms. Leave calm areas between them.
5. **Surface.** See below.
6. **Face last**, and give it the most detail.

Never make a body by pushing noise into a ball, and never by cutting a drawing into balloons: rigid parts come apart at the joints when it moves.

Nothing alive is a perfect mirror. Break it in the pose, then the big shapes (one shoulder lower), then the details (one tusk broken, one horn snapped). Never by jittering vertices.

## Surface

"Too smooth" was Drayton's first complaint about the sculpted Opalbuster. Detail needs three sizes, each fainter than the one above it:

- Large: facets and folds, cut into the sculpt.
- Medium: cracks, chips, creases, cut where big enough and painted.
- Small: pebbles, pits and grain, painted only.

Stone breaks into flat leaning facets with dark cracks. Hide has pebbles, and rolls that run across the way a joint squeezes. Fade the detail out in patches so it doesn't read as one noise laid over everything. Paint it lit from above: faces turned to the light pale, cracks and far sides dark. Skip anything that can't be seen from about 3 m.

## Faces

- Planes and overhangs, not balls. Round eyes in round sockets with a wide grin reads as a puppet.
- A heavy brow that overhangs the eyes and dips toward the nose is most of the threat. Small slit eyes glow out of its shadow.
- Cheekbones, a muzzle or snout, a jaw with corners. Close the back of the mouth so no daylight shows through it from the side.
- Uneven teeth of different lengths, and tusks that aren't a pair.
- Check it with the jaw both at rest and in the roar.
- Offer two or three different faces when the ask is open. Drayton picks from pictures.

## The kit

`opalmirror_v2/tools/models/sculpt_kit.py` does all of this, and `opalbuster_body.py` is the worked example.

- `Sculpt`: a voxel box in metres (x to the model's left, y up, z forward). `limb`, `blob` and `rock_blob` add volumes, each belonging to a bone; `slab` lays a plate on the surface; `claw`, `carve`; `hit` finds the surface along a ray, so plates and crystals sit on it whatever changes under them.
- `roughen` and `relief`: facets, cracks, pebbles, and `folds` at the joints.
- `finish`: thins, unwraps and paints it in your ramps (dark to light). Take the ramps from the enemy's own palette.
- `weights`: the bones each vertex follows. Give `Mesh.binder` its result and `Node(..., skin=[joints])` (see `body()`).
- Voxels: 0.016 m for a 3 m body, 0.0085 m for a face. A body builds in about 12 s.
- Budget so far: about 26,000 triangles for a boss-sized body, 9,000 for a head, 4,500 for a jaw. Texels: 72 a metre on the body, 120 on the face.

Things that went wrong once:
- A plate meant for the thigh landed on the arm hanging beside it and tore the arm when it lifted. Give `hit` the `bone`, and look at the poses that move limbs furthest from rest.
- Crystals attached to the trunk floated when the shoulder under them rose. Attach them to the bone whose skin they stand on.
- A volume cut flat by the edge of the voxel box. Leave a margin.

## Rules of the game's look

- Pixel textures: nearest filtering, lossless, a few ramps with a limited number of colours. No smooth gradients.
- The game draws its own one-pixel outline (`Outline.apply`). The hull baked by `glb_kit` is only for previews.
- Crystals are sharp faceted prisms of uneven sizes, a few big ones and many small. Glowing parts need an emissive material, because the wind-up glow uses it.
- Dungeons are dark. Check the model under the game's lights, not only in the studio view: `tools/qa/toad_shot.gd` with `QA_ENEMY` and `QA_FORCE`.

## Check, fix, check again

1. `--turn` for the shape, and `--sheet` for the poses that bend it most: arms overhead, deepest crouch, widest swing. Look for tearing, pinching and flaps at shoulders, elbows, hips and the neck.
2. Name what is still weak and fix it. Expect three or four rounds.
3. Show Drayton the old and new side by side, from several angles and in the game, before the new model replaces the old one. Add a video at real speed if it moves.
4. When it goes in: check what depends on the old parts (death effects that break the model into its parts, held items, `part("...")` lookups), then run `check_all.gd`, the enemy's own test and `death_test.gd`. Commit the .glb with its extracted textures and `.import` files, and open the real editor on a scratch copy to confirm git stays clean (CLAUDE.md, generated files).
5. Record what Drayton decided in the enemy's notes, with the reason.
