# Ruin-room previews

Renders a model inside a real floor from the new ruin generator (Sandstone Halls), with the game's own
torches and ground fog. It needs a branch that has `scripts/World/Ruin/` (playtest or newer) and Godot 4.5.

1. Copy `shot.gd`, `shot.tscn`, the .glb and a `jobs.json` into `<project>/_om_preview/`.
2. `godot --headless --path <project> --import`
3. `xvfb-run -a godot --rendering-driver opengl3 --path <project> res://_om_preview/shot.tscn`

`jobs.json`: `[{"rooms": 5, "seed": 7, "cam": [x, y, z], "look": [x, y, z], "frames": [[anim, time, name, yaw], ...]}]`.
`fog` (default false) turns the ground fog on, `bright` (default 1.0, the game's own) scales the ambient light. The camera carries a copy of the player's head lamp, as in game; `lamp` (default 1.0) scales its strength. `model` picks the .glb, `lift` raises it (flying enemies), `fov` sets the camera's field of view (default 75). A frame may add `dx, dy, dz` after its yaw to move the model. The camera offsets are relative to the model. The script picks a clear spot and a direction with an unblocked view, preferring the best torch-lit spot on the floor.
Frames go to `/tmp/om/shots/`. Delete `_om_preview/` afterwards.
