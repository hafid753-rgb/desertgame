// A single band of cloth seen from both sides (the scarf's loose end). With no
// culling the engine turns the normal to the viewer by itself; turned once more
// (DOUBLE_SIDED, for the two-layered robe) the back of the band was all rim
// light: pale where it should be indigo.
shader_type spatial;
render_mode cull_disabled;
#include "res://game/shaders/toon_common.gdshaderinc"
