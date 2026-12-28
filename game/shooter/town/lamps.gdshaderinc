// A landmark's lamps at night, worked out beforehand (tools/town/night.py): the
// sheet tells how much light falls on every place of its walls and its land
// (UV2). a: how open the place is to the light from all around (up to 0.95); of
// a pane: how bright the room behind it is; 1 in letters that are lit from
// within. By day there is no sheet (lamps.gd).
uniform sampler2D lamps : filter_linear, repeat_disable, hint_default_black;
uniform bool lamps_on = false;

vec4 lamp_light(vec2 at) {
	if (!lamps_on || at.x < 0.0) {
		return vec4(0.0);
	}
	vec4 l = texture(lamps, at);
	return vec4(l.rgb * l.rgb * 10.0, l.a);
}

float lamp_open(float a) {
	return lamps_on ? min(a / 0.95, 1.0) : 1.0;
}
