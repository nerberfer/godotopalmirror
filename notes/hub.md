# The hub: the round hall between runs

- What it is (Drayton, Dec 24 2026: "when selecting one, i'd like the player to start in a hub that has a combo training dummy, and lots of other hublike features. they'd start runs, enter the sandbox, check logs, etc from the hub instead of the menu. then beating the final boss could take you back to the hub. the hub should be a good area to practice movement in as well"). Picking a save, winning, dying, leaving a run and leaving the sandbox all lead there (`Game.go_hub`, `Game.hub`). It is neither a run nor a floor: nothing is logged and no record is kept in it.
- Layout: from three block models (`/mnt/project-files/hub/`) he picked the round hall, with the course taken out of it: "i like the layout of the round hall but i also like the idea of the timed movement course being in a seperate parallel area which returns you to the hall on the other side". So the course is a gallery that bends round behind the hall, in by the right-hand door and back by the left one. A straight one beside the hall would be only 46 m, about 7 s.
- Code: `RuinHub` (`scripts/World/Ruin/ruin_hub.gd`) is the stone, built by RuinBuilder with Sandstone's pieces, always the same; `Hub` (`scripts/World/hub.gd`) is what you use; `HubStation` a thing with a name and an Interact; `Dungeon._ready_hub` puts them together. Lighter than a floor (ambient light x1.8, fog x0.45) so you see across it.
- Stations (Claude's choices, waiting on his review):
  - Opal mirror: begins a run as the class you hold.
  - Three weapon stands: Interact takes the class up at once, kit in hand, to try on the dummy (`Game.pick_class`, kept as `class` in the save). A card says what it does (`scripts/UI/class_card.gd`). This replaced the title screen's class picker.
  - Cracked mirror (`ExitPortal.cracked`, violet): the sandbox. Book: past runs.
  - Nine figures of the floor bosses, in the order you meet them: dark stone and "Not beaten yet" until this save has beaten one, then its own colours, a light, its name and the classes that did it (`Game.progress.bosses`).
  - Pause menu: Resume, Settings, Change Save, Quit, and the developer run row, bottom left.
  - The wall between the opal mirror and the cracked one is kept free for run modifiers (`progression.md`; not built).
- Course: running jumps, a slide under a fallen arch and a jump out of it, a pull-up, a gap with a wall to kick off (or a dash), a dash gap, a slide down a fallen slab into a jump. `RuinHub.ISLES` lists what you land on; gaps follow `reach_test` (running jumps up to 5.2 m, dash gaps 8.4 and 8.6 m, 6.6 m off the slab). The clock runs between the blue line and the gold one, the best is kept per class (`Game.progress.course`), a bot with each bare kit needs 13 to 14 s. A fall puts you back on the last stone and costs only the time.
- In the hall itself: a pier and three hanging platforms round the west side over the fight, and a fallen arch to slide under.
- Test: `tools/qa/hub_test.gd`.
