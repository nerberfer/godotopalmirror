shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled, cull_disabled, fog_disabled;
uniform sampler2D noise;
uniform vec3 tint = vec3(1.0);
void vertex() { MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]); }
void fragment() { float d = clamp(1.0 - length(UV - 0.5) * 2.0, 0.0, 1.0); ALBEDO = tint * d * d; }
