// The rooms' light, baked (tools/ruins/light.py): alpha is how much of the
// sky a place sees, rgb the sunlight that the floors and walls throw on.
uniform sampler2D baked : filter_linear, repeat_disable, hint_default_black;
uniform bool lit = false;
uniform float room_floor = 0.10;       // the darkest corner of a room, of the light outside
uniform float bounce = 1.0;

vec4 room_light(vec2 at, float indoors) {
	if (lit && at.x >= 0.0) {
		vec4 b = texture(baked, at);
		return vec4(b.rgb * b.rgb * 4.0 * bounce, max(room_floor, sqrt(b.a) * 0.94));
	}
	return vec4(0.0, 0.0, 0.0, indoors > 0.75 ? 0.17 : (indoors > 0.15 && indoors < 0.4 ? 0.45 : 1.0));
}
