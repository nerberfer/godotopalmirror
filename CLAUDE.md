# Opal Mirror: notes for Claude

A first-person 3D pixel-art roguelite made in Godot. The game is in `opalmirror_v2/`; `opalmirror/` is the old version.

## People and workflow
- Drayton (`Drayton's-Branch`) and Noah (`Noahs-Branch`) each push only to their own branch. Claude's finished work goes straight onto the branch of the person who asked, with no extra development branch or pull request (Drayton, Dec 22 2026: old branches piled up and cost time and tokens to merge and delete).
- `playtest` is for shared testing. Claude merges a branch into it only when Drayton asks; it is usually a fast-forward from `Drayton's-Branch`. `main` gets an occasional checkpoint from `playtest`, also only on request.
- Before working, fetch and bring `Drayton's-Branch` up to date with `origin/playtest` if playtest has new commits (Noah's work).
- Drayton pulls with GitHub Desktop on Windows, at 2560x1440. To get playtest work, Noah merges `playtest` into his branch; a plain pull won't bring it.
- In-game Claude console (F2, `opalmirror_v2/CLAUDE_CONSOLE.md` has setup for each person, Noah included): its Commit & push (Dec 17 2026) commits changed project text files and the root CLAUDE.md and `notes/` (`GitPush.ROOT_FILES`, `ROOT_DIRS`; never project.godot or .import) with a message Claude writes, rebases and pushes the checked-out branch only (refuses main and playtest). git comes from PATH or GitHub Desktop's own copy (Drayton has no git on PATH).
- Never commit `.import` churn or a `project.godot` rewritten by the editor. Discard it (`git checkout -- opalmirror_v2/assets`).
- Generated files (Drayton, Dec 15 2026: "avoid these files that aren't necessary"; unneeded .import changes kept piling up in his GitHub Desktop, 128 at worst). Rules for every session, Noah's included:
  - Texture imports keep `detect_3d/compress_to=0` (the project default in `[importer_defaults]`, so new textures, including those a .glb extracts, get it). Never commit one with 1. Reason: with 1, the 4.8 editor switches a texture to VRAM compression the first time it draws it in 3D (a .glb thumbnail is enough) and rewrites its .import; headless imports never do, so it only shows up on Drayton's and Noah's machines. Pixel-art textures stay lossless.
  - A new asset's `.import` files (and a .glb's extracted `_N.png` textures and their `.import`s) are committed as Godot 4.8 writes them, together with the asset. Reason: otherwise every machine generates its own and shows them as changes.
  - `project.godot` stays in the 4.8 editor's own layout (multi-line input events). Edit it by hand only in that layout. Reason: anything else gets rewritten when the editor saves.
  - Before pushing a commit that adds or changes models, textures, scenes or `project.godot`, open the real editor once on a scratch copy (`xvfb-run -a godot --editor --path . --rendering-driver opengl3 <a scene using the asset> --quit-after 2500`) and check `git status` is clean. Headless `--import` alone doesn't catch editor-only rewrites.
- Keep Godot runs few and targeted: they are slow and cost tokens. Prefer `check_all` plus one test or screenshot that covers the change.

## Engine
- Godot 4.8 (Noah's code uses 4.8-only API such as `Basis.scaled_local`, so 4.4 can't parse the project).
- The UI is 480x270 with canvas_items stretch and aspect expand. The world renders in `scripts/Visual/world_view.gd` (a SubViewportContainer at 2x detail). Its grow direction must be END, or Godot 4.5+ pushes it into the top-left corner.
- Since 4.5, Controls grow from their centre unless the grow direction is set.
- Don't add a `class_name` to a script that already exists (new files are fine): an editor that is open while someone pulls can miss it, and every script naming that type then fails with "Could not find type" until the project is reloaded (Drayton, Dec 21 2026, `chest.gd` gaining `Chest`). Leave it untyped, or preload it.

## Outline
- One outline for everything you fight, hold or pick up (Drayton, Dec 20 2026, after an audit found the hands had a heavy line, 3D enemies a hairline that thinned with distance, and weapons and the Sand Sentry none): `Outline.apply` (`scripts/Visual/outline.gd`, `shaders/outline/outline.gdshader`) hides each .glb's baked metre-wide hull and draws its own, `Outline.WIDTH_PX` 1 pixel of the 960x540 world or viewmodel view whatever the distance, from the mesh's welded normals (skinned models keep their skin). Meshes without a baked hull get one only when asked (`add`): weapons and shield parts all, the Sentry's `EnemyModel.outline_add`. Call it right after instantiating a model, before code that walks its materials. The environment stays unlined. 2D sprite enemies and loot icons keep the black line drawn into their art. The red Exposed light is separate (`enemy_looks.gd`). Audit and before/after: `/mnt/project-files/outline-audit/`.

## Particles
- No square particles (Drayton, Dec 20 2026, picked "mix by kind of burst" from `/mnt/project-files/enemy-refinement/particle_styles_v1.png`). `FX` (`scripts/Visual/fx.gd`) has three shapes, textures drawn in code: `FX.burst` = STREAK (sparks, hit sprays, embers, magic and status pops: a tapered pixel line lying along its flight, turned to face the camera by `STREAK_SHADER`; a FIXED_Y billboard stood every streak upright), `FX.puffs` = PUFF (dust, smoke, spores, bubbles: soft round pixel blobs that swell and fade, damped so they hang), `FX.debris` = GRAIN (sand, stone, clay, crystal chips: four pebble shapes, tumbling). `FX.dust_ring` is puffs, `FX.slash_ring` streaks. Pick the call by what the burst is made of; any hand-built CPUParticles3D gets a shape through `FX.shape(p, style, size)` (the sand wave's spray, the vent updraft). Explosiveness 1.0 makes a one-shot CPUParticles3D emit nothing in 4.8 (the dust ring was invisible): use 0.95. Sheet: `/mnt/project-files/enemy-refinement/particles_v2.png`.

## Text and font
- The UI font is `assets/fonts/enchanted_land_opal.otf` (an edited Enchanted Land). Edits are scripted in `tools/fonts/` with fontTools.
- `Game._fit_text_grid()` sets font oversampling to the root final-transform scale on startup and resize. Drayton, Dec 13 2026: keep the finer lettering consistent because switching to two-screen-pixel glyphs at 1080p made class descriptions harder to read.
- Subpixel positioning is ONE_HALF; otherwise 4.5+ spaces letters unevenly.
- In 4.8 the theme's default font (used by plain Labels) is a different FontFile instance from `load(UI_FONT)`. `Game._ready` configures the theme's copy and uses it as `Game.ui_font`; never configure a separately loaded copy.
- No faux bold. In-world labels use ReadableLabel with the UI font.
- UI style (Noah, Dec 21 2026): font sizes only from `Game.FONT_SMALL/BODY/HEAD/TITLE/DISPLAY/LOGO` (10/12/14/21/25/46 px, used directly); every box square with 1 px borders (`scripts/UI/ui_theme.gd`, merged into the default theme in `Game._ready`). Player-facing words: status names (Shock, not charge), "enemies", "N s" and "a second", strike names singular and bonus lines plural, no key names in item text, rarity words only for rarities. Combo words: the whole chain is the "combo" (never "string", "streak", "links" or "steps" in player text; the HUD number is its count), one pass through the weapon's attacks is a "loop"; code names stay as they are. Short text (Drayton, Dec 23 2026: "there are a ton of words in the game"): say it in the fewest words that keep every number and condition, "+N%" over "N% more", "enemies within N m" over "every enemy within N m", digits over number words; don't print a number twice on one card, a bonus of +0%, or a "needs a ..." line for a part already worn.

## System notes (`notes/`)
Every system's design decisions, numbers and reasons live in one file per system (Drayton, Dec 21 2026: CLAUDE.md had grown to 168 KB and every session loaded all of it).
- Read a system's file before you plan, answer about or change that system. When Claude Code opens a game file, `.claude/rules/<system>.md` (matched by its `paths`) reminds it which one to read; grep, shell edits and other agents get no reminder.
- Keep the text in `notes/`, not in `.claude/rules/`, and don't `@`-import it there (tried Dec 21 2026): an import from a rule loads every note whatever file is open, and Claude Code guards writes inside `.claude/`, so the in-game console couldn't record decisions.
- Record a decision in its system's file, not here: update it in place, with the reason and "Drayton" as the source. A new system gets its own file, a rule with `paths` like the others, and a line below. Keep this file for rules every session needs.
- An older note that says "see below" or "above" may mean another of these files: grep `notes/`.
- The combat lessons are the game's tutorial, so a change to combat or movement includes them (Drayton, Dec 24 2026: "make sure we keep this updated as the movement and combat system is refined"): what an input does or when it counts, the crosshair's rings, combo rules, dashes, jumps, slides, blocks, spells, the grapple, the Sand Sentry's attacks. In the same commit, follow "Keeping the lessons true" in `practice.md`.

- `combat-combo.md`: Melee combo, timing, streak, milestones, grades, hit slash, class combat hooks.
- `weapons.md`: Weapon moves, 3D swings, weapon models and icons.
- `enemy-design.md`: Rules and decisions every enemy attack follows: telegraphs, dodges, counters, poise, breakers, Exposed.
- `enemies-sandstone.md`: Scarab, Sentry, Burrower, and the sandstone floor bosses.
- `enemies-grotto.md`: Toad and its boss, Vine Lasher and its boss, Spore Puffer and its boss.
- `enemies-amethyst.md`: Crystal Wisp, Geodeback and its boss, Opalbuster, floor bosses.
- `enemy-models.md`: 3D enemy reactions, deaths, blood and gore.
- `enemy-looks.md`: How elite traits and statuses show on an enemy, stack counters, elite names.
- `parts.md`: Parts: the fixed list of named parts, one effect each (what changes a run); the skill tree and levels are switched off. Read it before `items.md`.
- `items.md`: Loot, affixes, gems, statuses, legendaries, inventory, levels at the mirror, the skill tree.
- `reflections.md`: Reflections (a test, developer runs only): drops that change what strikes, movement and kills do; cuts.
- `classes.md`: Arcanist, Guardian and Grappler: spells, shield, grapple, hands and staff.
- `ui-hud.md`: HUD, string list and score, crosshair, timing hint, title screen, full-screen menus (pause, end of a run, merchant, settings), controller.
- `world-movement.md`: Movement, vaults, level generation, exit mirror, merchant, sandbox and F1 menu.
- `hub.md`: The hub between runs: the round hall, its stations, the timed movement course.
- `practice.md`: Combat practice: the arena behind the hub's dummy, its enemy menu, the combat lessons (the tutorial).
- `music.md`: The music: explore and fight pieces, combo instruments, rooms, stingers, generators.
- `progression.md`: What carries over between runs: opal and what it unlocks (a chest per slot that rolls new parts, classes, cursed items; the old pool), the open testing save; relics and run modifiers (planned).

## Skills (`.claude/skills/`)
Shared by everyone who works on the project (Drayton, Dec 21 2026: Noah's Claude should use them by default too). Load the one that fits before you start, even if nobody names it:
- `enemy-animation`: any enemy clip (attack, walk, idle, stun, death), made or changed.
- `enemy-sculpting`: any enemy model (body, face, surface), made or changed.
- `room-design`: any room, hallway or floor layout, made, changed or reviewed.
Edit them here when Drayton changes how this work should be done.

## QA (`opalmirror_v2/tools/qa/README.md` has the full list)
- Run from `opalmirror_v2/`. On Linux use `godot` if it is on PATH (the "godotopalmirror" cloud environment installs it, with `bpy`), else download `Godot_v4.8-stable_linux.x86_64.zip` from the godotengine/godot GitHub release `4.8-stable`.
- On a fresh checkout, first run `godot --headless --path . --import`.
- `check_all.gd` before every push. Use `screenshot.gd` under `xvfb-run` with `--resolution 2560x1440` for visual checks (`QA_INVENTORY=1` opens the inventory).

## Commits
Commit as `git -c user.name="Claude" -c user.email="noreply@anthropic.com" commit`, and push with `git -c push.negotiate=true push origin "Drayton's-Branch"`.
