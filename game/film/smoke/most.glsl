#[compute]
#version 450
// For every square of eight cells the densest smoke in it and close by, so that a look through the box can step over what is clear.
layout(local_size_x = 4, local_size_y = 4, local_size_z = 4) in;
layout(set = 0, binding = 0) uniform sampler3D smoke;
layout(rgba16f, set = 0, binding = 1) uniform restrict writeonly image3D result;

void main() {
	ivec3 q = ivec3(gl_GlobalInvocationID); if (any(greaterThanEqual(q, imageSize(result)))) { return; }
	vec3 n = vec3(textureSize(smoke, 0)); float m = 0.0; for (int i = 0; i < 216; i++) { vec3 c = vec3(q) * 8.0 - 1.0 + vec3(i % 6, (i / 6) % 6, i / 36) * 2.0; m = max(m, textureLod(smoke, c / n, 0.0).r); }        // (each look is the mean of eight cells)
	imageStore(result, q, vec4(m));
}
