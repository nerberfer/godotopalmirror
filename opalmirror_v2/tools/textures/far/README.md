# Pictures of what lies outside a room

`assets/textures/far/` holds what the new look's rooms look out on: the great shaft and the workings above it from the mine (floors 5 and
6), the drowned cave of aqueducts and the shaft over it from the waterworks (floors 3 and 4).
Each is one picture (`<name>.jpg`) and how far off every part of it is (`<name>_deep.png`, 2 to 512 m, log scale), painted once from a real
3D scene. `shaders/world/far_place.gdshader` puts them back together per pixel, so the view shifts as you walk past the hole.

- `mine_out.gd` -> `mine_shaft`, `mine_up.gd` -> `mine_stope`, `basin.gd` -> `works_lake`, `well_up.gd` -> `works_well`: the scenes. `kit.gd` is what they
  are built with, and does the painting. (`weir.gd` is the waterworks' mockup room, which the last two borrow their plants and falls from.)
- `<name>`'s camera stands where the picture is seen from (`stood` in the shader), looking along -z, 140 degrees wide (`edge` 2.75).

To paint one again, copy this folder's `.gd` and `.gdshader` files to `res://mock/` in a scratch copy of the game (never in the game itself), then

    BAKE=1 xvfb-run -a godot --path . --rendering-driver vulkan --resolution 320x180 -s res://mock/mine_out.gd
    python3 far.py mine_out mine_shaft          # from /tmp/noah/mine_out_*.png into assets/textures/far/

Forward+ only: the scenes use its haze. A new picture's `.import` is committed as Godot 4.8 writes it.
