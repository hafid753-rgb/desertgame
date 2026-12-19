shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grit : repeat_enable, filter_linear_mipmap;
uniform sampler2D aggregate : source_color, repeat_enable, filter_linear_mipmap;
uniform bool metal = false;
uniform bool asphalt = false;
varying vec3 pos;
varying vec3 axis;

void vertex(){
	pos = VERTEX;
	axis = abs(NORMAL);
}

float dust(vec2 p) {
	return texture(grit, p).r;
}

void fragment(){
	vec2 uv = axis.y > 0.65 ? pos.xz : vec2(axis.z > axis.x ? pos.x : pos.z,pos.y);
	float cloud = dust(uv*0.057);
	float streak = dust(uv*vec2(0.43,0.025));
	float chips = dust(uv*0.58);
	float stain = smoothstep(0.49,0.73,0.53*cloud+0.32*streak+0.15*chips);
	float scorch = 1.0-smoothstep(2.1,6.5,length((pos-vec3(-14.0,16.8,0.0))*vec3(0.93,0.67,1.0))+3.8*(cloud-0.5)+1.5*(chips-0.5));
	vec3 grain = texture(aggregate,uv*0.27).rgb;
	vec3 base = COLOR.rgb;
	base = pow(base,vec3(2.2));
	vec3 surface = base*mix(vec3(1.0),grain*2.45,0.58)*(0.58+0.72*chips);
	surface *= mix(vec3(1.0),vec3(0.32,0.26,0.19),stain);
	surface = mix(surface,vec3(0.016,0.013,0.011)*(0.3+chips),scorch);
	if (asphalt) {
		float wind = dust(pos.xz*vec2(0.031,0.135));
		float sand = smoothstep(0.55,0.72,0.56*wind+0.3*cloud+0.14*chips+0.14*smoothstep(4.5,8.0,abs(pos.z+21.0) * (1.0-smoothstep(9.0,19.0,abs(pos.z+21.0)))));
		surface = mix(surface*0.63,vec3(0.53,0.33,0.17)*grain*2.3,sand);
	} else {
		float base_dirt = 1.0-smoothstep(0.0,0.25+cloud*1.6,pos.y);
		surface = mix(surface,vec3(0.28,0.15,0.08)*chips,base_dirt*0.52);
	}
	ALBEDO = OUTPUT_IS_SRGB ? pow(surface,vec3(0.4545)) : surface;
	ROUGHNESS = metal ? 0.45+stain*0.5 : 0.92;
	METALLIC = metal ? 0.38 : 0.0;
}
