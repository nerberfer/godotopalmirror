# Handoff

Last updated Dec 13 2026 by Codex. Claude is primary and Codex is backup.

## Where things are
- Drayton's-Branch pushed through 0c34293. Playtest remains at 3463357.
  Background Git works now. Do not take over Drayton’s windows while he playtests.
  Keep existing editor .import and project.godot churn out of commits.
- b390aae added the sandy jumpable shockwave with eye vent. 861544f widened the
  nine-shot fan, since replaced. d6b76ed keeps UI text fine across window sizes.
- 7baff28 replaces the fan with a chest-high 90-degree laser. Crouch clears it,
  timed slide counters, Mirror reverses the arc. It fades from 8.5 to 10 m.
- b00c699 lowers the Sentry bolt to hit the crouched capsule. Only dash counters it.
- 0c34293 replaces the floating laser preview with a golden eye charge. The full arc appears at release.
- Nothing half-done. No Burrower changes. Decisions are in CLAUDE.md.
- Godot 4.8 stable Windows, isolated headless copy. check_all 125 files, 0 failed.
  sentry_test passed including eye charge, interruption and release. Earlier counter_test passed. orphan_shot_test missed once, passed on rerun.
  Earlier scarab_test and font_grid_test passed. Headless logs had certificate store,
  unsupported display and cleanup warnings. No visual verification. The laser tests
  simulate wall clipping with preset distances. Check actual cover during playtesting.

## Next steps, in order
1. Get Drayton's playtest feedback on the new laser eye charge, fade and reflection.
2. Dune Burrower (last Sandstone enemy; floors 1-2, so plain chain / dash strike only, no
   breaker). Plan already proposed to Drayton (he hasn't changed it):
   - Bite: wind-up WIND_STD (was 0.55 s), dash/slide on its cue counters (`evade` on a miss;
     it already uses `ab_slam.gd` with anim "bite").
   - Burrow (`ab_burrow.gd`): keep the sink telegraph; cut the time underground from 1.6 s
     tunnel + 0.6 s rumble to about 1 s total; mark where it will come up (dust ring plus a
     floor decal or rune, like `eruption.gd`) during the rumble; the eruption already calls
     `evade` and launches you if it hits.
   - After erupting it's stuck half out of the ground for about 2 beats (~2.2 s): no attacks,
     holdable, its head a hidden weak spot (`weak_hidden`, `expose_weak`, pick a band from its
     sprite `assets/sprites/dune_burrower.png`). This is the punish window, like the Sentry's
     vent and the Scarab's skid.
   - Poise per enemy: about 5 (the floor's big enemy should hold for a full string). Health stays
     85 until the floor-sizing pass.
   - Add `tools/qa/burrower_test.gd` in the style of `sentry_test.gd`; add it to the QA README;
     record the decisions in CLAUDE.md under "Sandstone enemies".
   - Confirm the plan with Drayton first, especially his tentative dash/jump pairing.
3. Grotto enemies (floors 3-4: Spore Puffer, Vine Lasher, Toad Leaper), one at a time: propose a
   short plan per enemy to Drayton first, as for Sandstone.
4. Amethyst (floors 5-6: Opalbuster, Geodeback, Crystal Wisp).
5. String-damage sim and floor sizing (health and counts per floor; keep packs and groups; from
   floor 5 long strings and Encore should be close to necessary).
6. Later-floor enemies designed with combo-breaker attacks (`EnemyAbility.breaker`).

## Open questions for Drayton
- How should the two later ring users differ from the Sentry? Revisit on their floors.
- Should a perfect-block counter also get the x1.3 counter damage? (Now: dodge counters only.)

## Environment notes
- Godot 4.8 binary used by Claude: `/home/claude/godot48/godot` (Linux; not in the repo).
- Screenshots: `xvfb-run -a -s "-screen 0 2560x1440x24" godot --path . --resolution 2560x1440
  -s tools/qa/screenshot.gd` with QA_* flags (QA_COMBO=1 string list and score, QA_BURST=1
  Encore burst). Under xvfb the frame rate is low: effects shorter than ~0.5 s need triggering
  1 frame before the shot.
