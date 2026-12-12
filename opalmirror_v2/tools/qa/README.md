# Automated QA tools

Headless Godot scripts for checking the game without playing it. Run them from the
`opalmirror_v2` folder with Godot 4.8 (`godot` below is the Godot executable).

| Script | What it does | Run |
|---|---|---|
| `check_all.gd` | Loads every script and scene; lists anything that fails to compile or load. Run before pushing. | `godot --headless --path . -s tools/qa/check_all.gd` |
| `smoke_floors.gd` | Starts a run and goes through all 12 floors, one line per floor (theme, enemies, chests, and the vault: attempt it passed on (over 20 = checks relaxed), ways to skip a beat, ledges, height, beats; `QA_WHY=1` adds why attempts were rejected). Runtime errors appear in the output. `QA_CLASS=arcanist` picks the class. | `godot --headless --path . -s tools/qa/smoke_floors.gd` |
| `ambush_check.gd` | Seeded floors: triggers every great-room ambush, waits, flags ambushers inside geometry, above a ceiling/deck, or landed on higher ground. `QA_FLOORS="3,6,9,12"`, `QA_SEEDS=6`. Last line is a summary. | `godot --headless --path . -s tools/qa/ambush_check.gd` |
| `walljump_test.gd` | Movement range: a bot jumps into one wall repeatedly (the wall-climb exploit) and between two corridor walls; prints height gained, wall jumps and stamina left. `QA_PERKS=1` gives Wall runner + double jump. The bot is crude: use it to compare before/after, not as absolute numbers. | `godot --headless --path . -s tools/qa/walljump_test.gd` |
| `reach_test.gd` | Movement range: how far a running jump, dash-jump, dash-jump + air dash, slide-jump and crouch-jump carry you on flat ground. The vault generator's gap sizes come from these numbers; rerun after movement changes. | `godot --headless --path . -s tools/qa/reach_test.gd` |
| `vault_moves_test.gd` | Movement range: vault mechanics. Guardian: slide under a 1.5 m ceiling (and walking can't), ramp speeds running / sliding / shield-sledding, chimney height with one or two kicks (`QA_KICKS=1`). `QA_CLASS=arcanist`: bolt-jump heights. | `QA_CLASS=guardian godot --headless --path . -s tools/qa/vault_moves_test.gd` |
| `combo_beat_test.gd` | Sandbox: a bot swings at a tough enemy, clicking on contact, dashing then jumping on the beat with a click after each, dashing on the beat without clicking, dashing late, clicking early, late, and holding the button. Prints each combo step's streak, finisher and damage multiplier, the stamina handed back (regen off), how far the predicted contact was from the real one (ms), the seconds between chained hits (the beat), and a RING line with how long the crosshair ring spent in each mode. | `godot --headless --path . -s tools/qa/combo_beat_test.gd` |
| `style_test.gd` | Opal strings by skill rank: nothing unlocked + full timed string counts; locked dash/jump don't prime; dash unlocked + dash string counts; all unlocked + dash string doesn't (needs all three). Rank follows unlocks, not the combo. | `godot --headless --path . -s tools/qa/style_test.gd` |
| `charge_test.gd` | Hatchet charge against two enemies in a line: a tap (plain strike, combo goes on), a full charge let go on time (x2, cleaves the back enemy, combo goes on), a half charge (combo ends), and charging step 2 mid-combo (streak kept). | `godot --headless --path . -s tools/qa/charge_test.gd` |
| `counter_test.gd` | The enemy's turn: combo holds and poise (Opalbuster holds 3 times, breaks free on the 4th), a hold cutting a wind-up short, dashing a real Opalbuster Slam (avoids it, primes a counter that fires as a timed dash special), jumping it instead (you take the hit), a hit cancelling a primed counter, and an 8 s timed-click fight reporting damage taken / attacks started / break-frees. | `godot --headless --path . -s tools/qa/counter_test.gd` |
| `moves_frames.gd` | A class's weapon moves (chain with timed clicks, then dash / slide / air specials) captured at wind-up end, mid-strike and follow-through, for checking swing poses (QA_HEAD=pick swaps the weapon). Writes /tmp/sk_NN.png + /tmp/sk_list.txt. | `QA_CLASS=grappler xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x720 -s tools/qa/moves_frames.gd` |
| `dummy_test.gd` | Sandbox: spawns the F1 Test Dummy, hits it hard and waits; PASS if it is still alive, got knocked back, walked back to its spot and the player took no damage. | `godot --headless --path . -s tools/qa/dummy_test.gd` |
| `screenshot.gd` | Starts a run on `QA_FLOOR` and saves what the player sees to `QA_OUT` (PNG). Needs a real or virtual display (on Linux: `xvfb-run -a godot --path . --rendering-driver opengl3 ...`). | `godot --path . -s tools/qa/screenshot.gd` |

Notes
- Runs are flagged as dev runs, so they never touch best-run records or the clear-time log.
- Seeds go through `Dungeon.debug_seed`, so a flagged floor can be reproduced: same floor + seed = same layout.
- To make a new checker, copy `ambush_check.gd`: it already handles loading seeded floors one after another; replace the "ambush" and "check" phases.
- `swing_onion.gd` + `onion_sheet.py`: renders a weapon's combo moves pose by pose (QA_HEAD, QA_SHAPES) and builds a time-ordered grid and an onion skin per move in /tmp/onion. Run under xvfb at 1280x720.
