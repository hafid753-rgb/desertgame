#[compute]
#version 450
// The last step: silver grain, new in every picture, then back to the engine's own light so that the screen shows exactly these colours.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#include "look.glslinc"
layout(set = 0, binding = 1) uniform sampler2D a_tex;
layout(set = 0, binding = 2) uniform sampler2D grain_tex;
layout(rgba16f, set = 0, binding = 3) uniform restrict writeonly image2D dst;
layout(push_constant, std430) uniform P { float amt; float ox; float oy; float gone; } p;
vec3 linear(vec3 d) { return mix(pow((d + 0.055) / 1.055, vec3(2.4)), d / 12.92, lessThanEqual(d, vec3(0.04045))); }

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy); if (px.x >= int(SIZE.x) || px.y >= int(SIZE.y)) { return; }
	vec3 c = texelFetch(a_tex, px, 0).rgb; ivec2 n = textureSize(grain_tex, 0); vec4 g = texelFetch(grain_tex, (px + ivec2(p.ox, p.oy)) % n, 0); float l = (c.r + c.g + c.b) / 3.0;
	c += p.amt * (0.45 + 2.2 * clamp(l * (1.0 - l), 0.0, 0.25)) * (0.88 * g.r + 0.30 * g.gba); imageStore(dst, px, vec4(linear(clamp(c * p.gone, vec3(0.0), vec3(1.0))), 1.0));
}
