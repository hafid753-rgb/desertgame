// The outline of the robe and the strap: it gives way under the scabbard as they do.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, skip_vertex_transform;
#define PRESSED
#include "res://game/shaders/outline.gdshaderinc"
