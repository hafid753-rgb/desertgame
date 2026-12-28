shader_type spatial;
// Leaves and fronds: cut-out cards or plain blades, light through them from
// behind, dust on the upper side, a slow wind. COLOR.rgb: r shade inside the
// crown, g one random number per leaf (cards); or the blade's own colour.
render_mode cull_disabled, diffuse_burley;
uniform sampler2D diff : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool textured = true;
uniform bool blade = false;                     // the colour is in the vertices
uniform vec3 tint : source_color = vec3(1.0);
uniform float cut = 0.45;
uniform float sway = 0.05;
uniform float dust = 0.3;
uniform float through = 0.5;
uniform vec3 dust_color : source_color = vec3(0.70, 0.55, 0.39);
varying vec3 wpos;
varying float bend;
varying vec3 lamps_;
#include "town/lamp_air.gdshaderinc"

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 o = MODEL_MATRIX[3].xyz;
	bend = blade ? COLOR.a : clamp((VERTEX.y - 1.2) / 3.0, 0.0, 1.0);
	float t = TIME;
	vec3 gust = vec3(sin(t * 0.9 + o.x * 0.21) + 0.5 * sin(t * 2.3 + w.z * 0.7), 0.35 * sin(t * 1.7 + w.x * 0.9 + o.z), cos(t * 1.1 + o.z * 0.19) + 0.4 * sin(t * 2.9 + w.x * 1.1));
	VERTEX += (inverse(mat3(MODEL_MATRIX)) * gust) * sway * bend * bend;
	wpos = w;
	lamps_ = lamp_air_light(w, vec3(0.0));
}

void fragment() {
	vec4 c = textured ? texture(diff, UV) : vec4(1.0);
	if (textured) {
		// keep the cover the texture loses in its smaller mips
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec2 px = fwidth(UV) * vec2(textureSize(diff, 0));
		float lod = log2(max(max(px.x, px.y), 1.0));
#else
		float lod = max(0.0, textureQueryLod(diff, UV).x);
#endif
		float a = c.a * (1.0 + lod * 0.22);
		if (a < cut) {
			discard;
		}
	}
	vec3 col = blade ? COLOR.rgb * c.rgb : c.rgb * mix(0.62, 1.05, COLOR.r) * (0.82 + 0.36 * COLOR.g);
	col *= tint;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float g = texture(noise, wpos.xz * 0.23 + wpos.y * 0.19).r;
	float d = dust * (0.35 + 0.65 * smoothstep(-0.2, 0.9, wn.y)) * (0.45 + g);
	ALBEDO = mix(col, dust_color, clamp(d, 0.0, 0.8));
	ROUGHNESS = mix(0.62, 0.95, d);
	SPECULAR = 0.28;
	EMISSION = ALBEDO * lamps_;
	BACKLIGHT = col * vec3(1.05, 1.1, 0.55) * through;
}
