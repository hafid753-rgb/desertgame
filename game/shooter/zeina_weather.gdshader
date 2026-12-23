shader_type spatial;
render_mode cull_disabled;
// Plaster, concrete, painted steel and asphalt for the whole district, laid in
// its own metres. Weather goes where it would: runs under the slab edges, sand
// against the foot of walls, soot round the burnt suites. Ceilings stay clean.
uniform sampler2D grit : repeat_enable, filter_linear_mipmap;
uniform sampler2D aggregate : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stained : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool metal = false;
uniform bool asphalt = false;
varying vec3 pos;
varying vec3 nrm;

float dust(vec2 p) {
	return texture(grit, p).r;
}

void vertex(){
	pos = VERTEX;
	nrm = NORMAL;
}

void fragment(){
	vec3 axis = abs(nrm);
	bool flat_ = axis.y > 0.65;
	bool x_wall = axis.z > axis.x;
	vec2 uv = flat_ ? pos.xz : vec2(x_wall ? pos.x : pos.z,pos.y);
	float cloud = dust(uv*0.041);
	float chips = dust(uv*0.58);
	vec3 grain = texture(aggregate,uv*0.36).rgb;
	float lum = dot(grain,vec3(0.3333));
	vec3 base = pow(COLOR.rgb,vec3(2.2));
	// the aggregate's own tone, centred on the paint colour
	vec3 surface = base*mix(vec3(1.0),grain/max(lum,0.02),0.35)*mix(1.0,lum*2.5,0.40);
	surface *= 0.90+0.22*(cloud-0.5)+0.10*(chips-0.5);
	if (!metal) {
		// years of weather: a scanned stained wall, by its light and dark
		vec3 st = texture(stained,uv*vec2(0.155,0.19)+0.21).rgb;
		surface *= mix(vec3(1.0),st/vec3(0.70,0.58,0.44),flat_ ? 0.30 : 0.50);
	}
	float rough = 0.86;
	float bump = 0.55;
	if (asphalt) {
		float wind = dust(pos.xz*vec2(0.031,0.135));
		float sand = smoothstep(0.55,0.72,0.56*wind+0.3*cloud+0.14*chips+0.14*smoothstep(4.5,8.0,abs(pos.z+21.0) * (1.0-smoothstep(9.0,19.0,abs(pos.z+21.0)))));
		surface = mix(surface*0.63,vec3(0.53,0.33,0.17)*grain*2.3,sand);
		rough = 0.94;
	} else if (metal) {
		float wear = smoothstep(0.56,0.74,0.6*chips+0.4*dust(uv*vec2(0.9,0.12)));
		surface = mix(surface,surface*vec3(0.52,0.44,0.38),wear*0.6);
		rough = 0.42+0.34*wear;
		bump = 0.12;
	} else if (!flat_) {
		// rain runs: narrow, uneven, strongest just under a slab edge
		float storey = fract((pos.y-4.4)/3.8);
		float under = pos.y > 3.9 ? smoothstep(0.35,1.0,storey) : smoothstep(0.0,4.0,pos.y);
		float run = smoothstep(0.55,0.80,dust(vec2(uv.x*0.9,uv.y*0.018)))*smoothstep(0.35,0.65,cloud);
		surface *= mix(vec3(1.0),vec3(0.56,0.49,0.41),run*under*0.62);
		// blown sand on the foot of the wall
		float foot = 1.0-smoothstep(0.0,0.30+cloud*1.3,pos.y);
		surface = mix(surface,vec3(0.40,0.23,0.12)*(0.6+0.6*chips),foot*0.55);
	} else if (nrm.y > 0.0) {
		// sand lies on what faces up
		float drift = smoothstep(0.50,0.70,0.7*cloud+0.3*chips);
		surface = mix(surface,vec3(0.46,0.29,0.16)*(0.7+0.5*chips),drift*0.38);
	} else {
		// formwork joints in the balcony ceilings
		vec2 g = abs(fract(pos.xz/vec2(2.4,1.2))-0.5)*vec2(2.4,1.2);
		float joint = smoothstep(0.012,0.004,min(1.2-g.x,0.6-g.y));
		surface *= 1.0-0.35*joint;
	}
	float scorch = 1.0-smoothstep(2.1,6.5,length((pos-vec3(-14.0,16.8,0.0))*vec3(0.93,0.67,1.0))+3.8*(cloud-0.5)+1.5*(chips-0.5));
	surface = mix(surface,vec3(0.016,0.013,0.011)*(0.3+chips),scorch);
	// plaster relief without mesh tangents
	vec2 m = (texture(relief,uv*0.36).xy*2.0-1.0)*bump;
	vec3 t = flat_ || x_wall ? vec3(1.0,0.0,0.0) : vec3(0.0,0.0,1.0);
	vec3 b = flat_ ? vec3(0.0,0.0,1.0) : vec3(0.0,1.0,0.0);
	mat3 to_view = mat3(VIEW_MATRIX)*mat3(MODEL_MATRIX);
	NORMAL = normalize(NORMAL-(to_view*t)*m.x-(to_view*b)*m.y);
	ALBEDO = OUTPUT_IS_SRGB ? pow(surface,vec3(0.4545)) : surface;
	ROUGHNESS = rough;
	METALLIC = metal ? 0.45 : 0.0;
}
