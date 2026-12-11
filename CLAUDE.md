# Opal Mirror: notes for Claude

A first-person 3D pixel-art roguelite made in Godot. The game is in `opalmirror_v2/`; `opalmirror/` is the old version.

## People and workflow
- Drayton (`Drayton's-Branch`) and Noah (`Noahs-Branch`) each push only to their own branch.
- `playtest` is for shared testing. Claude merges a branch into it only when Drayton asks; it is usually a fast-forward from `Drayton's-Branch`. `main` gets an occasional checkpoint from `playtest`, also only on request.
- Before working, fetch and bring `Drayton's-Branch` up to date with `origin/playtest` if playtest has new commits (Noah's work).
- Drayton pulls with GitHub Desktop on Windows, at 2560x1440. To get playtest work, Noah merges `playtest` into his branch; a plain pull won't bring it.
- Never commit `.import` churn or a `project.godot` rewritten by the editor. Discard it (`git checkout -- opalmirror_v2/assets`).
- Keep Godot runs few and targeted: they are slow and cost tokens. Prefer `check_all` plus one test or screenshot that covers the change.

## Engine
- Godot 4.8 (Noah's code uses 4.8-only API such as `Basis.scaled_local`, so 4.4 can't parse the project).
- The UI is 480x270 with canvas_items stretch and aspect expand. The world renders in `scripts/Visual/world_view.gd` (a SubViewportContainer at 2x detail). Its grow direction must be END, or Godot 4.5+ pushes it into the top-left corner.
- Since 4.5, Controls grow from their centre unless the grow direction is set.

## Text and font
- The UI font is `assets/fonts/enchanted_land_opal.otf` (an edited Enchanted Land). Edits are scripted in `tools/fonts/` with fontTools.
- `Game._fit_text_grid()` sets font oversampling to s/k, where s is the root final-transform scale and k = floor(s/2), so text pixels stay whole screen pixels.
- Subpixel positioning is ONE_HALF; otherwise 4.5+ spaces letters unevenly.
- In 4.8 the theme's default font (used by plain Labels) is a different FontFile instance from `load(UI_FONT)`. `Game._ready` configures the theme's copy and uses it as `Game.ui_font`; never configure a separately loaded copy.
- No faux bold. In-world labels use ReadableLabel with the UI font.

## Systems touched recently
- Melee combo: `scripts/Player/melee_combo.gd` (TEMPO, beat window, streak/finisher multipliers). The chain continues only on a timed click. A mistimed click (or holding attack) restarts at step 1 only once the swing has fully recovered (end of `ret`), and that swing is `_sloppy`: it doesn't hold enemies. So spam-clicking is slower than the beat and leaves you open. The beat is the blade reaching its target (predicted along the swing path, pinned on the real hit), with separate windows: a click counts from CLICK_EARLY 0.08 s before to CLICK_LATE 0.35 s after contact (respond to the hit), a dash/jump/slide from MOVE_EARLY 0.1 s before contact through the follow-through and MOVE_HOLD 0.2 s into the hold (`_move_on_beat`). A move in its window primes the next step (`armed`): place and streak are held for ARM_TIME 0.9 s whatever the move, the ring stays lit in opal and shrinks as that runs out, and the next click fires that move's special as a timed step; no click and the combo ends. Off the beat, moving during recovery ends the combo (`MeleeCombo.movement`, called from Player). Chained steps land on a steady beat: the next wind-up stretches or shrinks (WIND_MIN..WIND_MAX of natural) so contact comes one beat after the last (`_beat_len`: the moveset's "beat" in seconds, else its average natural hit-to-hit gap, at least BEAT_MIN 1.1 s). Each moveset has its own "tempo" (swing speed, default TEMPO 0.4) and "beat": sickle 0.42/0.85 s, hatchet 0.4/1.0 s, spear 0.4/1.05 s, pick 0.4/1.15 s, maul 0.5/1.3 s. Primed specials fire on the click, so they can land off that beat.
- The enemy's turn (`Enemy.beat_hold`, `MeleeCombo._counter`): a landed combo hit that can chain holds that enemy (no new attacks, a wind-up is cut short, moves at 45%) until just after the player's next beat. Each hold spends poise (`Enemy.poise`, -1 = from knockback_resist: light 3, medium 2, heavy 1; specials cost 0.5); out of poise it breaks free, attacks at once and can't be held for 3 s. Each ability lists the moves that dodge it (`EnemyAbility.dodged_by`, set in its `_init`): that move within DODGE_TIME 0.35 s before the hit lands avoids it and primes a counter (`MeleeCombo.try_dodge`, called from `Enemy.hit_player`), as does a perfect block; the next click is a timed special that continues the streak. Other moves don't help, and a dash's i-frames don't cover attacks that don't list "dash".
- Enemy design: every ability must call `enemy.telegraph(windup)` at the start of its wind-up (sets `Enemy.strike_in`, which lets a combo hold cut the wind-up short; `EnemyAbility.exit()` clears it), set `dodged_by` in `_init` (current: slam/charge/burrow/hop/leap/spin_rise dash; dive/snare dash+slide; shell_spin/stomp jump; projectiles, spores and eruption spikes none, as they don't land through `hit_player`), and deal its hit through `enemy.hit_player` so dodges apply.
- Planned: a rework of all enemy attacks. Design each attack around the combo (combo holds, the enemy's turn, dodge counters). Open questions to settle then: whether a dodge must go a certain way (sideways or away, not into the attack; today only the move and timing matter); giving projectiles, lobbed crystals, spore clouds and eruption spikes a dodge moment (today they don't land through `hit_player`, so they can't be dodged for a counter); `strike_in` for charges and projectiles, which land after their wind-up ends; and poise per enemy. Keep wind-ups readable at the combo's pace (beats 0.85-1.3 s).
- Special steps (dash/slide/air/down in `weapon_movesets.gd`) replace whichever chain step you're on and can be the finisher (+10% finisher damage per different special in the chain). Only timed special steps refund stamina (1.0); plain timed hits refund none. Base stamina regen is 0.25/s. Special-step trails are cool opal and linger longer.
- Crosshair: `scripts/UI/crosshair_arcs.gd` draws the stamina arc (lower left), the off-hand arc (lower right), the combo ring (`MeleeCombo.ring_state`: approach closing at a fixed speed over APPROACH 0.5 s and landing on contact, glow fading over the click window, faint opal outline while a move still counts, shrinking opal ring while primed), the ripple and the miss flash. It is wired in `scripts/UI/hud.gd`.
- Movement, stamina, vaults, Aimed Blink: `scripts/Important/Player.gd` and the vault generator. Gap sizes come from `reach_test`.
- Noah's level generation: ruin builder, doorways, hallways, bridges.

## QA (`opalmirror_v2/tools/qa/README.md` has the full list)
- Run from `opalmirror_v2/`. Linux binary in past sessions: `/home/claude/godot48/godot`. If it's missing, download `Godot_v4.8-stable_linux.x86_64.zip` from the godotengine/godot GitHub release `4.8-stable`.
- On a fresh checkout, first run `godot --headless --path . --import`.
- `check_all.gd` before every push. Use `screenshot.gd` under `xvfb-run` with `--resolution 2560x1440` for visual checks (`QA_INVENTORY=1` opens the inventory).

## Commits
Commit as `git -c user.name="Claude" -c user.email="noreply@anthropic.com" commit`, and push with `git -c push.negotiate=true push origin "Drayton's-Branch"`.
