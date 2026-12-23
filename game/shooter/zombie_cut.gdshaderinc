// Where a zombie has come apart. The model's second map (tools/zombie/assemble.py)
// says for every point which limb it is on (1, 2 the arms, 3, 4 the legs, 5 the
// head; 0 the trunk) and how many metres down it. The body leaves out what is
// past a cut; the piece that flew off is the same meshes with only that shown.
instance uniform vec4 cut_limbs = vec4(99.0);                   // where each arm and leg ends
instance uniform vec4 cut_head = vec4(99.0, 0.0, 0.0, 99.0);    // where the neck ends; which limb this is a piece of (0: the body); from; to

varying vec2 limb;

float cut_hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

float cut_noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(cut_hash(i), cut_hash(i + vec2(1, 0)), f.x), mix(cut_hash(i + vec2(0, 1)), cut_hash(i + vec2(1, 1)), f.x), f.y) * 2.0 - 1.0;
}

// Metres of what is left to the nearest cut, below zero: gone. `rough`: how ragged
float cut_left(vec2 uv, float rough) {
	int r = int(round(limb.x * 8.0));
	float n = (cut_noise(uv * 90.0) * 0.6 + cut_noise(uv * 260.0) * 0.4) * rough * (r == 5 ? 0.3 : 1.0);
	if (cut_head.y > 0.5) {
		return r == int(round(cut_head.y)) ? min(limb.y - cut_head.z, cut_head.w - limb.y) + n : -1.0;
	}
	float to = r == 5 ? cut_head.x : r >= 1 && r <= 4 ? cut_limbs[r - 1] : 99.0;
	return to > 90.0 ? 1.0 : to - limb.y + n;
}
