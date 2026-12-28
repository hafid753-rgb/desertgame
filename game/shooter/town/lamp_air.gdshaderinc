// The light of a landmark's lamps in the open air (tools/town/night.py), for
// what stands, grows or walks there. Looked up a little before the surface, so
// that a thing is brighter on the side of the lamp.
global uniform sampler3D lamp_air;
global uniform vec4 lamp_box;                 // the box's corner, a cell's side in metres (0: no lamps, it is day)
global uniform vec4 lamp_size;                // how many cells

vec3 lamp_air_light(vec3 at, vec3 n) {
	if (lamp_box.w <= 0.0) {
		return vec3(0.0);
	}
	vec3 p = (at + n * lamp_box.w * 0.5 - lamp_box.xyz) / (lamp_box.w * lamp_size.xyz);
	if (any(lessThan(p, vec3(0.0))) || any(greaterThan(p, vec3(1.0)))) {
		return vec3(0.0);
	}
	vec3 l = textureLod(lamp_air, p, 0.0).rgb;
	return l * l * 10.0;
}
