# Handoff

Last updated: Dec 12 2026, by Claude (Claude Code), before Drayton's weekly Claude limit.
Next agent: Codex (backup implementer) for the rest of this week, then Claude again.

## Where things are
- Branch `Drayton's-Branch` = `playtest` = commit `2c33ba8` (playtest fast-forwarded Dec 12).
  `main` untouched. Noah must merge `playtest` into his branch to get this work.
- Task: the enemy rework. Redesign every enemy attack around the combo system (timed strings,
  movement specials, counters, Encore, Full Circle). Full design log: CLAUDE.md, "Enemy redesign
  decisions" and "Sandstone enemies".

## Done this session (all pushed, all on playtest)
- `5d0e937` CLAUDE.md: enemy redesign decisions.
- `97e56b2` Groundwork: dodge counters on (free hold, timed); hazards (bolts, crystals, spikes,
  rings) dodgeable through `Enemy.strike_player`; `strike_in` tracks travelling attacks;
  `Enemy.winding`; breaker flag; mid-string dodge wait (`_threat_soon`).
- `7af7b7e` Scarab rework (dive WIND_QUICK, 2 s skid, packs take turns, `scarab_buzz` sound);
  counters shown in the string list (mint "Dash dodge" + "<attack>  Counter" rows); wind-up
  tiers, RECOVER_MIN, GROUP_GAP; COUNTER_ARM 1.3 s; counter surge stops short.
- `1f51d4b` Sand Sentry rework (Sandblast up close, then a 2.4 s vent with its eye as a weak
  spot; bolts at range); evade counters (a well-timed dodge in any direction counts:
  `EnemyAbility.evade`); dodge counters x1.3; generic weak spots (`Enemy.weak_band`,
  `weak_hidden`, `expose_weak`); string score; FIX: idle enemies' `strike_in` crept under 50
  and looked like phantom attacks (scarabs not attacking).
- `56404f6` Style panel: the string score is the big headline, the rank a small reminder.
- `2c33ba8` The last string stays on the HUD until a new one lands a hit; Encore now bursts
  out from the crosshair (ring + streaks) with an FOV push, no edge flash or shake.

Tests at `2c33ba8`: `check_all` 0 failed; `counter_test`, `scarab_test`, `sentry_test` all
PASS (sandbox layout can make a single run flaky: rerun before blaming code); `style_test`
runs (it prints results, not PASS/FAIL).

## Next steps, in order
1. Sand Sentry: wait for Drayton's playtest notes, then tweak. Nothing pending in code.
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
   - Ask Drayton before changing anything from this plan.
3. Grotto enemies (floors 3-4: Spore Puffer, Vine Lasher, Toad Leaper), one at a time: propose a
   short plan per enemy to Drayton first, as for Sandstone.
4. Amethyst (floors 5-6: Opalbuster, Geodeback, Crystal Wisp).
5. String-damage sim and floor sizing (health and counts per floor; keep packs and groups; from
   floor 5 long strings and Encore should be close to necessary).
6. Later-floor enemies designed with combo-breaker attacks (`EnemyAbility.breaker`).

## Open questions for Drayton
- Sentry feel after playtest (Sandblast range/cone, vent length, bolt speed).
- Should a perfect-block counter also get the x1.3 counter damage? (Now: dodge counters only.)

## Environment notes
- Godot 4.8 binary used by Claude: `/home/claude/godot48/godot` (Linux; not in the repo).
- Screenshots: `xvfb-run -a -s "-screen 0 2560x1440x24" godot --path . --resolution 2560x1440
  -s tools/qa/screenshot.gd` with QA_* flags (QA_COMBO=1 string list and score, QA_BURST=1
  Encore burst). Under xvfb the frame rate is low: effects shorter than ~0.5 s need triggering
  1 frame before the shot.
