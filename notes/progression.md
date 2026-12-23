# Progression between runs: boss unlocks, class unlocks, skill tree unlocks

**Shelved, not built.** Drayton, Dec 23 2026: "we should abandon the old unlock doc for now". Don't build from the plan below or from the doc it names. It stays here only for its reasons and for reuse.

**New direction (Drayton, Dec 23 2026: "i really like the idea of a win on a class unlocking hades style modifiers"):** being brainstormed in the project thread "Brainstorm long-term appeal and progression"; nothing is decided beyond that sentence. Don't start on it until Drayton asks.

## The shelved plan (Dec 21 2026)

**Not built yet.** Drayton, Dec 21 2026: "document this for now and implement/fine tune it later once the bosses are in". Don't start on it until Drayton asks. Lists of every unlock, with a Pick column Drayton hasn't gone through yet: Claude Doc "Opal Mirror: boss unlocks" (https://claude.ai/artifact/7b5y2kXgiL3HRyAUwmNNwS). Read its picks before building; the doc wins over the names here. All numbers are first guesses.

- Variety and challenge carry over, not power: no permanent stats, saved currency or kept gear. Reason: the floor curve is sized from measured builds (`tools/qa/build_curve.gd`), and permanent stats would throw it off. Every combo move, status, notable and Fusion is there from the first run (see "Combo access" in `combat-combo.md`).
- Bosses (Drayton): eventually three for each two-floor area, at the end of floors 2, 4 and 6: nine per class, 27 first wins, each with an unlock. Only the Elder Geodeback exists today (`LevelTheme.BOSSES` holds one per environment and needs to hold a list).
  - A boss the class hasn't beaten always comes first; random once all three on that floor are beaten (Drayton agreed). Reason: an even draw takes about 9-10 winning runs a class instead of 5.
  - The three bosses on a floor are about equally hard, each testing a different skill. Reason: a win shouldn't make the next run worse.
  - A win is saved the moment the boss dies, even if you die later in the run.
- Classes (Drayton): only Guardian at first. Guardian's first floor 2 boss win unlocks Grappler; Grappler's first floor 2 boss win unlocks Arcanist.
- Run length: runs end after floor 2, then floor 4, then floor 6 (Drayton's idea). Claude's proposal, explained to Drayton but not explicitly confirmed: each step opens once for every class together, on the first win with any class, while beaten bosses stay per class. Reason: legendaries can't drop before floor 5, so repeating the short runs for each class cuts builds off six times instead of twice.
- Boss unlocks are new content for that class, so today's loot isn't held back: first boss on a floor = an off-hand part, second = a class keystone, third = a legendary property for that class's off-hand (off-hand parts have none today). All nine with a class = a second version of it; all 27 = a secret boss built from one of your winning runs, then difficulty levels. These are proposals; see the doc.
- Skill tree (Drayton: "progressively unlocking skill tree node rolls and not having all of them in the game by default"; he approved this structure): only rolled keystones and Wildcards start locked, 24 of 64 keystones (two per branch) and 4 of 10 Wildcards open. Reason: each branch rolls one keystone a run, so two is the fewest that still varies.
  - Learn a branch's keystone, then beat a boss in the same run: that branch's next keystone unlocks, at most one per branch per run. The next run is guaranteed to roll it. Order is simple first, not weak first. The nine boss keystones come on top.
  - Wildcards unlock by feats that also count in lost runs.
  - `SkillTree._cluster` picks from the full list today. Keep the `CLASHES` rule and `_for_class` working with the smaller pool: Glacier Heart is Guardian only.
- Progress in the main menu (Drayton wants it): a broken mirror per class, nine shards each, one row per boss floor; small on the title screen, large on a "The Mirrors" screen beside Past Runs, with a second page for the tree. Mockups, not reviewed yet: `/mnt/project-files/progression/`.
- Saving: use its own file with a version number; past runs are already in `user://runs.json` (`run_log.gd`). `Game._save` writes a fresh `save.cfg` each time, so sections it doesn't know are lost.
- Testing: developer runs use a separate test save that starts as a new player, halfway, everything unlocked or a copy of real progress; F1 switches for every boss, keystone and Wildcard, a reset, and "win / die now"; the sandbox always has everything. A test should check that every unlock can be earned and then turns up, and that no branch or loot slot is ever empty.
