# Progression between runs: boss unlocks, class unlocks, skill tree unlocks

**Shelved, not built.** Drayton, Dec 23 2026: "we should abandon the old unlock doc for now". Don't build from the plan below or from the doc it names. It stays here only for its reasons and for reuse.

**New direction (Drayton, Dec 23 2026: "i really like the idea of a win on a class unlocking hades style modifiers"):** being worked out in the project thread "Brainstorm long-term appeal and progression"; don't build it until Drayton asks ("don't implement this yet though i want to workshop the modifiers"). So far:
- Each class's first win adds its own set of modifiers, usable by every class (Drayton: "yes different sets").
- You switch on any mix before a run; each is worth 1 to 3 points and the total is the run's depth. (Claude's proposal.)
- The pool, Claude's ideas, Drayton: "i like these". Points in brackets; * = proposed for the first version.
  - Guardian (enemies): *Proud (1) elites always have two traits; *Vengeful (2) a death makes the rest of its group attack more often for a few seconds; *Undying (2) elites get back up once at half health unless a finisher kills them; Trespassers (2) one group from a later area on each floor.
  - Grappler (your moves): *No repeats (1) the same strike twice in one loop doesn't raise the multiplier; *Restless (1) the same movement twice in a row costs double stamina; *Fragile (2) getting hit ends your combo; Exacting (1) a Glance adds nothing to the multiplier.
  - Arcanist (your build): *Veiled (1) one item in every chest is hidden until you take it; *Dim branch (1) you choose one status branch to lose for the run; *Toll (2) after the floor 2 and floor 4 bosses the mirror offers two gear slots at random and you pick one to seal for the rest of the run; Dry flask (1) one less dose.
  - Toll first took an item you wore. Drayton: "it incentivizes the player to just change to cheap gear before the mirror", then "yes sealing a slot works". The item goes back to your bag; weapon head and shaft are never offered.
- What you bring back from a run (Drayton, Dec 23 2026, picked "B alongside C" from goals, a carried currency and discoveries; goals not taken):
  - Opal: every floor cleared earns some, spent in the hub on unlocks; "later floors give much more opal".
  - Relics: "epic or legendary drops that unlock significant power spikes if the run is beaten with them in your inventory. after winning a run with one, it should be removed from the spawn pool". This replaces "no permanent power" in the shelved plan below, for relics only.
  - Relic slots are limited and bought with opal (Drayton: "definitely the way to go"). Relics lower the run's depth, never below 0, and weak ones by 0 (Drayton), so "the progression would be raw runs -> relic runs -> modifier runs (low depth) -> relic free (or only weak relics with -0 depth) runs to try and max out depth".
  - Claude's proposals, not answered yet: opal buys options and relics give power; a relic also works in the run you find it, without lowering that run's depth; at most one relic drop a run, epic from floor 3, legendary from floor 5, likelier the longer you go without; depth raises opal, a few relics only drop at depth 3 or more, and the highest depths give looks.
  - What reaching a depth gives is decided after this (Drayton: "the two are tied together").
  - Drayton, "that sounds like a good plan": the four stages, depth = modifier points minus relic costs, what depth gives (above), and some of today's skills start locked: each branch starts with two of its key skills and opal buys the rest. Costs and prices are Claude's first guesses. Open: what costs a lot of opal for players at high depth.
- The table of 3 classes by 9 bosses with the deepest each was beaten at sits by the hub's boss figures (Drayton, Dec 23 2026: "this area can also be where the class x boss table with depth of each sits once that is built out").
- New boss attacks as a modifier (any class): later. Drayton: "not sure i'm ready to start working on new boss moves yet".
- Watch: No repeats, Fragile and Exacting together shrink the multiplier that later floors' health is sized around.

## Opal unlocks (built Dec 29 2026)

First piece of the plan above. Code: `scripts/Important/unlocks.gd` (prices, lists), `Game.all_open`, `earn_opal`, `buy_unlock`; screen `scripts/UI/opal_screen.gd`. Test: `tools/qa/opal_unlock_test.gd`.

- Save 1 has everything unlocked, for testing; saves 2 and 3 play as at release (Drayton, Dec 29 2026: "on save file 1 we leave everything unlocked for testing purposes, but file 2 and 3 could be preserved for true games as the players would experience it at release"). Only while the game runs from the Godot editor (`Unlocks.test_save`), so an exported game has no open save (Claude's addition). The title screen and the hub's pause menu mark it "testing". The sandbox and developer runs have everything on any save and pay no opal.
- Older saves keep all they hold and start with 0 opal and nothing bought. Opal is also counted on save 1, unseen.
- Opal: clearing a floor (its last enemy) pays 1, 3, 6, 12, 20, 30 on floors 1 to 6, the last boss 50, and 5 more the first time a save clears each floor. It is saved at once, so dying or quitting keeps it. Shown as a pickup line and on the end screen. Numbers are Claude's first guesses.
- What starts locked: 40 of the 64 rolled keystones (each of the 12 branches starts with two) and cursed items. Open from the start: every move, status, notable, Fusion and Wildcard. Prices: a branch's locked keystones cost 5, 12, 25 and 40, in any order; cursed items 30; 694 for everything, five or six wins. Which two start and the price order come from the shelved doc below: simple first, not weak first. Drayton hasn't gone through the lists.
- The next real run after buying a keystone is sure to roll it (`new_keys` in the save; one of them if you bought several in a branch).
- Bought at the hub's pool, which was only decoration (Claude's pick). The first click asks, the second pays.
- Cursed items as an unlock: Drayton, Dec 29 2026 ("this should be one of the opal unlockables between runs"). `Game.cursed_unlocked`.
- A new keystone must be added to `Unlocks.KEYS`; the test fails without it.
- Classes (Drayton, Dec 29 2026, picked "Guardian only" over all three from the start): a new save has the Guardian; its first floor 2 boss win opens the Grappler, the Grappler's opens the Arcanist, at once, even if the run then fails. A class that had already beaten a boss or won stays open. `Unlocks.class_open`, `Game.open_classes`. The class screen shows a locked one with how to open it; practice and the lessons offer only open ones; a pickup line and the end screen announce it. The sandbox has all three and never leaves you as a locked one (`Game._keep_class`). No opal price.
- Not built: relics and their slots, modifiers and depth.
- Next (Drayton, Dec 29 2026, on Claude's list: "i don't love starting weapons. the rest sound good though"): relics, then feats that open Wildcards (four of the ten open at first; feats count in lost runs too), modifiers, then a reward for each class's first win over each boss (27; off-hand parts or legendary properties). Looks as something dear for high-depth players later. No starting weapons to buy, no permanent stat boosts.
- Being discussed (Drayton, Dec 29 2026): "start with a much smaller skill tree then have it expand through more unlocks". Nothing agreed.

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
