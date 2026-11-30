#[compute]
#version 450
// Speed blur (SpeedBlur compositor effect), run after transparents on the HDR
// colour buffer, so it is real light accumulating over an exposure:
//   blur vector = motion vector (uv per frame, from Godot's velocity buffer)
//                 * exposure_time * frames_per_second
// i.e. what a camera shutter open for `exposure_time` records. The boy rides
// with the camera (near-zero velocity) and stays sharp; the sand streams.
// Taps whose own velocity is much smaller than the centre's (the boy in
// front of the moving sand) are rejected so he does not smear into it.
// Mode 0 copies colour -> scratch, mode 1 blurs scratch -> colour (a blur
// cannot read and write the same image).
// Lateral chromatic aberration grows linearly with field height (a real
// lens's lateral colour), scaled by the same speed factor; slight.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(rgba16f, set = 0, binding = 0) uniform image2D color_image;
layout(rg16f, set = 0, binding = 1) uniform image2D velocity_image;
layout(rgba16f, set = 0, binding = 2) uniform image2D scratch_image;

layout(push_constant, std430) uniform Params {
	vec2 size;
	float shutter;    // exposure_time * fps
	float ca;         // chromatic aberration at the frame corner (uv)
	float mode;
	float max_len;    // longest blur, uv
	float pad0;
	float pad1;
} p;

const int TAPS = 14;

// bilinear read of the scratch copy (storage image: no sampled/storage
// layout clash between the two passes)
vec4 bil(vec2 uv) {
	vec2 f = uv * p.size - 0.5;
	ivec2 i = ivec2(floor(f));
	vec2 t = f - vec2(i);
	ivec2 hi = ivec2(p.size) - 1;
	vec4 a = imageLoad(scratch_image, clamp(i, ivec2(0), hi));
	vec4 b = imageLoad(scratch_image, clamp(i + ivec2(1, 0), ivec2(0), hi));
	vec4 c = imageLoad(scratch_image, clamp(i + ivec2(0, 1), ivec2(0), hi));
	vec4 d = imageLoad(scratch_image, clamp(i + ivec2(1, 1), ivec2(0), hi));
	return mix(mix(a, b, t.x), mix(c, d, t.x), t.y);
}

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	if (px.x >= int(p.size.x) || px.y >= int(p.size.y)) return;
	if (p.mode < 0.5) {
		imageStore(scratch_image, px, imageLoad(color_image, px));
		return;
	}
	vec2 uv = (vec2(px) + 0.5) / p.size;
	vec2 vel = imageLoad(velocity_image, px).xy * p.shutter;
	float len_v = length(vel);
	if (len_v > p.max_len) vel *= p.max_len / len_v;
	len_v = min(len_v, p.max_len);
	vec2 off = (uv - 0.5);
	vec2 ca_d = off * p.ca * 2.0;
	vec4 centre = imageLoad(scratch_image, px);
	// lateral colour: red and blue images scaled about the centre
	vec3 ca_shift = vec3(bil(uv + ca_d).r - centre.r, 0.0, bil(uv - ca_d).b - centre.b);
	if (len_v * p.size.x < 0.75) {
		imageStore(color_image, px, vec4(centre.rgb + ca_shift, centre.a));
		return;
	}
	vec3 acc = vec3(0.0);
	float wsum = 0.0;
	// a per-pixel jitter turns banding into fine noise
	float j = fract(sin(dot(vec2(px), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	for (int i = 0; i < TAPS; i++) {
		float t = (float(i) + 0.5 + j) / float(TAPS) - 0.5;
		vec2 q = uv + vel * t;
		ivec2 qp = clamp(ivec2(q * p.size), ivec2(0), ivec2(p.size) - 1);
		float lt = length(imageLoad(velocity_image, qp).xy * p.shutter);
		float w = smoothstep(0.15, 0.6, lt / max(len_v, 1e-6));
		if (i == TAPS / 2) w = 1.0;
		acc += bil(q).rgb * w;
		wsum += w;
	}
	imageStore(color_image, px, vec4(max(acc / max(wsum, 1e-4) + ca_shift, vec3(0.0)), centre.a));
}
