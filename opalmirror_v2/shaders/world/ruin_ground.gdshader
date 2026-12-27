shader_type spatial;
render_mode cull_disabled;
// The ground itself is in ruin_ground.gdshaderinc. Two shaders share it, for speed: one that both discards and uses TIME counts as
// animated, and then every light it reaches draws its whole shadow again every frame; and one that discards runs in full, eye's line
// and all, for each shadow and depth pass.
// This one is the floor: never a discard in it.
#include "res://shaders/world/ruin_ground.gdshaderinc"
