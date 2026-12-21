# Agents working on Opal Mirror

Rules for every coding agent on this repo (Claude Code, Codex, any other). Drayton is the
designer and decides; agents implement, test, review and record.

## Read first, every session
1. `CLAUDE.md`: the project's notes. It is the ONE shared design log and workflow rulebook for
   all agents, despite its name. Follow its workflow, engine, font, QA and commit sections.
   Each system's decisions are in `notes/<system>.md`, listed in CLAUDE.md: open
   the ones for the systems you touch or review.
2. `HANDOFF.md`: where the last agent stopped, what is in progress, what is next.
3. `git log --oneline -15` on `Drayton's-Branch`.

## Roles
- Primary implementer: Claude (Claude Code). Backup implementer and reviewer: Codex.
- Only ONE agent implements at a time, on `Drayton's-Branch`. The other may review.
- Whoever is implementing owns `HANDOFF.md` until they hand off.

## Branches and commits (same as CLAUDE.md, plus agent identity)
- Work on `Drayton's-Branch`. Before starting: `git fetch`; if `origin/playtest` has commits
  that the branch lacks (Noah's work), merge them in first.
- Never push to `Noahs-Branch` or `main`. Fast-forward `playtest` to `Drayton's-Branch` only
  when Drayton asks.
- Commit with your own name so the log shows who did what:
  - Claude: `git -c user.name="Claude" -c user.email="noreply@anthropic.com" commit`
  - Codex: `git -c user.name="Codex" -c user.email="codex@openai.invalid" commit`
- Push: `git -c push.negotiate=true push origin "Drayton's-Branch"`.
- Never commit `.import` churn or an editor-rewritten `project.godot`
  (`git checkout -- opalmirror_v2/assets`). New assets' own `.import` files and new scripts'
  `.uid` files are fine.
- Generated files: follow CLAUDE.md "Generated files" (texture imports keep
  `detect_3d/compress_to=0`, commit new assets' 4.8 `.import` files with them, keep
  `project.godot` in the editor's layout, and check a real editor run leaves git clean before
  pushing asset changes). Drayton doesn't want unneeded file changes in GitHub Desktop.
- Small commits, one piece each, pushed when that piece works (tests pass).

## Design decisions
- Ask Drayton before any design choice that isn't already settled in `notes/`. Offer a
  recommendation, and don't guess.
- Record every decision in its system's file in `notes/` (the "Enemy redesign decisions"
  list in `enemy-design.md`, or the system's own bullet) with a one-line reason and "Drayton" as the source. Update a decision in place when it
  changes; don't leave contradictions.
- Keep replies to Drayton short and plain. No mockups or screenshots unless he asks.

## Testing (details in CLAUDE.md "QA" and `opalmirror_v2/tools/qa/README.md`)
- Godot 4.8 only. Linux: download `Godot_v4.8-stable_linux.x86_64.zip` from the
  godotengine/godot GitHub release `4.8-stable`; on a fresh checkout run
  `godot --headless --path . --import` from `opalmirror_v2/`.
- Before every push: `godot --headless --path . -s tools/qa/check_all.gd` (0 failed), plus the
  one test that covers the change (e.g. `counter_test.gd`, `scarab_test.gd`, `sentry_test.gd`).
- Godot runs are slow: keep them few. Sandbox bot tests depend on the random layout; rerun a
  failure before blaming code.
- QA scripts run with `-s` load before autoloads: don't reference autoload-dependent class
  names (e.g. `EnemyAbility`) in a test's type checks; use `has_method`.
- If you can't run Godot in your environment, say so in your reply and in HANDOFF.md, and list
  exactly which tests Drayton or the next agent must run.

## Handing off (do this before you stop, or when usage is nearly out)
Update `HANDOFF.md` and push it:
- what you finished (commit hashes), and whether it's on `playtest`
- anything half-done (and what state the code is in: committed, stashed, or describe it)
- tests you ran and their results; tests you couldn't run
- the next steps, in order, and any open questions for Drayton

## Reviewing another agent's work
Review the commits named in the request (or `git log origin/playtest..HEAD`). Report findings
in your reply, most severe first, each with file:line, the concrete failure scenario, and a
suggested fix. Don't commit fixes during a review unless Drayton asks. Check at least:
1. Correctness: GDScript 4.8 parses (typed `:=` from untyped values fails: see CLAUDE.md
   history), no null access on freed nodes, signals and timers cleaned up in `exit()`.
2. Enemy ability rules (`notes/enemy-design.md`): `enemy.telegraph(windup)` at the start of
   every wind-up; `dodged_by` set in `_init`; hits go through `enemy.hit_player` or
   `Enemy.strike_player`; misses call `evade(...)`; travelling attacks keep
   `enemy.strike_in` updated; `finish()` at the end; wind-ups use the tiers
   (WIND_QUICK 0.9 / WIND_STD 1.2 / WIND_HEAVY 2.0) unless a decision says otherwise.
3. Combo invariants (`notes/combat-combo.md` and `enemy-design.md`): timed play is always
   fastest; holds and poise; counters (free hold, x1.3, COUNTER_ARM, surge stop); taking a hit
   never breaks the streak except a breaker attack; early-floor enemies have no breakers.
4. HUD rules: rewards burst out from the centre (no shake or edge flash), damage presses in from
   the edges; no keybinds in move text; text stays whole-pixel (font rules in CLAUDE.md).
5. Process: the system's notes file updated with the decision and reason; the QA README lists new tests; no
   `.import` churn committed; commit messages say what and why.
