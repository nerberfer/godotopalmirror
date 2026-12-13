# Handoff

Last updated Dec 13 2026 by Codex. Claude is primary and Codex is backup.

## Where things are
- Work only on Drayton's-Branch. Base 3463357 was on playtest. The following commits
  are local, not on playtest. Check origin before continuing. Background Git lacked
  credentials. Drayton can use Push origin in GitHub Desktop. Do not control his windows
  while he playtests. Leave the existing editor changes to .import and project.godot alone.
- b390aae replaces the Sentry cone with a sandy jumpable ring and keeps its eye vent.
- 861544f widens Burst to nine bolts over 80 degrees. Dash and slide still counter both shots.
- d6b76ed keeps UI lettering at screen resolution across the 1080p resize threshold.
- No half-finished code. No Burrower changes. See CLAUDE.md for the design log.
- Godot 4.8 stable Windows, isolated headless copy. Import passed on retry. Baseline
  check_all, counter_test, scarab_test and sentry_test passed. Final check_all 123 files,
  zero failed. All 11 sentry_test checks passed (including floor-one mace counter aimed
  low to account for its descending arc and fan geometry). font_grid_test passed at
  1080p, 1823x1025, 1440p, 4K and back to 1080p. No visual verification. Headless
  logs include certificate store, unsupported display and cleanup warnings.

## Next steps, in order
1. Get Drayton's feedback on jumping the ring, weaving through the fan and UI text.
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
