#[compute]
#version 450
// Between the picture as it is drawn and the finer one that is kept (keep.glsl). mode 0: the finer one made small, for whatever works at that size (the shutter, the lens's glow);
// 1: the shutter's smear laid into the finer one: only where something moves, so that what stands stays as fine as it is.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 1) uniform sampler2D fine_tex;
layout(set = 0, binding = 2) uniform sampler2D smear_tex;
layout(set = 0, binding = 4) uniform sampler2D tile_tex;             // how far the quickest thing round there gets while the shutter is open (blur.glsl, mode 1)
layout(rgba16f, set = 0, binding = 5) uniform restrict writeonly image2D result;
layout(push_constant, std430) uniform P { float mode; float square; vec2 size; } p;      // size: of the picture as it is drawn

void main() {
	ivec2 q = ivec2(gl_GlobalInvocationID.xy); ivec2 n = imageSize(result); if (any(greaterThanEqual(q, n))) { return; }
	vec2 uv = (vec2(q) + 0.5) / vec2(n);
	if (p.mode < 0.5) { imageStore(result, q, textureLod(fine_tex, uv, 0.0)); return; }
	float l = length(textureLod(tile_tex, uv * p.size / (p.square * vec2(textureSize(tile_tex, 0))), 0.0).rg); float t = smoothstep(0.4, 1.2, l);
	vec4 c = t < 1.0 ? texelFetch(fine_tex, q, 0) : vec4(0.0);
	imageStore(result, q, t > 0.0 ? mix(c, textureLod(smear_tex, uv, 0.0), t) : c);
}
