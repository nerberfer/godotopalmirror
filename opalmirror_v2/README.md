# opalmirror v2

A first-person pixel-art dungeon crawler roguelite, built on the original prototype.
The game renders at 480x270 (16:9) and expands to fill any screen shape, so there are no black bars.
Open this folder in **Godot 4.4** (Import → select `project.godot`) and press F5.
The first open takes a little while because Godot imports all the textures.

## In-game Claude console (dev)
Running from the editor, press **F2** to report a bug or ask Claude about the code mid-run, and have it
make fixes that reload into the running game. Setup (each tester, once): see [CLAUDE_CONSOLE.md](CLAUDE_CONSOLE.md).

## Menu & sandbox
The game opens on a title screen: **Start Run**, **Sandbox**, or **Quit**. The Sandbox is one big arena with no
floors. Press **F1** there to build any weapon (head / haft / gem / rarity), spawn any enemy (optionally as an Elite
with chosen traits), toggle god mode, heal, or drop random loot. Esc → Main menu returns to the title.

**Rendering:** the 3D world and the on-screen weapon render at 480x270 and are scaled up with crisp pixels
(`scenes/game_root.tscn`). The HUD and menus render at your monitor's resolution so text stays sharp.

## Controls
These are the defaults. **Settings → Controls** lets you rebind every action except Esc (two bindings each,
keys or mouse buttons including the wheel). Taking a key that's already used moves it off the other action;
**Reset to defaults** puts everything back. Bindings are saved with your settings.

| | |
|---|---|
| WASD | move |
| Mouse | look |
| Left click | swing your weapon (with a Ram emblem, while blocking: shield bash) |
| Right click | off-hand: hold to block (Guardian's shield), click to fire the grapple (Grappler), click to cast (Arcanist) |
| Mouse wheel | switch spell (Arcanist) |
| Tab | inventory: drag to move, right-click to equip / take off, X or the bin to salvage |
| Q | raise your flask (weapon and off-hand go down); left click drinks a dose; Q again puts it away |
| R | skill tree: spend the points you get from levelling up |
| E | interact: trade with a merchant, step through the awakened mirror |
| F1 | sandbox test panel (Sandbox only) |
| F2 | Claude console (only when running from the Godot editor; see CLAUDE_CONSOLE.md) |
| Ctrl / C | slide (always available; hold while landing to slide out of a jump; keep holding to stay crouched) |
| W into a ledge (airborne) | mantle: grab a ledge up to ~0.9 m above your feet and pull up (always available) |
| Shift | dash, on the ground or once in mid-air (1 s cooldown). Forward and sideways only; the Guardian can also dash backward |
| Shift then Space | dash-jump: jump during a ground dash (or just after) to carry most of its speed into the air |
| Space near a wall (airborne) | wall jump (2 in a row before you land; the second lifts you much less) |
| Let go of Space early | shorter hop |
| M | full map (minimap is always in the top-right) |
| Space | jump |
| Esc | pause menu |
| R | retry (on the death screen) |

## Gear
Weapon (head + shaft + gem), **body armor** (leather / chain / plate: damage reduction,
max health, speed) and **boots**. Everyone always has the full move set: crouch, slide, mantle, dash,
air dash and wall jump. Gear **enhances** it. Boots have a signature enhancement: Runner's (Quick dash:
much shorter cooldown, 20% further), Climber's (Wall runner: 4+ wall jumps in a row that lose less height, slower wall slide),
Featherstep (Spring step: ~25% higher jumps) and Windwalkers (Twin air dash). Rare+ boots roll extra ones
(incl. Long slide), and Rare+ body armor rolls one or two too. **Double jump** is the rare one: it can only
roll on Epic or Legendary gear, and even then only about a third of the time. The first chest of every run holds boots.

**Air control** is gentle when speeding up or steering and strong when braking. Pull back to land a short
hop, or let go of the keys and you drift to a stop.

## Classes
**Start Run** asks for a class. The class decides your **off-hand** (and only that off-hand's parts drop),
a passive and your starting kit. The movement set is the same for everyone.
- **Guardian**: shield. Stalwart: +25 max health, and you can dash backward. Starts with a Mace + Ash Shaft, Oak Board face, Leather armor.
- **Grappler**: grapple. Light-footed: dash recharges 25% faster, +6% move speed. Starts with a Sickle +
  Bone Shaft, Claw Hook, Hemp Rope.
- **Arcanist**: staff. Siphon: every kill (weapon or spell) restores a spell charge. Starts with a Spear + Long Shaft, Ashwood Staff,
  Firebolt scroll.

In the sandbox (F1) you can switch class; it restarts the sandbox with that class's kit.

## Staffs (Arcanist)
Click **right mouse** to cast the selected scroll; **mouse wheel** switches scrolls. A staff is a **staff**
(required) + **scrolls** + **gem**:
- **Staff** sets charges, recharge time, spell power and scroll slots. Slots come from the staff plus its
  rarity (Rare +1, Legendary +2, max 3): Ashwood (3 charges, balanced; 1/1/2/2/3 slots from Common to
  Legendary), Crystal (2 charges, +30% power; 1/1/1/1/2), Bone (4 charges, slower, weaker; 2/2/3/3/3),
  Storm Rod (3 charges, fast recharge, weaker; 1/1/2/2/3). Locked slots are dimmed in the inventory, and
  you can drag scrolls between slots.
- **Arcane Bolt** is the staff's own spell (70% weapon damage, no extras). It's always on the wheel, after your
  scrolls, so a staff works with no scrolls at all.
- **Scrolls** are the spells (+10% damage per rarity step): Firebolt (bursting, burning bolt), Frost
  Shards (fan of 3, chills), Chain Spark (lightning that leaps to 3 more), Stone Spike (delayed eruption,
  area stagger), Blink (7 m teleport), Ward (barrier soaking 30% of max health for 5 s).
- **Gem** (off-hand gem slot) works on spell hits: Ruby burns, Sapphire chills, Emerald heals, Topaz
  staggers, Amethyst lets spells crit, Opal refunds an extra charge on spell kills (on top of Siphon).

Spells are a supplement, not a replacement: sustained spell damage is roughly a quarter of what your weapon
does. Charges refill one at a time (thin bar under your health); the label beside it shows the selected
spell. A scroll in a slot your staff hasn't opened does nothing until you find a better staff.

## Every part pulls its weight
Each off-hand has a core part that works alone (shield face, grapple hook, staff), and every other part
always improves on its empty slot, even when Rusted. The weapon needs both a head and a shaft.

## Room archetypes
Rooms have no walls standing in the middle; their structure comes from these layouts. Inside corners are rounded
into coves, wall corners that jut into a room get a round pilaster, most lone pillars are round, and the corners
of raised tiers and pits are rounded too. Some rooms get buttresses jutting from the walls to wall-jump off, and some walls have alcoves cut back
into them (about half hold a few coins). Most rooms are built around movement (`scripts/World/room_layout.gd`). The start room, exit room and vault stay
as they are; about one room in five stays flat. The rest are one of:
Enemies that walk stop at ledges and pit edges (they take the ramps); a hard enough hit can still knock them over.
Crystal Wisps sometimes drift out over a pit or chasm and hover there, so you have to jump (or grapple, or cast) to
reach them.
- **Column Forest**: columns of mixed heights scattered over open floor. Short ones you can hop onto, tall ones to
  wall-jump off; a chain of stepping columns climbs to a tall top with loot on it.
- **Sunken Arena**: a broad rectangular pit ringed by a walkway, with several ramps or stairs down and pillars in
  the pit to hop across.
- **Central Abyss**: a bottomless, fog-filled chasm with a walkway round it, bridges across (on deeper floors one is
  broken: jump the gap) and islands to hop to. Falling in costs 15% of your max health (shields and Ward can't stop
  it) and puts you back where you last stood. Enemies that fall in are gone.
- **Pillar Gauntlet**: a run of pillars down a long room, low and high in turn (hop along the tops), tall ones
  staggered either side.
- **Asymmetric Pillar Chamber**: irregular 1x1, 2x1 and 2x2 columns of mixed heights.
- **Overlapping Platforms**: chains of 2x2 blocks stepping up 1.5 m at a time, one cell of air apart.
- **Descending Pit Complex**: pits nested inside pits, each 1.5 m deeper, with a pillar in the deepest.
- **Ramp Playground**: broad raised decks with wide ramps up from several sides.
- **Floating Islands** (floor 2+): a chasm filling most of the room, islands to hop across, a walkway round it.
- **Broken Bridge Hall** (floor 2+): a chasm splits the room; one bridge hugs a wall, another is broken (jump it).
- **Wall-Run Corridor**: a long narrow room with tall buttresses jutting from each wall in turn.
- **Spiral Ascent**: stairs winding up three sides of a big central pillar to a landing 3 m up; hop onto the
  pillar's top for loot.
- **Mezzanine Crossing**: a walkway 3 m up along the room, open floor underneath, stairs at one or both ends.
- **Grand Atrium** (great rooms only): balconies 3 m up along both long sides, and an upper tier 6 m up
  (landings at each end joined by a bridge down the middle) reached by two long flights from the floor.
- **Vertical Shaft** (floor 2+, half of floors): a medium room with one way in and one way out; the room past it
  sits 18 m higher (24 m from floor 4, 30 m from floor 7). The bottom is a bottomless abyss with just a ledge at
  the way in; the way up is a spiral of floating platforms round the walls, a hop apart (1.4 m at most, one cell
  of air), ending at the high doorway. Falling voids you out back onto the last platform. Torch rows light it,
  and a shard floats over every other platform. Sandbox: F1 > World > Big room test > Vertical Shaft.
- **Great rooms:** from floor 2 the generator places one big room (two from floor 6), 22-26 cells a side, before
  the others. It's never the start, exit or vault, and gets a big archetype (`GREAT_WEIGHTS` in `dungeon.gd`).
  Every great room has a **shard trail** along its high ground (each shard a hop from the last), a **high cache**
  (a chest on the top pillar, or on a crow's nest you mantle onto from the highest walkway) and an **ambush**:
  walk in and 3+ enemies drop in around you (one more every 2 floors, up to 8) (they count for the full clear, par grows to match, and beating
  them spills coins and shards). Half of them also get **launch vents**: glowing floor vents near the high
  ground that throw you up past it (and refresh your air jumps and dashes).
- **Multi-Level Courtyard**: balconies along two sides joined by a bridge over the open courtyard.
  Deck edges are open (drop off anywhere) with a low rail on about half the runs; wisps like to start up top,
  and melee enemies leap up wherever nothing is overhead.
- **Split-Level Hall**: the room cut into 2-3 bands that step up or down (1.5 m; deeper floors also 2.5 m).
- **Terraced Cavern**: uneven terraces at several heights, joined by ramps and stairs. Sunken areas only appear as
  broad pits (at least 16 cells, 6 m across), never as little holes.

Every floor you fight on connects to the doorways on foot (so enemies can follow you), and big raised or sunken
areas get two ways on where they fit. Jump-only tops ("perches") never have enemies or props. Deeper floors
get taller tiers, deeper pits and taller columns. In the sandbox (F1) you can pick which room type the test rooms are built as.

## Grapples (Grappler)
Click **right mouse** to fire at what you're looking at (enemies get a little aim assist). A grapple is a
**hook** (required) + optional **chain**, **glove** and **gem**:
- **Hook**: every hook zips you to walls. What it does to an enemy:
  **Claw Hook** yanks it to you and staggers it (too heavy? it pulls you to them instead),
  **Harpoon** zips you to it and strikes on arrival (110% weapon damage, can crit),
  **Snare Hook** pins it for 2 s and it takes 20% more damage,
  **Grapnel** (on walls, rings and enemies alike) reels 25% faster and every hook refunds your air dash and wall jumps.
- **Chain**: range and reel speed (+8% reel per rarity step). No chain = a short 11 m line that reels slowly; any chain is better. Hemp Rope (short, quick), Iron Chain,
  Long Chain (30 m), Spring Coil (you keep much more speed when the reel ends). The reel takes a brief beat
  to bite, then winds up.
- **Glove**: cooldown and charges, plus a special. Leather Glove (quick reload), Twin-Reel Gauntlet (2 charges),
  Climber's Grip (hang on the wall for 1.5 s where you land, wall jumps and air dash refreshed),
  Brawler's Fist (shockwave when you arrive).
- **Gem** (off-hand gem slot): Ruby burns hooked enemies, Sapphire chills, Emerald heals, Topaz staggers
  longer, Amethyst makes your next hit crit, Opal refunds a charge on kills.

Press **jump** while reeling to let go early and keep your momentum. Reeling resets your fall speed, so a
hook on the way down also saves you from fall damage. The thin bar under your health shows charges.

## Shields (Guardian)
Hold **right mouse** to raise your shield. A shield is a **face** (required) + optional **rim**, **emblem**
and **gem**:
- **Face** sets how much of a blocked hit still gets through, and how much blocking slows you:
  Hide Buckler (light, lets more through), Oak Board, Iron Kite (stops nearly everything, heavy),
  Crystal Pane (slightly wider perfect-block window).
- **Rim** sets the **guard** meter (thin bar under your health), how fast it refills and how wide an arc you
  cover: Bronze (refills fast), Iron (deep), Spiked (cuts melee attackers you block), Broad (wide arc).
  No rim = a small, plain guard (any rim, even Rusted, is better).
- **Emblem** is the special move: **Ram** (attack while blocking to shove forward, knock back and stagger),
  **Duelist** (much wider perfect-block window; a perfect block stuns the attacker and your next hit on them
  is a big crit), **Mirror** (blocked projectiles fly back at the shooter, harder on a perfect block),
  **Tower** (half guard cost, wider arc, less slowdown).
- **Gem** (any gem, in the shield's own gem slot) works on blocks instead of hits: Ruby burns, Sapphire
  chills, Emerald heals on a perfect block, Topaz staggers longer, Amethyst widens the perfect window, Opal
  refills guard on kills.

Every blocked hit drains guard; it refills shortly after. If it runs out your guard **breaks**: the rest of
that hit comes through and you can't block for a moment. Raise the shield just before a hit (within ~0.18 s)
for a **perfect block**: no damage, no guard cost, and melee attackers stagger. Shield parts drop like
any other part.

## Weapon combos (every head, first draft)
Each weapon has a combo chain and special steps (dash, slide, air, and air looking down). The chain
moves on with an input **on the beat**: click just as the blade hits or in the moment right after
(up to 0.35 s): the crosshair ring lands on the hit and glows while a click still counts. Or move
any time from the hit through the follow-through and a moment after (a faint opal outline shows while that still
counts). On the beat, either **click** for the next swing, or **dash, jump or slide** to prime
that move's special: the ring stays lit in opal for 0.9 s, shrinking as time runs out, and your next click fires
it (counted as timed). No click in time and the combo ends. Specials surge you a few metres where you're looking as they swing (the way back in after moving
out), and they can be
the finisher (+10% finisher damage per different special in the chain). Timed steps hit harder and
their trail glows warm; early or late clicks start the combo over, but only after the swing fully recovers, and that swing doesn't hold the enemy (so spam-clicking is slow and leaves you open); holding the button does the same, and moving off the beat
ends it. Attacking while dashing, sliding or airborne starts a combo with the special version.
Air swings hold you up briefly (air combos). Only timed special steps give stamina back.

Combo hits hold the enemy they land on: it can't start an attack until just after your next beat.
Each hit spends its poise (light enemies take about a full combo, heavy ones one hit); out of poise
it breaks free and strikes straight back. That's its turn. Each attack has its own answer: dash out of a slam
or charge, jump a stomp's shockwave or a rolling shell, dash or slide under a dive or a snare vine.
Do the right move just before it lands (or perfect-block it) and you avoid it and get a
**COUNTER**: your next click is a timed special that carries on your streak. The wrong move
doesn't help, and a dash's brief invulnerability only covers attacks you can dash out of.
- **Hatchet:** Cleave (diagonal chop down), Riser (rising backhand), Splitter (overhead chop down the
  centre). Dash: Running Cut (flat chop at chest height). Slide: Hock Chop at the legs (staggers). Air:
  Felling, one heavy chop. **Hold attack to charge any step**: the weapon draws back and the ring closes
  in opal; let go when it's full for double damage that cleaves through to the enemy behind and staggers.
  Let go on time and the combo carries on; early or late and it still hits, but the combo ends. You walk
  slowly while charging, a hit cancels it, and a dash, jump or slide backs out of it.
- **Mace:** Smash (small shockwave in front), Haymaker, Earthshaker finisher (shockwave ring all round
  you). Dash: Battering Ram (head-first, big stagger). Slide: Uppercut that knocks enemies up. Air:
  Meteor Drop with a bigger shockwave.
- **Sickle:** four fast slashes, then a reaping spin that pulls enemies in. Dash: wide crescent (slows).
  Slide: hamstring (slows). Air: two-turn cyclone.
- **Spear:** thrusts that pierce a line, then a wide shaft sweep. Dash: long lunge. Slide: pole vault
  (launches you up and forward). Air: thrust. Down: pogo thrust (bounces you, gives an air dash back).
- **War Pick:** narrow spikes that crit on head hits and break enemy shields, then a hook that drags
  enemies to you. Dash: strike that leaves enemies exposed. Slide: tripping hook. Air: spike. Down: pogo spike.
All of it is data in `scripts/Player/weapon_movesets.gd` (timings, damage, shapes, poses, effects);
`scripts/Player/melee_combo.gd` plays it.
- **Swept hits:** the blade travels a path across your view, frame by frame, so enemies are hit in the
  order it reaches them. Extra targets in one swing take 85%, then 70%.
- **Hit-stop:** on contact the axe and the enemy freeze for ~0.065 s (0.12 s on the overhead, longer on
  crits) while the rest of the world keeps moving. The axe trembles and the enemy shakes, then its
  knockback (sideways on side swings) kicks in.
- **Forgiving walls:** a swing that would hit a close wall switches to a shape that fits (a wall on your
  right turns the forehand into a backhand, a corridor into an overhead). Only close walls stop a swing,
  floors and ceilings never do, and an enemy in the way always takes the hit first. A stop is a short
  glance (sparks, recoil) that resets the combo.
- **Blood:** droplets are simulated in the world but drawn on the full-resolution overlay, so they stay
  smooth. They fly along the swing and splat on the floor. `Enemy.blood_color` sets the colour per enemy.
- **Sound:** whooshes that travel with the blade (stereo), wet flesh hits (heavier on the overhead), a crit
  sting, steel-on-stone clangs for glances and shields, and a patter of blood landing. See "Sound" below.
- **Testing:** `tests/combat_harness.tscn` boots the sandbox and swings at a dummy (scenarios: open,
  crowd, wall_close, wall_behind, wall_side, chain_slow, maul). Add `--write-movie /tmp/f/f.png` to
  record every frame.

## 3D weapons (hatchet first)

Every weapon head (hatchet, war pick, maul, spear, sickle) is now a low-poly 3D model instead of a sprite. It's drawn by its own camera
in its own little world (`scripts/Player/weapon_3d.gd`), layered under the HUD, so it still
can't clip into walls. The old 2D rig still works out every pose (idle, bob, combos, flask,
meteor); the model follows it and adds depth: swings tip the head away into the scene and
wind-ups pull it back. Hatchet combo arcs are drawn 1.25x bigger (`ARC_EXAGGERATE` in
`viewmodel.gd`).

Shaft pools (`POOL` in `weapon_3d.gd`): short (hatchet, war pick) on the ash haft; long (maul,
spear) on the maul's pole; the sickle on its own wrapped grip. A haft type gets its own look
by adding `haft_<pool>_<type>.glb` (e.g. `haft_long_iron.glb`); until then the pool's shaft is
tinted or stretched. Iron and crystal shafts exist for the short and long pools
(`tools/weapon_models/heads/haft_build.py`, designed rather than traced). The four newer heads and the two new shafts are built by
`tools/weapon_models/heads/heads_build.py` from `heads.json`.

Models are modular: a head (`head_<type>.glb`, origin where it meets the haft, markers
`gem_socket`, `blade_a`, `blade_b`) fits any haft (`haft_<type>.glb`, origin at `head_socket`,
marker `grip`). Until the other hafts have models, the ash haft stands in, tinted (bone,
iron, crystal) or stretched (long). Keep those origins and markers where they are and
anything else about a model can change freely.

To rebuild: `tools/weapon_models/` has the reference art, outline points (`parts.json`) and
Blender scripts. `pip install bpy`, then from that folder run `python3 tex.py`,
`python3 build.py -- out` and copy `out/*.glb` to `assets/models/weapons/`.
`python3 render.py -- 24` renders a turnaround. Hand-editing in Blender is fine too, but pick
one per part, since re-running the script overwrites hand edits.

## Sound
All sound effects and ambience come from the **Opal Mirror Sound Forge** (a browser tool; see the
project's sound-forge doc). To update them, export the library from the Forge and unzip it over
`audio/`: files land at `audio/sfx/<category>/<name>.wav` and replace the old ones in place. The
seven ambience loops are stored as OGG (convert the Forge's WAVs with
`ffmpeg -i x.wav -c:a libvorbis -q:a 4 x.ogg`), one per floor theme plus a generic drone.
`audio/opal_mirror_sounds.json` lists every sound and when it plays.

`Sfx` (autoload, `scripts/Audio/sfx.gd`) plays everything: `Sfx.play(name)` for the player's own sounds,
`Sfx.play_at(name, position)` for sounds out in the dungeon, `Sfx.play_ambience(theme_id)` for the
floor's loop (it crossfades). Its `SOUNDS` table maps each game sound to its files and sets the mix;
blade hits pick crystal, stone or flesh by enemy, and every menu button gets hover/press sounds
automatically. Buses: SFX (subtle dungeon reverb, so files are dry) and Ambience; Settings has
Volume and Ambience sliders. Two sounds the Forge doesn't have yet (wall slam, blood spatter) are
built by `tools/sfx_synth.py` into `assets/audio/sfx`.

## The loop
Every floor is a new random dungeon. The exit is the **Opal Mirror**, and it stays dormant until you've
slain every enemy on the floor (the HUD shows `mirror 5 left`). Once it wakes, stand in it and press **E** to
descend. Floors get bigger and nastier. Die and you start over; your best floor and level are saved.

**Room outlines:** rooms lose the square stair-steps: the outer cell of each step is shaved off and every outer
corner gets one diagonal wall (`gen.chamfer`, built in `TallRoom`). Built themes (sandstone, frost, crypt) keep the
clean angles; cave themes (amethyst, grotto, ember) also get rough walls that bulge into the room (`CAVE_THEMES`;
collision stays flat). New room shapes: **octagon** (often with a bay out of one side) and **wedge** (a rectangle
with one corner sliced off: a long diagonal wall). Great rooms are octagons half the time. Three quarters of standard rooms also
get one or two variations: a corner sliced off diagonally, or a notch (sometimes with sloped sides) bitten into a
side (`_vary` in `dungeon_generator.gd`). Every generated face is wound clockwise as seen from the front
(`TallRoom._tri`, `PropMesh._face`): the materials draw both sides and flip the normal on back faces, so a face
wound the wrong way was lit as if it faced into the rock. Curved pieces (round pillars, coves, rounded corners) use
smooth per-vertex normals.

**Corridors are flat:** height changes happen at raised doorways in rooms. A corridor only climbs (stairs) into the
vault or where a raised doorway won't fit, and then it gets one high flat ceiling over the whole climb.

**Rooms at different heights:** every room sits at its own base height (1.5 m steps). A floor spans 3 m on
floor 1, 4.5 m on floors 2-3, 6 m on 4-5, 9 m on 6-7 and 12 m deeper (`height_span()` in `dungeon.gd`).
Corridors either climb with stairs on a straight stretch, or stay at the higher room's height and come out at a
raised doorway in the lower room: a landing with stairs down, or (about 30%) step blocks you mantle up.
Corridors are generated geometry (`corridor_builder.gd`); ceilings sit outside the nav region so the navmesh
bakes every height.

**Full clear:** kill *every* enemy (Splitting minions included) and a chest appears beside the mirror. Its tier
depends on your time against the floor's **par**. The framed bar at the top shows floor, mirror kills and time vs par, with a
par track underneath (gold, silver, bronze zones). The clock runs from spawn and
stops in any menu (not the big map). Par = 15 s + 5.5 s per enemy + 4 s per room, shrinking 4% per floor down to 65% (`PAR_*` in `dungeon.gd`).
Every full clear is appended to `user://clear_times.csv` (floor, time, par, tier...) for tuning.
Opening the **vault** chest before the clear adds 25 s + 2.5 s per floor (max 45 s) to both chest deadlines
(`VAULT_BONUS_*`), so a quick vault never costs you the gold chest.

| Tier | Time | Chest |
|---|---|---|
| Gold | at or under par | 2 parts (Rare or better), lots of XP and coins |
| Silver | up to 1.6x par | 1 part (Uncommon or better), some XP and coins |
| Bronze | any slower full clear | coins and a little XP |

Enemies hit 30% harder than before (`ENEMY_DAMAGE_BASE`), and potions drop about half as often.

**XP and levels:** shards are experience (the bar at the bottom of the screen). Each level needs a little
more (30, 50, 70...) and gives +4 max health, +2% damage and a **skill point**. Press **R** for the skill
tree. It grows out from the centre (your level) into three paths: Might, Vitality and Agility. Each
path has a trunk node, then splits into two arms of two stat nodes ending in a **capstone ability**
(the star nodes). A node needs the one before it; 21 nodes in all, so a run can't take everything.

| Path | Arm | Capstone |
|---|---|---|
| Might | Brute | **Meteor Strike**: attack in midair while looking down to slam; hits harder the higher you started, no fall damage |
| Might | Tempo | **Momentum Edge**: up to +40% damage the faster you're moving (full at dash speed) |
| Vitality | Blood | **Last Stand**: once per floor a killing blow leaves you at 1 health, then heal 30% over 3 s |
| Vitality | Grace | **Close Call**: an attack that hits you mid-dash heals 5 and gives the dash back |
| Agility | Wind | **Double Dash**: two dash charges, and two dashes in the air |
| Agility | Sky | **Air Jump**: one more jump in midair; it comes back on landing or on hitting an enemy |

The sandbox Player tab has +1 / +5 levels for testing the tree.

**Coins and merchants:** coins drop from chests, some kills (elites always), some breakables, and salvaging
parts. A **merchant** sets up shop every 2-3 floors (never floor 1; 45% chance on the second floor without
one, always on the third); walk up and press **E** to buy parts, potions or a reforge. Their
stock stays sold. Item bonuses "Coin find" and "XP gain" boost the coins and XP you pick up. Nothing tells you a
merchant is on the floor: you come across them.

**Modular weapons:** a weapon is a **head** + **haft** + optional **gem**:
- **Heads** set damage, reach, arc and the swing animation: Hatchet (chop), Mace (slow overhead slam),
  Sickle (fast wide sweep), War Pick (high crit), Spear (long thrust).
- **Shafts** (called `haft` in code) tweak it: Ash (balanced), Bone (faster), Iron (harder hits), Crystal (crit), Long (reach).
- **Gems** add on-hit effects: Opal (heal on kill), Ruby (burn), Sapphire (slow), Emerald (lifesteal),
  Amethyst (crit damage), Topaz (stagger).
- Parts come in Common / Uncommon / Rare / Epic / Legendary. Higher rarity means bigger numbers and 1-3 random bonuses.
- Your starting kit is **Rusted**, a rarity below Common that never drops (85% of Common strength, a reddish
  tint). A Rusted part can't go in the bag: equipping anything over it makes it crumble to nothing, and
  salvaging it gives no coins.
- The weapon on screen is drawn from whichever parts you have equipped, so it can't clip into walls.

**Flasks:** your healing lives in a **flask** (its own gear slot; everyone starts with a Rusted Healer's
Flask). Q raises it, click drinks: drinking takes a moment and slows you right down (no dashing), so it's
something to do in a gap, not mid-swing. Getting hit mid-swig interrupts it (no heal, dose kept). It lowers itself after a dose; Q puts it away
early (nothing used).
Healing doses you find or buy fill it up to its capacity.
- **Healer's Flask**: 3 doses, 40% heal at once, 0.9 s to drink.
- **Troll Draught**: 2 doses, 65% healed over 6 s, 0.7 s.
- **Quicksilver Vial**: 3 small doses (28%), 0.45 s, and you barely slow.
- **Deep Flagon**: 5 doses of 30%, but a long 1.25 s swig and you crawl.
Rarity heals more and drinks faster; Epic and Legendary flasks hold one more dose.

**Loot:** enemies sometimes drop parts (marked by a light beam in the rarity's color), elites always drop
one, and each floor has a **vault** (see below) plus, from floor 2, an ordinary chest. Potions go in your flask (max 3). Salvage parts you don't want for coins.

**The vault:** each floor's treasure room is a tall shaft with a jump puzzle spiralling up its walls to a
chest at the top (3 parts, luckier rolls). Every hop is close to a full running jump: about 78% of max on floor 1,
~93% deep down, plus some mantle-the-edge steps. From floor 2 some gaps need a dash or an air dash. It gets
taller too (6 m on floor 1, 17-19 m deep in the run). The gate is a **wall-jump shaft**: two glowing plates with
the next ledge 4.4 m+ up. Each wall jump in a row lifts you less than the last, so the base 2 don't get you there; the Wall runner enhancement (Climber's
boots, or a lucky roll on other boots or rare armor) does. Floor 2 sometimes has a shaft, floor 3+ always, and two
from floor 7. Failing hurts: hitting the ground faster than ~9 m/s (about a 4 m drop) costs health, more the faster
you land, up to 60% (armor doesn't help; a wall slide, air dash or double jump on the way down slows you), and from floor 3 some ledges (red glow underneath) crumble a moment after you land, then rebuild.
**Grappler vaults** are different: the vault's stone (walls, ceiling, ledges) is hook-proof, and only glowing
**hook rings** catch the grapple, from up to 7 m away. Some hops are ring hops: a ledge 3-4 m up with a ring to
zip through (rings sling you on past them). The gate is a **ring chain**: two rings stacked so the upper one
is out of reach from the ledge. You need a second charge (Twin-Reel Gauntlet) or a very fast reload to chain
them. Reeling never leaves you with much upward speed, so you can't rocket up walls.
In the sandbox, the north room is a vault: pick its floor in the F1 panel.

**Elites:** at least one per floor, more as you go deeper. Any enemy can roll random traits, such as Swift, Bulwark,
Volatile (explodes on death), Splitting (splits in two), Vampiric, Frenzied, or Shielded (blocks the first 4 hits).
Each trait shows on the body (a Shielded one wears a glass shell that cracks with every blocked hit) and in its name
above the head. Statuses show on the body too, with a count over the head from two stacks up.

**Enemies:** each has three attacks. Every attack is telegraphed: the enemy glows red and its eyes and crystals flare during the wind-up.

| Enemy | Attack | How to beat it |
|---|---|---|
| **Opalbuster**: slate brute with opal-crystal shoulders | Overhead Slam (close) | Back off during the wind-up |
| | Shoulder Charge (mid range, aims until the last moment) | Sidestep. If it hits a wall it's **stunned** and takes extra damage |
| | Crystal Toss (lobs a crystal, leading your movement) | Change direction while it's in the air |
| **Geodeback** (floor 2+): giant tortoise with a geode shell | Quake Stomp (shockwave ring) | **Jump** over the ring |
| | Shell Spin (rolls at you, ricochets off walls, nearly immune while spinning) | Dodge until it stops; it's dizzy and takes extra damage right after |
| | Crystal Eruption (runes appear under you, then spikes burst up and launch you) | Keep moving when you see the runes |
| **Crystal Wisp**: floating ranged caster | Bolt | Strafe |
| | Prism Fan (five-bolt spread) | Get close, or find the gaps |
| | Seeker (slow homing orb that explodes) | Outrun it, or **swat it** with your hatchet |

**Visuals:** enemies are flat sprites that face you, but they use normal maps, so torches and your lantern light them like 3D objects as you move around. Emission maps make eyes and crystals glow in the dark, and each enemy casts a soft shadow on the floor. See `scripts/Visual/billboard_sprite.gd`.

**Leftover files you can delete** (they're harmless, just unused):
`scenes/enemies/wisp_bolt.tscn`, `scripts/Enemies/wisp_bolt.gd`, `scripts/Enemies/enemy_attack.gd`,
`scripts/Enemies/enemy_shoot.gd`, `assets/sprites/opalbuster_v2.png`,
and your original placeholder sheet `assets/opalbuster.png`.

## What changed from the prototype
**Bug fixes**
- Enemies dealt damage *every frame* while close (about 30 dps). Now they wind up, hit once, then cool down.
- Enemies floated while chasing because gravity was only applied while wandering.
- `MaxHealth` set in the Inspector was ignored (health was always 100).
- Dying closed the game. There's now a death screen with a retry button.
- `Attack` was a Node, which leaked a node on every hit. It's now a lightweight `RefCounted`.
- Removed the duplicate `health_component.gd`, `main.gd` (it called a function that didn't exist), and the old test level.

**Combat feel**
- The hatchet now hits everything in a cone in front of you within reach, and can't hit through walls.
  This replaces the tiny mesh hitbox, which missed a lot.
- Hit flash, knockback, and a short stun on enemies; screen shake when you land a hit or take one.
- Brief invulnerability after you get hit, and a red flash on screen.

**Pixel art import fix:** your sprite sheets were imported as compressed GPU textures with mipmaps,
which smears pixel art. They're now imported lossless with no mipmaps.

## Where things live
```
scenes/dungeon.tscn            main scene (generated level + player + HUD)
scenes/enemies/*.tscn          one scene per enemy; stats are in the Inspector
scenes/pickups, scenes/world   shard (XP), coin, potion, torch, exit portal
scripts/World/merchant.gd      the merchant who sets up on some floors
scripts/World/dungeon_generator.gd   room shapes + A* corridors (pure data)
scripts/World/level_theme.gd   the 6 floor themes (textures, light, fog, room-type weights)
scripts/World/level_dresser.gd room roles, props, torches, wall decor
scripts/World/prop.gd          one prop (collider, breakable, light); DEFS table
scripts/World/prop_mesh.gd     low-poly 3D props (columns, crystals, stalagmites, coffins...)
                               textured with the floor theme's own wall/floor pixels
scripts/Player/grapple_line.gd  the grapple's chain + hook in the world
scripts/World/jump_puzzle.gd   the vault's jump puzzle (hops sized from the player's jump physics)
scripts/World/tall_room.gd     every room's geometry: floors, cliffs, ramps, stairs, walls, ceiling
scripts/World/room_layout.gd   room archetypes (heightfield + ramps/stairs + perches) and the route checker
scripts/World/dungeon.gd       turns the layout into GridMap tiles, bakes navigation, spawns stuff
scripts/Enemies/enemy.gd       shared enemy base (physics, animation, shadow, hit/death, loot)
scripts/Enemies/enemy_*.gd     movement states: Wander, Chase, Kite
scripts/Enemies/abilities/     one script per attack (EnemyAbility subclasses)
scripts/Enemies/projectile.gd  bolts, lobbed crystals, homing/exploding seekers
scripts/World/shockwave.gd, eruption.gd   Geodeback attack effects
scripts/Visual/                billboard sprite with normal/emission maps, FX helpers, damage numbers
scripts/Items/item_db.gd       ALL item data: parts, rarities, random bonuses, stat formulas
scripts/Player/viewmodel.gd    on-screen weapon + shield: assembly from parts, swing / block / bash animations
scripts/Player/melee_combo.gd  weapon combos: steps, swept hits, hit-stop, forgiving wall stops
scripts/Visual/blood_spray.gd  hit blood and wall sparks, drawn crisp on the full-res overlay
scripts/UI/inventory_ui.gd     Tab inventory
scripts/World/part_drop.gd, chest.gd, volatile_blast.gd
scripts/Important/game.gd      autoload "Game": run stats, upgrades, difficulty, save file
scripts/UI/hud.gd              HUD + skill tree / shop / death / pause screens
assets/sprites, assets/ui      new art
assets/props, assets/themes    prop sprites; per-theme wall/floor atlases
```

### Easy things to tweak
- **Enemy stats:** open an enemy scene, select the root node, and edit the Stats group in the Inspector.
- **Attacks:** each attack is a node under the enemy's StateMachine. Select one to tune its range,
  cooldown, weight (how often it's picked), wind-up and damage multiplier. Delete a node to remove that attack.
- **Difficulty curve:** `enemy_health_mult()` / `enemy_damage_mult()` in `game.gd`, and the
  `count` line in `dungeon.gd → _spawn_enemies()`.
- **Which enemies appear when:** `dungeon.gd → _pick_enemy_type()`.
- **Full-clear chest:** `_full_clear()` and the `PAR_*` constants in `dungeon.gd`; rewards in `chest.gd` (`_open_clear_chest`).
- **Weapons and loot:** everything lives in the tables at the top of `item_db.gd`. To add a head, add an entry,
  draw `assets/weapons/head_<id>.png` (pointing up) plus a 20x20 icon, and give it attach/socket points in
  `viewmodel.gd → HEAD_META`. Swing poses are the `SWINGS` table in the same file.
- **Merchant prices / stock:** `roll_shop()` in `game.gd`; how often they appear: `roll_shop_floor()`.
- **Levels / skill tree:** `xp_need()`, `add_xp()`, `SKILL_TREE` and `take_skill()` in `game.gd`; the tree is drawn by `scripts/UI/skill_tree_view.gd`; capstones live in Player.gd ("skill-tree capstones") plus HealthComponent's `dodge_hook` / `death_hook`.
- **Mirror requirement / elite chance:** `MIRROR_REQUIREMENT` and `elite_chance()` in `game.gd`.
- **Reproduce a layout:** set `debug_seed` on the Dungeon node to any number.
- **Floor themes:** edit `THEMES` in `level_theme.gd` (colours, fog, which room types are common).
- **Room contents:** each role's recipe is in `level_dresser.gd → _dress_room()`. Breakable loot odds
  are in `prop.gd → _drop_loot()`.
- **Add an enemy:** duplicate `opalbuster.tscn`, swap the three textures on its Sprite node
  (color, `_n` normal map, `_e` glow map), set `hframes` and the `anims` dictionary
  (`name: [first_frame, last_frame, fps, loop]`), then add it to `ENEMY_SCENES` and `_pick_enemy_type()` in `dungeon.gd`.

## New level generator (prototype, sandbox only)
The sandbox now opens on a floor from the new generator (F1 > World: 4/6/7 rooms, or Old test hub). A whole floor with no grid (`scripts/World/Ruin/`). `RuinGraph` places 4-7 spaces
anywhere (any angle, gentle height differences), links them through a no-crossing graph with loops (half the rooms
or more have two ways in; long links get a small chamber halfway) and curves a hallway between each pair of
doorways. `RuinBuilder` builds it all as meshes: naves (clustered piers, pointed arcades, ribbed vaults, a caved-in
bay or two), rotundas (domed, open oculus, statue plinth), caverns where rock has swallowed the ruins (columns
standing and fallen, a buried arch, boulders) and hallways that climb with stairs. Broken ceilings let cold light
fall through. FPS readout bottom-left. Design and the plan ahead: the project doc "level-generator".

## Level generation notes
Your tile kit has four pieces: `floor`, `wall` (one wall), `corner-out` (two adjacent walls), and
`corner-in` (a ceiling bevel). None of them has walls on two *opposite* sides. So rooms are drawn on a
grid of 2x2 blocks and corridors are carved with a 2x2 (or 3x3) brush: a floor made only of 2x2
squares can never need opposite walls, so every cell maps to a real piece.

Room shapes: rectangle, oval, cross, L, pillared hall, ring atrium (solid core), cavern blob.
Corridors are A*-routed: they wind a little, reuse existing floor, avoid turning, and never cut
through pillars. Each floor picks one of 6 themes (Sandstone, Amethyst, Grotto, Ember, Frost, Crypt),
never the same twice in a row. Every room gets a role (storeroom, crystal garden, ossuary, fungal,
ruins, shrine, plain) that decides its props; every role has some breakables, and barrels/crates/urns
get a themed look per floor (frost caps, moss, ember cracks, crystal veins, cobwebs). Corridor paths and room centres are kept clear. Breakables smash when you hit them, or slide or dash into them.

## First-run checklist (this was written without running Godot, so please check)
1. Floors and walls line up (no walls facing the wrong way).
2. Enemies walk around walls toward you. If they walk straight into walls, navigation didn't bake.
   Check the Output panel for warnings.
3. Swinging hits enemies in front of you, and enemies flash and get knocked back.
4. The portal leads to Floor 2 (full clear first for a chest). (Shards fill the XP bar; R opens the skill tree.)
5. Dying shows the death screen, and R restarts.

If something errors, copy the red text from the Output/Debugger panel and send it to me.
