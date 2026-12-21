---
name: "enemy-animation"
description: "Animate or review a 3D enemy, boss or creature for Opal Mirror (attack, walk, idle, stun, death clips), or fix motion that looks stiff, floaty, weightless or robotic."
---

# Enemy animation (Opal Mirror)

The craft rules come from "Animate Characters" by CodePawl (MIT licence, Copyright (c) 2026 CodePawl, github.com/codepawl/creator-generalist), cut down to creatures and rewritten for this game: clips are posed in Python, baked into a .glb and watched in first person by a player who has to dodge them.

## Before posing anything

1. Read the enemy's notes: `notes/enemies-*.md`, `notes/enemy-design.md`, `notes/enemy-models.md`, and its section in `opalmirror_v2/tools/models/README.md`. Poses or storyboards Drayton approved stay as they are; improve how the body moves between them.
2. Read the attack's script (`scripts/Enemies/abilities/ab_*.gd`) and write down its timeline: wind-up length, the moment each blow lands, reach, sound cues. The clip follows the game. Never move a hit time, reach or cue to suit the animation without asking.
3. Look at what exists. From `opalmirror_v2/`:
   - `python3 tools/models/clip_review.py <model>` for the numbers of every clip.
   - `python3 tools/models/clip_review.py <model> --clips slam:0.5:1.1 --sheet /tmp/s.png --step 0.0667` for film strips, front and side. Keep a copy of the old .glb for the comparison.
4. Say in words what is wrong and what each beat should feel like. For a new attack, or one Drayton disliked, show a storyboard of the key poses before building it.

## Rules

**Weight**
- The hips start every move, then the trunk, shoulders, limbs, and last the head, jaw and loose parts. Offsets of 0.03 to 0.09 s are enough on a heavy enemy.
- Move the hips and feet. If only the arms act, it has no weight: sink before a rise, shift over the planted foot, step or stamp with a blow.
- Going down is faster than coming up. A blow speeds up all the way into its contact; an ease there makes it float.
- Left and right are never exact mirrors in time. One arm trails the other by a frame or two.

**A readable attack** (gather, raise, top, blow, hold, recover)
- Gather: a clear move the opposite way first.
- Top: hold the shape but keep it creeping (a few degrees more stretch). It must never freeze.
- Each attack's top pose needs its own silhouette, so the player can tell which dodge it asks for. Check with `--black` from the front, which is the player's view.
- Blow: 2 to 4 frames, landing exactly on the frame the game deals the hit.
- Hold the contact pose for 2 frames, then a short shudder that dies away through the trunk, head and jaw.
- Recover in stages. This is the player's opening, so it should look off balance or spent.

**Between poses**
- Do not come to rest at every key. Only the gather, the top and the end settle; keys in the middle of a move are passed through at speed.
- No two big parts stop on the same frame, except at a contact.
- Limbs travel on arcs.
- A contact (club in the floor, planted foot, fist in a walk) is solved to its target. Solve the pose at the hit frame once and speed up into it. Solving every frame on the way bends the path.
- When a limb has several solutions, choose the round of them that turns least from frame to frame. Taking each frame's best makes an elbow snap.
- Offsets fade to zero at contacts so nothing lands late.

**Loops**
- The last frame matches the first in pose and in speed. Every wave in the loop fits a whole number of times into its length.
- Idle: breathing, a slower weight shift and a look around, each at its own pace.
- Planted feet and fists move back at the travel speed and do not slide. Match `move_ref_speed` and `step_sounds` in the enemy's scene.
- A stun rolls through the body: hips first, head last.

**This pipeline**
- Bake at 30 keys a second. At 24, blows at 0.9 and 1.2 s land a frame late.
- `opalbuster_rig.py` has the helpers to reuse: `keyed` (curves `ease`, `flow`, `snap`, `out`, `hold`, plus `LAG`, `hits`, `jolts`), `drive`, `aim_club`, `_smoothest`.
- End a clip on the first frame of the clip the game plays next.
- Procedural motion the game already adds (hit recoil, `tentacle_drag.gd`) stays out of the clip.

## Check, fix, check again

1. Run `clip_review.py`. Look into:
   - `dead` over about 0.1 s anywhere but a contact hold or the end of a death.
   - `together` over about 60% anywhere but a contact.
   - `pop` that isn't a blow landing or a release.
   - `seam` above 0, or a large speed jump across it, on a loop.
   - `low` well under 0: a foot through the floor.
   The numbers point at frames. They do not say whether it looks good.
2. Look at the film strips of every changed clip at 0.15 s, and at 0.067 s through each blow. Name what is still weak and fix it. Expect two or three rounds.
3. In the game: `tools/qa/toad_shot.gd` with `QA_ENEMY`, `QA_FORCE` and `QA_TIMES` (`QA_SIDE` for a side camera). Check that each wind-up reads from the player's eyes and that the blow lands with its sound and damage.
4. Run `check_all.gd`, the enemy's own test and `death_test.gd`. Open the real editor on a scratch copy and confirm git shows no changed files (CLAUDE.md, generated files).

## Hand over

- A before and after video at real speed, side by side, saved in the enemy's folder under `/mnt/project-files/`. Motion can't be judged from stills.
- Say which clips changed, that the timings did not, and what is still weak.
- Record what Drayton decides in the enemy's notes file, with the reason.