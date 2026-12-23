// A puff of dust from his feet: a soft round card turned to the lens, but lit
// as the sand it comes from (its face looks up), so it is as bright as the
// ground by day and as dim at night. Lit as the card it is, it was a dark
// smudge whenever the sun stood behind it.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, skip_vertex_transform;

uniform vec4 tint : source_color = vec4(0.90, 0.72, 0.56, 1.0);
uniform float soft = 0.3;                              // metres: how it melts into what it touches
uniform sampler2D depth_tex : hint_depth_texture, filter_linear, repeat_disable;

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz + vec3(VERTEX.xy * s, 0.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	float r = length(UV - 0.5) * 2.0;
	vec4 at = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_tex, SCREEN_UV, 0.0).r, 1.0);
	float room = clamp((VERTEX.z - at.z / at.w) / soft, 0.0, 1.0);
	ALBEDO = tint.rgb * COLOR.rgb;
	ROUGHNESS = 1.0;
	ALPHA = COLOR.a * room * smoothstep(1.0, 0.0, r);
}
