shader_type spatial;
// The same bars once more, solid, for what is near: they hide what is behind them and throw a shadow (grille.gdshaderinc).
render_mode cull_back, diffuse_burley;
#define BARS
#include "grille.gdshaderinc"
