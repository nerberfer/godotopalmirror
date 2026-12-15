# Handoff

Last updated Dec 13 2026 by Claude (took over from Codex at 443b73c/925a0c7). Claude is primary and Codex is backup.

## Where things are
- Hit slash marks (Dec 15, Claude, Drayton asked): melee hits leave a crescent slash on the enemy where the blade met it, sized by the hit's timing and coloured by the streak, replacing the white hit flash and Flawless/finisher sparks (blood still sprays from the cut) (CLAUDE.md, `HitSlash`). Tests: check_all 139/0, combo_beat_test runs clean, `slash_shot.gd` screenshot on 3 models and 2 sprites. Not on playtest.
- Codex code review fixes (Dec 15, Claude; review of playtest 727a784): dash i-frames are tracked apart from other immunity (`HealthComponent._dash_invuln`, `damage(attack, ignore_dash)`), so a dash-ineligible hit no longer wipes post-hit, Blink, fall or Last Stand immunity; Volatile blasts, shockwave rings (and their ETA) and eruption spikes ignore a player more than 1.2 m below (or 2.5 m above) them; `Enemy.face_lock` makes a 3D model face a locked Bite or Sand Sweep; the gold exposure outline is drawn on 3D models (`EnemyModel._paint_outline`, an inverted hull); the level-up heal goes through `Game.recalc(heal)` so the live player gets it; `ambush_check` forces the grid generator, fails on zero coverage and exits 1 on problems (it now finds 1 "landed_on_higher_ground" on floor 6 seed 1001, old grid floors only); a fixed ruin seed also fixes the room count. `burrower_test` updated to the current sink/tunnel/rumble (no rune). Weapon head swap (Drayton chose, Dec 15): a new head ends the live string like a normal finish (`MeleeCombo.head_changed`, from `Player._on_stats_changed`; same-head stat changes leave the swing alone). Tests: check_all 135/0, burrower 96, review_fixes 16, sentry 30, counter 10, scarab 10, toad 18, status 36, cast_combo 44, combo_affix 18, mirror_level 9, opal 9, guard_cancel 9, grapple 14, encore_clean 1 (toad, orphan_shot and grapple are layout-flaky on base too).
- Item synergy pass (Dec 14, Claude, Drayton): `c_hold` removed (items never touch poise or holds); gems roll only six gem triggers (ignite, shock, weak-spot crits, counter heal, dodge-counter chill, Encore heal). Levels only at the mirror built too (banked XP, a level-up screen after the mirror, shards worth 2 XP, flatter curve, saved points). Next: a bigger skill tree with run-random combo move variants on bridges between the categories, for both gear-compounding builds and playstyle specs (bring Drayton a design first). Legendary properties are on hold. Tests: check_all 130/0, combo_affix 18, mirror_level 9, opal 9, counter 10, encore_clean 1. Not on playtest.
- Grotto rework started (Dec 14, Claude, Drayton approved): Toad Leaper, committed attacks and chained dodges (see CLAUDE.md). Second toad pass after Drayton's playtest (no tells, step back beat the swipe, tongue never fired): ground/air markers, locked areas you can't walk out of, the toad holds range. On playtest since Dec 14 (57e7570). Next: Vine Lasher, then Spore Puffer, one at a time with a plan first. Tests: check_all 130/0, toad 18, counter 10, guard_cancel 9, sentry 30, scarab 10, burrower 85, cast_combo 44, grapple_combo 14, encore_clean 1, combo_affix 10, opal 9.
- Playtest fast-forwarded to Drayton's-Branch on Dec 13 (Claude, at Drayton's request): all of today's Arcanist, Guardian, full-unlock, opal chest and combo affix work. Last test pass: check_all 128/0, opal 9, combo_affix 10, guard_cancel 9, cast_combo 44, counter 10, grapple 14, sentry 30, burrower 85, scarab 10, encore_clean 1.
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
- 5eb7835 marked the eruption and gave the exposed head a 2.2 s punish window.
- 362bb84 slowed the approach to 8 m/s for at most 1.25 s, from up to 10 m.
- 15f6255 gave Bite a visible recoil, audible rasp, and a lunge up to 1.2 m.
- c3ac916 added a low jumpable Sand Sweep, circling, and a 50% chance to attempt
  a different second attack before retreating. Each attack has an audible cue.
  Scarab Dive and all three Sentry attacks already had wind-up sounds. Record
  a sound cue for every future attack. No half-finished code.
- 0b3ebd2 widened Sand Sweep to 180 degrees and 4 m, with a 0.55 m edge that travels left to right over 0.4 s. Check visibility on uneven ground.
- 516022e moved the x1.3 exposure bonus to enemy damage intake so all hits benefit during the exposure window. War Pick precision crits still use the hit location.
- 181ba92 replaces the green marker with an animation-matched gold silhouette that fades over the final 0.3 s. Check its readability in combat.
- d9e8eda separates the Sentry ring hiss and impact. Holds and strong staggers still interrupt the wind-up. The hiss stops on interruption and the impact plays with the spawned ring.
- Godot 4.8 headless: check_all 128 files, 0 failed. Burrower 85 checks, Sentry
  30, Scarab 10 on retry, counter 10. Visual and audio feel need playtesting.

- 1883be1 lets players gain speed downhill and stay sliding across shallow stair drops. Godot 4.8 check_all 128/0, vault_moves_test and reach_test passed. Ramp and stair tests kept the slide and reached about 9.4 and 9.0 m/s from 6.4 m/s.

- 7756e85 lets the Grappler release a latched hook into a dash strike from the start. On-beat hooks carry the chain and count in the dash slot. Wall reel momentum, light pulls and heavy arrivals are covered. Godot 4.8 check_all 128/0, grapple_combo_test 14/14, counter_test 10/10 and cast_combo_test passed.

- 49d0ee2 lowers Arcanist weapon damage to 80% and lets Blink and Ward prime the dash strike before its unlock.
- 7078f3a lets a damaging spell cast on the beat add one link when it deals damage within 0.8 s. It sets a new beat without taking a weapon step. Headless check_all 128/0, cast_combo_test 8/8, counter_test 10/10 and grapple_combo_test 14/14.

- 2761193 lets damaging spells open a string from idle and starts the next timing ring on impact. A timed cast sounds immediately. Removed the 0.8 s cutoff in favor of projectile resolution or abandonment on a new attack. Headless check_all 128/0, cast_combo_test 12/12, grapple_combo_test 14/14 and counter_test 10/10 passed.

- 043fd47 lets a damage spell spend a primed movement window immediately and resume the beat on impact. Headless check_all 128/0, Arcanist 19/19 and counter 10/10 passed.

- 8ef3fec gives off-beat damage spells the swing's timing penalty. Very early spells still deal damage without a link. Near and late hits start fresh after recovery. Godot 4.8 check_all 128/0, cast_combo_test 24/24, counter and Grappler regressions passed.

- 3df5998 adds three staff inventory spell assignments and a reticle cue. Each slot defaults to Arcane Bolt and works before the weapon strike unlock. Only casts from a movement prime add spell links. Regular casts remain available, with Blink and Ward priming the Dash slot. This supersedes the previous neutral spell opener and timing rules. Godot 4.8 check_all 128/0, cast_combo_test 24/24, counter_test 10/10 and grapple_combo_test 14/14 passed.

- a2665a7 makes Dash, Jump and Slide physical scroll sockets available from the start. Ward has a Utility socket. Staffs boost one movement socket by 15%, plus rarity.
- 16d3b30 lets on-beat casts repeat the chosen socket and lets movement switch it. Before a socket is chosen, the weapon cue casts Arcane Bolt. Off-beat casts use the swing timing penalty. Godot 4.8 check_all 128/0, Arcanist 32/32, Grappler 14/14 and counter 10/10 on retry. Initial counter run lost its sandbox target.

- f8c0c90 limits the reticle spell popup to movement primes. Godot 4.8 check_all 128/0 and cast_combo_test 34/34 passed. Playtest stays at d6e5f62.

- e61f068 removes Utility and makes Ward and lootable Blink equip to any movement socket. A movement-primed utility cast spends the spell opening and leaves the dash strike. Grates are generated only if the player has Blink. Godot 4.8 check_all 128/0, cast_combo_test 40/40 and Arcanist vault_moves_test passed on the corrected run.

- 443b73c replaces impact timing with a 0.9 s opal countdown on cast. An attack takes the next weapon step, while another spell renews the window. Spell damage contributes to score without advancing the string. Godot 4.8 check_all 128/0, cast_combo_test 43/43, counter_test 10/10 and Arcanist vault_moves_test passed. The Blink test was moved to an open area after a sandbox layout blocked teleport.

- 0597dd8 (Claude) draws the Arcanist cast countdown ring in Arcane Bolt violet, Its combat-only gating (alerted enemy within 24 m) was removed in the next commit at Drayton's request: the ring always shows. The movement spell name no longer previews while moving; a movement-primed cast flashes its name as it fires (Drayton chose this over proximity and a 3 s recent-action rule). Drayton: leave the opal opener ring alone, it teaches movement attacks. Godot 4.8 check_all 128/0, cast_combo_test 44/44, counter_test 10/10; screenshots in and out of combat checked.
- Working copies: Claude works in its own cloud clone with Godot 4.8 Linux. On Drayton's laptop, Codex left copies under Documents/Codex/2026-12-13/.../work: `slide` and `sentry` are git clones (slide is the newest), `qa` and `release-2aa32ef` are unzipped test snapshots without git. GitHub is the source of truth.

- Guardian shield cancel (Claude, Dec 13): block cancels a swing at any point (strike included since Drayton found the strike was most of the swing); a perfect block continues the string as a counter, anything else ends it; plain attacks locked until the swing would have ended. Tests: guard_cancel_test 8/8, counter_test 10/10, check_all 128/0. Drayton found the first lock (until the swing would have ended, ~1.5 s) sluggish; it now matches a missed click (~0.2 s, then a miss restart). Needs another playtest.
- Arcanist movement scroll sockets moved into the Staff row of the inventory.

- Every run now starts with every strike and Encore (Drayton, Dec 13). Skill rank and the unlock ladder are gone; the opal chest rewards a floor with no health lost (opal gold: a legendary part, silver: an epic, bronze: uncommon+). HUD line "No damage · opal chest", inventory "Combo moves" chips with how-to tips. Tests: opal_test 9/9, check_all 128/0, sentry 30, burrower 85, scarab 10, counter 10, cast_combo 44, grapple 14, guard_cancel 9, encore_clean 1. style_test removed (it tested the old ladder).

- Combo affixes built from the plan doc Drayton approved (20 affixes by floor tier, class off-hand ones from floor 1). combo_affix_test 10/10; check_all 128/0; cast_combo 44, counter 10, guard_cancel 9, grapple 14, encore_clean 1, opal 9. Numbers are first guesses: tune in playtest. The item tooltip wasn't checked by screenshot.

## Next steps, in order
1. Drayton playtests the Sandstone trio. Check the Burrower lunge, Sweep cue and mix of follow-ups and retreats.
2. Playtest Arcanist socket swaps, movement-only reticle spell names, cast countdowns and Ward/Blink weapon follow-ups before Guardian. Defer poise feedback to the final enemy animation pass.
3. Grotto enemies (floors 3-4: Spore Puffer, Vine Lasher, Toad Leaper), one at a time: propose a
   short plan per enemy to Drayton first, as for Sandstone. Design them to ask for longer, more
   varied strings than Sandstone (Drayton: floors teach the combo system now that it's all unlocked).
   Possibly first-time prompts for moves (offered, not decided).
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
