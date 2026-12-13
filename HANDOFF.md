# Handoff

Last updated Dec 13 2026 by Codex. Claude is primary and Codex is backup.

## Where things are
- Drayton's-Branch pushed through 5eb7835. Playtest remains at 3463357.
  Background Git works now. Do not take over Drayton’s windows while he playtests.
  Keep existing editor .import and project.godot churn out of commits.
- b390aae added the sandy jumpable shockwave with eye vent. 861544f widened the
  nine-shot fan, since replaced. d6b76ed keeps UI text fine across window sizes.
- 7baff28 replaces the fan with a chest-high 90-degree laser. Crouch clears it,
  timed slide counters, Mirror reverses the arc. It fades from 8.5 to 10 m.
- b00c699 lowers the Sentry bolt to hit the crouched capsule. Only dash counters it.
- 0c34293 replaces the floating laser preview with a golden eye charge. The full arc appears at release.
- f1ece23 separates dash/slide exits from contact dodges for Sandstone. Check where
  the move started against the actual path. A nearby miss alone gives nothing.
- 80a1a55 gives the Burrower poise 5 and a locked 90-degree bite. Slide under it
  or dash/slide out. Do not award a counter for dashing through the jaws.
- 5eb7835 shortens the tunnel to 0.6 s, marks the spot for 0.4 s, and exposes the
  head for 2.2 s. Jump over or move off the rune to counter. No sweep or breaker.
- No half-finished code. CLAUDE.md has the decisions. Other regions still use the
  old near-miss rules until redesigned individually.
- Final headless Godot 4.8 run passed. check_all 126 files, zero failed.
  burrower_test 52, sentry_test 28, scarab_test 10, counter_test 10 checks passed.
  The bolt test initially mixed a hit and counter. It now isolates each shot and
  passed twice. The full-range tunnel test caught a navigation detour, fixed by
  using a direct approach on clear ground. Headless certificate, keyboard and
  cleanup warnings persist. No visual playtest or screenshots.

## Next steps, in order
1. Drayton playtests the Sandstone trio. Check exit counters, bite aim and head
   alignment, and try the tunnel in rooms with corners, stairs and ledges.
2. Address feedback before Grotto. Keep movement choices per attack. Ask first.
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
