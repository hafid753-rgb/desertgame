// The boy's painted face: the owner's painting projected onto the head
// (tools/blender/boy_face.py), under the same cel lighting as the body.
shader_type spatial;
render_mode cull_back;
#define PAINTED
#include "res://game/shaders/toon_common.gdshaderinc"
