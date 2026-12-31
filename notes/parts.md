# Parts: what you find is what changes your run

Built Dec 30 2026. Drayton: "we are honestly starting to get some bloat ... the original idea of the game is that we would have modular weapons and gear that would allow players to build into the isaac-like synergies ... rather than reflections and status nodes on a skill tree we just incorporate all of them into various differing handles, heads, gems, and any other additional modular options." Proposal: Claude Doc "Opal Mirror: everything is a part", https://claude.ai/artifact/RBr8Jp3i4pxKhh1QzEMfUW.

## Rules
- A part is fixed (Drayton, same day: "parts to be designed so that they always have the same effect in any run, that way players can get to know them"). `scripts/Items/part_fx.gd` `PARTS`: id -> kind, base type, rarity; one effect each, and the part has the effect's name. So nothing rolls, rerolls or moves an effect: no bonus lines, no reforge at the merchant, no workbench.
- Rarity only says how strong the effect is ("we just make the stronger effect items rarer"). It multiplies nothing, and neither does the floor a part is found on. Common: plain parts, a base type's own numbers. `PLAIN` lists plain parts with a move of their own (off-hand, some boots) that are rarer than that. The ranking is Claude's first guess.
- Every effect is written for combining ("they should all be designed though with the isaac synergy system in mind"): as a maker or a changer of cuts (`reflections.md`), or on something everyone has (kills, milestones, counters, dashes, your gems' statuses), never for one other part.
- Each slot answers one question. Head: what does a swing do. Shaft: your rhythm and movement strikes. Pommel (new slot): kills and combos. Gem: how your status behaves. Armor: dodges, counters, close calls. Boots: moving. Off-hand: your class.
- Named boots have their effect instead of their base type's move, so a part does one thing. (`perks: ["none"]`.)
- Both gems work on weapon hits, and two gems of different statuses make their Fusion (`PartFX.fusions`, texts in `SkillTree.FUSIONS`); all 15 pairs have one. The off-hand gem also still does its off-hand effect.
- A part you've had this run doesn't turn up again (`Game.had`), and one chest or merchant never offers the same part twice (`PartFX.offered`; Drayton, Dec 30 2026, saw repeats in a chest), so drops are fewer: 4% from an enemy, 40% from an elite (`DROP`, `ELITE_DROP`; they were 12% and always).
- Cursed parts are fixed too: each boon has one base type and one price (`CURSED`).
- Rarity by floor: `ODDS`; a Legendary has a 1% chance on floor 1. An opal gold chest still holds a sure Legendary.

## The skill tree is off, not gone
Drayton: "we can do away with the tree for now and maybe reincorporate it later". `Game.tree_rules` (off) is the one switch: on, the tree, XP, levels, rolled bonus lines, reforge and workbench are all back. Tests of those set it. With it off:
- What is worn fills `Game.perks` and `stats.props`, so every skill's code runs as it did when learned.
- You grow by the same amount at each mirror (`Game.mirror_gain`: +22 max health, x1.24 damage), sized with `tools/qa/build_curve.gd` (`QA_TREE=1` gives the old way): even with the old curve to floor 5, about 30% less damage on floor 6. Change it there, not on parts.
- XP shards placed on floors are coins, enemies drop none, and chests offer parts or a draught. A clear chest has at least 3 parts. The number on the health glass is the floor. The skills key opens the inventory.
- The last chest's symbol, which drew your skill path, only has its start.
- New effects made for this: Great Weight, Updraft, Crescendo, Reprisal (`NEW`).

## Refrain and Still Life (built Dec 30 2026)
The two Legendaries of the shafts and weapon heads, which had none. Drayton turned down "Restless" (every timed strike becomes a movement strike): "if i wanted my timed strikes to be movement strikes i'd just do that for free. seems like removing my timed strikes and a limitation if anything". So a Legendary adds to what you do and never takes a choice away. Refrain replaced it ("yeah way cooler"). All numbers are Claude's first guesses, in `reflections.gd`.
- Refrain (`_repeat`, `_copy`): after a movement strike, the next 3 timed strikes each throw a copy, 0.1 s later, at 60% of what that movement strike was worth. A dash strike's copy goes 2 m past your reach, a jump strike's stands upright, a slide strike's runs along the ground. The movement strike needn't land. A timed movement strike throws the last one's copy, then becomes what is copied. It is a maker: Loosed Edge and Full Moon shape the copies.
- Still Life (`_hang`, `cut.gd` `_stay`): a changer, so every cut hangs for 3 s where it ends, and a strike hangs at 80% of your reach and cuts 0.6 m before and behind itself (at 65% and paper-thin it dealt nothing to enemies that stood still). A hanging cut deals 30% of the strike, to one enemy at most once a second; whoever the strike hit has that second to leave. 8 at most, the oldest goes. Drawn as its edge alone, thin and faint, so wind-ups behind it show.
- Dealt over 12 strikes among 4 enemies that stand still, against no parts (`reflections_test.gd`, REFL_PART=new): Refrain about 1.7 times, Still Life 2.9 (it cuts several at once), both 2.9. In that file "Loosed Edge, timed" and "a row goes down one after another" fail now and then, without these parts too: the test's enemies get pushed about.
- Looks: Refrain, a crystal shaft with three glass crescents turning round it, teal, gold and violet for dash, jump and slide, that light up in turn (`shaders/parts/refrain.gdshader` turns them; a mesh of their own, so no black line). Still Life, an iron sickle on a stopped clock, with the places it has just been hanging behind it as dusk-coloured glass; they close and fan out again.

## Looks
Drayton, same day: "i'd like the parts to have visuals that represent the effect in some way and the higher rarity ones should look cooler and cooler." A part's own model is `assets/models/parts/<id>.glb`, its picture `assets/ui/items/part_<id>.png`; without one it wears its base type's. `scripts/Visual/part_model.gd` says how a file is laid out (an `idle` animation loops, `fx_<name>` materials get `shaders/parts/<name>.gdshader`). The ladder (Claude's): Uncommon a changed shape; Rare a new material or colour; Epic a new silhouette that glows or moves slowly; Legendary unmistakable, light and motion together. Held parts stay about the plain one's size, with no bright red glow (that is the kill glow's).

### Hangman's Rope (Dec 31 2026)
The off-hand's second Legendary chain: "Enemies you wrap are Exposed while tied, and 1 s more" (`classes.md`, "What parts add to a wrap"). A black two-strand rope with cold light between the strands, and a noose holding a ghost flame. Worn, the rope you throw and the coils round enemies are black and lit too (`GrappleLine.dress`).

### Armor and boots
Built Dec 30 2026 by `tools/weapon_models/parts/wear.py [id ...]` (all 16 in about 20 s; needs `bpy`), in the worn materials of `gear/kit.py`. The looks are Claude's; Drayton hasn't judged them yet. Afterwards make the pictures again: `PARTS=<id>,... tools/ui/item_pictures.gd`.
- Uncommon: Ghost Step (jerkin torn into tails that bleach away), Slipstream (quilting, capes and sashes streaming back), Steady Hands (two iron hands clasped on the belly), Grit (scoured plate with skid plates at the hips), Earthshaker (stone slab soles), Ground Skimmer (sled runners), Stomp (springs and an iron stamp).
- Rare: Reprisal (mail in iron briar, a gorget with six status stones), Double Dash (two pairs of fins and chevrons), Air Jump (feather wings), Perpetual Motion (flywheels), Blitz (swept blades, brass lightning).
- Epic: Razor's Edge (wings, skirt and collar of knives with lit edges), Wake (wraps streaming off a trail of light).
- Legendary: Last Stand (a breastplate burst open over a beating gold heart, shards floating, swords in its back), Phantom (black pointed boots in ghost fire, afterimages behind).
- Boots whose effect trails behind them (Double Dash, Blitz, Wake, Phantom) are modelled side-on (`pair(..., side=True)`), or the trail hides behind the boot.
- Shafts and pommels (Dec 30 2026, Claude's designs; built by `tools/weapon_models/parts/shafts.py` and `pommels.py`, no Blender). A shaft's own look sits between the hand and the head, since the fist covers the rest; the sickle has no room there, so its butt wears it and is hidden at rest. A shader material stays behind a plain one in its mesh if the piece should keep its black line (Blade Rush). Gold on thin rods is nearly plain (`GILT`): painted marks smear into wood grain there. Meteor Strike's first fire, six loose tongues, looked like an octopus: keep it one body with points torn out of it.
- The pommel shows on the whole weapon (Drayton, Dec 31 2026: "pommel doesn't seem to change the look of the weapon in the menu"): `Weapon3D.pommel_model` sits it on the measured end of whatever shaft it is, for the inventory (`WareModel.weapon`) and the hand (`assemble`). At rest the hand's is below the screen, so changing it doesn't put the weapon away. The plain pommels are modelled larger, for a shelf, and are shrunk to fit (`PLAIN_POMMEL`).

### Off-hand (13 parts, `tools/weapon_models/parts/offhand.py`)
- `python3 -W ignore tools/weapon_models/parts/offhand.py [id ...]` builds them (needs bpy, scipy, shapely, scikit-image). They borrow the plain parts' materials (`materials.glb`) and helpers from the gear builders.
- Shields: judge the back, as that is what the Guardian sees. So each one's idea also shows there: battlements over the top, ram heads round the rim, shards and light through the cracks, an iron hand holding it.
- Staffs glow through `fine_glow_*` materials, which take the selected spell's colour in the hand; `fx_` ones would not.
- Grand Finale's skull faces the bearer, so `item_pictures.gd` sees its back: its picture was made with the staff turned 180 degrees about its length. Making it again needs the same turn.

## Tests
`tools/qa/parts_test.gd` (every part builds and is on when worn, odds, Fusions, chests, the new effects); `parts_shot.gd` takes pictures of the inventory and a chest. F1 > Items lists every named and cursed part of a slot.
