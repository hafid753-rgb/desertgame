shader_type sky;
// A photograph of the sky, as Unreal's sky light takes one. Where one looks at
// it, it is as it was taken. The light it gives (the cube map: ambient light,
// reflections, the haze's colour) leaves out the sun's disc, which the level's
// own sun is, with shadows; left in, it was 70 % of the light on every wall
// that faced it, in the shade as well. And its lower half is the level's
// ground, sand with the sun on it, not the field where the picture was taken
// (LowerHemisphereColor).
uniform sampler2D photo : source_color, filter_linear, hint_default_black;
uniform float limit = 3.0;
uniform vec3 ground = vec3(0.34, 0.225, 0.125);
uniform float strength = 1.0;

void sky() {
	vec3 c = texture(photo, SKY_COORDS).rgb;
	if (AT_CUBEMAP_PASS) {
		c *= min(1.0, limit / max(dot(c, vec3(0.2126, 0.7152, 0.0722)), 1e-4));
		c = mix(c, ground, smoothstep(0.02, -0.06, EYEDIR.y)) * strength;
	}
	COLOR = c;
}
