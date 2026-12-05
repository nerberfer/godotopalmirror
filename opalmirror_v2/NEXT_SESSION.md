# Next session: to-do list (from Dec 3, 2026)

These are ideas the user listed at the end of a session. Notes in *italics* are Claude's first thoughts and are not decisions yet.

## 1. Dark splotches (still there)
They are round and get **darker and more obvious the farther away you are**, so they stand out too much. The fixes so far (lighter values, then Amethyst cracks only) did not solve it.
*Likely cause: the "multiply" decals (round grime blobs: wall frame 3, floor frame 1, in `level_dresser.gd → _decals`). They are unshaded and use multiply blending, so they don't get the distance fog that the surface under them gets. The fog brightens distant walls and floors, but the decal still darkens them, so it reads darker with distance. It could also be the blob shadows under enemies and props, so check which one it is first. Fix options: drop the round grime frames completely, or draw the decals with normal (lit, fogged) blending using semi-dark colours.*

## 2. Minimap that reveals as you go
The user keeps getting lost. Rooms should get revealed as you enter them.
*The generator already has `rooms`, `room_cells` and `corridor_cells`. Draw a small corner map from those. Mark a room as seen when the player enters it (and corridors as you walk them). Show the player arrow and the exit portal once it has been seen. Possibly a bigger version on Tab or M.*

## 3. Loot drop rates are too generous
By floors 2–3 the user keeps getting very high-tier loot. The difficulty curve should match the player's power curve.
*Look at `ItemDB.roll_rarity` / `roll_part(floor, luck)`, chest luck (`0.8 + 0.1*floor`), elite part drops and the 4% chance from breakables. Plan: tie rarity weights to the floor number (Epic and Legendary mostly from floor 4–5 onward), lower chest luck early, and compare item power against `enemy_health_mult` / `enemy_damage_mult`. Maybe simulate a run in Python to check the curves.*

## 4. Off-hand items: shields and magic staffs
- **Staffs** hold **scrolls** that the player finds, and each scroll casts a different ranged spell.
- **Shields** could also be modular, but the user wants help brainstorming how.
- **Gems in any of these** would be cool, but gem stats may need reworking per item type.

*Brainstorm starters:*
- *Shields as boss + rim + face: the boss gives an active ability (bash, parry window, reflect projectiles), the rim gives block angle and stamina, the face gives weight vs. speed.*
- *Gem effects keyed by slot: e.g. Ruby = burn on weapon, burning aura on block, fire bolt on staff.*
- *Off-hand would need its own inventory slot plus right-click / block input.*

## 5. Verticality and platforms
Some rooms in each level should have platforms and height.
*Options: raised platforms or balconies made from the stone material in `PropMesh`, ramps and steps, pits. The navmesh and the enemy AI (can enemies jump?) need planning.*

## 6. Movement overhaul
Dashes, slides and wall jumps that all chain together smoothly (momentum carries between moves).
*Plan in `Player.gd`: a dash with a cooldown and i-frames, a slide (crouch while sprinting that keeps speed and lowers the camera), and wall jumps (wall-normal detection, small upward-plus-away boost, coyote time). Probably a movement state machine. This fits well with #5.*

## 7. Unlockable subclasses
Each class gets subclasses that are unlocked over time. Each has a different passive and possibly other differences (starting kit, which off-hand parts drop, small rule changes).
*Passive ideas already discussed for the Arcanist (it uses Siphon for now: every kill restores a spell charge):*
- *Spellweave: each melee hit takes 0.4 s off spell recharge (mixes weapon and spells).*
- *Arcane footwork: casting in mid-air refreshes your air dash, once per jump (ties into movement).*
- *Overflow: +1 max charge, and a spell cast at full charges hits harder.*
*How it fits the code: passives are entries in `ItemDB.CLASS_BOONS` (additive keys are listed in `Game.new_run`), and kits and allowed parts are in `ItemDB.CLASSES`. A subclass could be another entry that has a `parent` class, plus an unlock condition saved between runs (there's no save of progress between runs yet), plus a second step in the class picker. Behaviour passives such as Spellweave need small hooks in `Player.gd`. The unused `spell_cd` boon still works, so a "faster recharge" subclass is a one-line entry.*

## 8. Full sound design
The game has no sound yet: no audio files and no audio players in any script.
*Scope: movement (footsteps per floor material, jump, land with a heavier thud on hard landings, slide, dash, wall jump, mantle, grapple fire/reel/clink), combat (swings per weapon head, hits, crits, kills, blocks and perfect blocks, each spell's cast and impact), enemies (alert, attack wind-up, hurt, death), the world (chests, breakables, doors, portal, pickups, a vault "solved" sting), UI (hover, click, equip, rarity jingle on drops) and music/ambience per floor theme. Plan: one `Sfx` autoload with a pool of `AudioStreamPlayer3D`s, small pitch and volume variation so repeats don't sound identical, and audio buses (Master, Music, SFX, UI) with volume sliders in a settings menu. The sounds need a source: made in a tool like sfxr/jsfxr, CC0 packs, or a mix of both.*

## 9. Art pass
A consistency and polish pass over all the visuals.
*Candidates: one shared palette across props, weapons, off-hands and UI; enemy sprites and animations (wind-up tells, hurt flash, death); hit effects and particles (sparks, dust on landing, a dash trail, spell impacts); a lighting and fog pass per floor theme (ties into the dark-splotch issue in #1); the HUD and inventory frames, fonts and icons; the main menu and class-select screen; and texture variety on walls and floors so long rooms don't repeat visibly. Worth agreeing on a short style guide first (pixel density, outline rules, shading direction) so the pass stays consistent.*

## 10. Spell balancing
Tune the Arcanist's spells against each other and against melee.
*Numbers to look at: staff charges, recharge times and power (`ItemDB.STAFFS`), each scroll's damage share and area (`spells.gd`: Firebolt 100% + splash, Frost 3x40%, Chain Spark 70% falling 20% per jump, Stone Fist 140% area after 0.35 s, Blink 7 m, Ward 30% of max health for 5 s), the +10% per scroll rarity, slots per staff, and how much Siphon (a charge per kill) speeds things up in crowded rooms. Target: sustained spell damage about 25-30% of melee, with each scroll best at something different. A Python sim of a room fight (charges, recharge, kills) would show how often you're out of charges.*

## 11. Level design overhaul (in progress, started Dec 3)
From a design doc (18 room archetypes, layout modifiers, movement-first rules) plus 3D and top-down sketches.
**Rule:** difficulty = the movement a room asks of you, not its size or clutter. Every room is a small movement playground.

**Decisions**
- Enemies and high ground: for now, fighting areas stay connected by ramps/stairs and jump-only spots ("perches") are optional and enemy-free. Later, melee enemies get marked leap points (some already leap, spin up or blink).
- Bottomless pits (Central Abyss, Floating Islands): falling costs some health and returns you to the last safe ledge. Deep pits get volumetric fog.
- The route between doorways is always doable with the base kit. Optional routes and rewards scale with depth and the gear you'd likely have by then (like the vault).
- First archetypes: Column Forest, Sunken Arena, Split-Level Hall, Terraced Cavern.

**Enemy design direction (user):** fun, movement-based combat. Requirements: quick enemies, attacks that make you use movement tech (dash through, jump over, wall-jump away), and enemies that can move like you.

**Phases**
1. Movement model + route checker. *Done (first version):* `RoomLayout` walk graph (enemies: ramps only) and base-kit graph (hop up 1.6 m over 1 cell of air, level hops over 2, drop anywhere). Every walkable cell is reachable on foot from the doorways; big tiers get 2 ways on where they fit.
2. Room recipe system. *Done:* `scripts/World/room_layout.gd` builds a heightfield (levels + ramps/stairs + perches) that `TallRoom` turns into geometry. Python twin `levelgen/layout.py` (+ `sim_layout.py`, `render_layout.py`).
3. Archetypes on the one-height floor. *Done:* the first 4, plus stairs (stepped visuals over a smooth ramp collider), climbable column chains with rewards on top, pit pillars, pit fog. *Dec 4:* Central Abyss (void-out: 15% health, back to the last safe spot; fog only here now), rectangular sunken pits, no small sunken specks, no solid walls inside rooms (hall/atrium holes removed, enclosed holes filled). Later Dec 4: rounded pillars (75%), coves in inside corners, pilasters on jutting corners, walkers stop at edges, wisps hover over pits. Phase 3b (Dec 4): rounded tier/pit corners; 8 more archetypes (Pillar Gauntlet, Asymmetric Pillars, Overlapping Platforms, Descending Pits, Ramp Playground, Floating Islands, Broken Bridge, Wall-Run Corridor); buttresses (shaped walls) in 40% of rooms; wall jumps (up to 3.6 m with something behind you) in the route checker. Phase 3 finished Dec 4: Spiral Ascent, wall alcoves (recesses, some with coins), sandbox room-type picker. Descending Pits and Broken Bridge only fit ~1 room in 100 (need big rooms: phase 5).  *Next:* Pillar Gauntlet, Asymmetric Pillar Chamber, Descending Pit Complex, Ramp Playground, Broken Bridge, Floating Islands, Overlapping Platforms, Spiral Ascent (solid underneath), Wall-Run Corridor (long room with jutting wall blocks). Also shaped walls (buttresses/recesses) as a modifier.
4. Walkways with open space underneath. *Done Dec 4 (first version):* a deck layer in `RoomLayout` (`decks`, `rails`, `posts`): slabs 3 m up (2.7 m headroom, every enemy fits under) over floor that stays walkable, stairs up to 1 m per cell, checked by `_decks_reachable`. Open edges, with a low rail on about half the straight runs (RAIL_CHANCE). Mezzanine Crossing (a walkway along the room, stairs at one or both ends; ~75% of rooms fit) and Multi-Level Courtyard (two balconies joined by a bridge, stairs at opposite ends; ~20% fit). Wisps start on decks 70% of the time; 2-4 shards up there. Melee leap (AbLeap) now reaches decks (gap < 3.4 m) wherever the arc is clear: nothing overhead and a clear line to you. Python twin: `levelgen/decks.py`, `render_decks.py`. Grand Atrium and Vertical Shaft wait for phase 5 (bigger rooms).
5. Bigger rooms for the giant archetypes. *Done Dec 4 (first version):* the generator places "great" rooms first (22-26 cells a side; one from floor 2, two from floor 6), never the start, exit or vault. They pick from `GREAT_WEIGHTS` (Grand Atrium 35%, Descending Pits 20%, Broken Bridge 20%, Courtyard 15%, Floating Islands 10%; the others as fallbacks). In a great room the sims fit Grand Atrium, Courtyard, Descending Pits and Floating Islands 100% of the time, Broken Bridge 40%. **Grand Atrium:** balconies 3 m up along both long sides (own stairs each), an upper tier 6 m up (landings at both ends + a bridge down the middle) reached by two 6-step flights from the floor. Python twin: `levelgen/decks.py` (grand_atrium), `sim_great.py`, `render_atrium.py`. Great rooms also get (Dec 4): shard trail, high cache (crow's nest pillar in walkway rooms), ambush on entry, launch vents (50%), hanging lanterns + denser torches. Walkway rails removed (RAIL_CHANCE 0), posts sparse. *Still to do:* Vertical Shaft (after room heights, 5b).
5b. **Verticality between rooms** (user, Dec 4): rooms at different heights; corridors both climb (stairs) and arrive high in the next room; some high doorways jump-only; the height span grows with depth but floor 1 already asks for movement tech. Steps: (1) generated corridors + ceilings outside the nav region so every height bakes - *done Dec 4* (`corridor_builder.gd`; `_build_tiles` and the GridMap tiles are no longer used, the GridMap stays for cell maths); (2)+(3) *done Dec 4 (first version)*: `_assign_heights` in dungeon.gd gives each room a base (1.5 m steps; span `height_span()`: 3 m on floor 1, 4.5 on 2-3, 6 on 4-5, 9 on 6-7, 12 after; the vault stays at 0 and corridors into it climb first), rooms are built at 0 under holders lifted to their base, corridors climb (`_climb`: stairs on a straight run, ~44% of corridors fit) with CLIMB_CHANCE 0.55, otherwise stay at the higher room's height and arrive at a raised doorway (`RoomLayout.add_landing`: stairs down ~94%, else / JUMP_ONLY_CHANCE 0.3 step blocks to mantle). TallRoom walls under a raised doorway. Python twin: `levelgen/sim_heights.py`. Notes from the design: room base heights (build each room under a y-offset node; cell_level absolute); climbing corridors (stairs on a straight run, rise <= 1 m/cell; corridors are almost always room-to-room, 2 rooms per corridor component) and high doorways (raised landing on the keep cells + stairs, or jump-only); TallRoom needs per-doorway corridor height (wall below a high door); (4) Vertical Shaft - *redone Dec 4*: medium room (8-16 a side) with exactly 2 links, top room lifted `shaft_height()` 18/24/30 m; abyss bottom with a ledge at the way in; `RoomLayout.build_shaft` places floating `plats` round the ring (rise <= 1.4, one-slot gaps, corners never gaps, extra laps as needed), TallRoom `_plats`. Python twin `levelgen/sim_shaft2.py` (100% fit, ~18 platforms). (5) minimap height cue.
6. Mastery rewards: high routes, hidden alcoves, shortcuts.
7. Depth tuning tables (early / mid / late / mastery) and playtesting.

Also needed: the void-out rule for bottomless pits (phase 3), wall-jump routes in the checker (it only counts hops and mantles now), and melee leap points (phase 4-ish).

## 12. Class-dependent vault rooms
Each class's vault puzzle should be built around that class's off-hand, not just the shared moves.
*Already started: Grappler vaults make walls hook-proof and add hook rings, ring hops and a ring-chain gate (`jump_puzzle.gd`, grapple flag). Ideas for the others:*
- *Guardian: dart or bolt traps along the climb that you block (or reflect with a Mirror emblem to hit switches); breakable walls you open with a Ram bash; a perfect-block timing gate.*
- *Arcanist: rune targets you shoot with spells to raise platforms or open shortcuts; gaps sized for Blink (and checking that Blink doesn't skip the whole puzzle, like the grapple did); hazard stretches you cross under Ward; Stone Fist pillars as steps.*
- *Shared rules: the base solution must still work with the starting kit; class tools open faster or optional routes and bonus loot; the reachability check needs to know each class's tools.*

## 13. XP, levels, coins and floor shops (first version done Dec 4: tune after play)
- **Shards become XP.** Whatever drops shards now (kills, chests, breakables, salvage) gives XP instead. Levelling up grants stats, and maybe a point on an **upgrade tree**.
- **Coins** are a new currency you collect.
- **Shops:** each floor has a chance to spawn a shop, tuned so one shows up roughly every 2-3 floors (a pity timer would keep it from ever skipping too long). Buy items there with coins.

*Notes from the current code: shards are added through `Game.add_shards` (pickups, salvage) and spent at the merchant (`hud.show_shop` / `_shop_buy`). (Done: the mirror's boons are gone; levels feed the radial skill tree, and a full clear earns a timed chest.) Things to decide: what salvage gives (coins?), whether the "Shard find" bonus becomes XP gain or coin find, and whether the tree is per class (it could tie into the subclasses in #7). Save/HUD/sandbox all reference shards and need updating.*

---
**Current state, for reference:** in-world text is drawn on the HUD overlay (`scripts/Visual/readable_label.gd`). There are floor themes (`level_theme.gd`), 3D props (`prop_mesh.gd`) and room roles (`level_dresser.gd`). The sandbox hub has 6 themed rooms (`dungeon_generator.gd → SANDBOX_ROOMS`). See `README.md` for the full file map.
