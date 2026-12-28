// The rooms' light, baked (tools/ruins/light.py): alpha is how much of the
// sky a place sees, rgb the sunlight that the floors and walls throw on.
uniform sampler2D baked : filter_linear, repeat_disable, hint_default_black;
uniform bool lit = false;
uniform float room_floor = 0.10;       // the darkest corner of a room, of the light outside
uniform float bounce = 1.0;
// What comes into a room is the light of everything outside its windows, from
// all of them: the sky, the sand and the walls across the street in the sun.
// (Taken from the sky by the surface's own direction it was right by accident,
// as long as the sky's light still had the sun in it: look/sky_photo.gdshader.)
// From the street a window is dark; to an eye that has got used to the room
// (RoomLight, eye_open) it is not: what Unreal's local exposure does.
global uniform float eye_open;
global uniform float night;             // 0 by day, 1 at night (Look.night): what came in with the day is gone

vec3 room_sky() {
	return mix(vec3(0.34, 0.335, 0.32), vec3(0.60, 0.595, 0.575), eye_open) * mix(vec3(1.0), vec3(0.030, 0.026, 0.022), night);
}

vec4 room_light(vec2 at, float indoors) {
	if (lit && at.x >= 0.0) {
		vec4 b = texture(baked, at);
		return vec4(b.rgb * b.rgb * 4.0 * bounce * (1.0 - night), max(room_floor, sqrt(b.a) * 0.94));
	}
	return vec4(0.0, 0.0, 0.0, indoors > 0.75 ? 0.17 : (indoors > 0.15 && indoors < 0.4 ? 0.45 : 1.0));
}
