shader_type spatial;
// Windows, grilles and pierced blocks, blended: soft edges, glass one sees through (grille.gdshaderinc).
render_mode cull_back, diffuse_burley, blend_premul_alpha, depth_draw_never;
#include "grille.gdshaderinc"
