// What lies on the cloth presses it down: the scabbard on his back.
// The robe goes with his bones, the scabbard swings on its strap
// (BoyScabbard), so one came through the other in every deep bend. Here each
// point that would stand higher than the scabbard's underside is let down to
// it, and beside it the cloth rises again in a soft ramp.
// All in the space of the mesh; nothing happens while lies_out.w is 0.
instance uniform vec4 lies_from : instance_index(0) = vec4(0.0);    // the scabbard's mouth; w: its length
instance uniform vec4 lies_along : instance_index(1) = vec4(0.0);   // the way it points; w: half its width
instance uniform vec4 lies_out : instance_index(2) = vec4(0.0);     // away from his back; w: half its thickness
const float RAMP = 0.05;

vec3 pressed(vec3 p, inout vec3 n) {
	vec3 r = p - lies_from.xyz;
	float h = dot(r, lies_out.xyz);
	float over = h + lies_out.w;
	if (lies_out.w <= 0.0 || over <= 0.0) {
		return p;
	}
	float t = dot(r, lies_along.xyz);
	vec3 across = cross(lies_along.xyz, lies_out.xyz);
	float s = dot(r, across);
	float u = clamp((abs(s) - lies_along.w) / RAMP, 0.0, 1.0);
	over *= smoothstep(-0.08, 0.02, t) * (1.0 - smoothstep(lies_from.w - 0.01, lies_from.w + 0.07, t))
			* (1.0 - smoothstep(0.12, 0.22, h));                    // (a flap that flies far above it is left alone)
	n = normalize(n - across * (sign(s) * over * 6.0 * u * (1.0 - u) / RAMP * dot(n, lies_out.xyz)));
	return p - lies_out.xyz * (over * (1.0 - u * u * (3.0 - 2.0 * u)));
}
