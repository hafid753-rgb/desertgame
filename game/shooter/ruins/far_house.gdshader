shader_type spatial;
// A block of ruins from more than a hundred metres (tools/ruins/far.gd): the
// walls' own shape, made coarser, in the colour of each house. The faces give
// the direction (no normals are kept); what is seen of a wall's inside is a
// dark room behind a window.
render_mode cull_disabled, diffuse_burley, specular_disabled;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	NORMAL = n;
	vec3 wn = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	vec2 u = vec2(wpos.x + wpos.z, wpos.y) * 0.11;
	float v = texture(noise, u).r * 0.55 + texture(noise, u * 0.27 + 0.3).r * 0.45;
	vec3 col = COLOR.rgb * mix(0.62, 1.12, v);
	// sand on what lies flat
	col = mix(col, vec3(0.62, 0.47, 0.31), smoothstep(0.6, 0.95, wn.y) * 0.75);
	ALBEDO = FRONT_FACING ? col : col * 0.10;
	ROUGHNESS = 0.95;
}
