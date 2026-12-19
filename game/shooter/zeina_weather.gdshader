shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grit : repeat_enable, filter_linear_mipmap;
uniform sampler2D aggregate : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D detail : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D arm : repeat_enable, filter_linear_mipmap;
uniform sampler2D ambient : repeat_disable, filter_linear;
uniform bool metal = false;
uniform bool asphalt = false;
uniform bool cloth = false;
uniform bool glass = false;
uniform bool polished = false;
varying vec3 pos;
varying vec3 axis;

void vertex(){
	pos = VERTEX;
	axis = NORMAL;
}

float layer(vec2 uv, float h) {
	vec2 tile = vec2(mod(h,16.),floor(h/16.));
	return texture(ambient,(tile+uv)/vec2(16.,8.)).r;
}
float visibility(vec3 p) {
	vec3 q = (p.xzy+vec3(40.,32.,2.))/vec3(80.,60.,40.);
	float border = max(max(abs(q.x-.5),abs(q.y-.5)),abs(q.z-.5));
	float h = clamp(q.z*128.-.5,0.,126.999);
	vec2 uv = clamp(q.xy,vec2(.003),vec2(.997));
	float ao = mix(layer(uv,floor(h)),layer(uv,floor(h)+1.),fract(h));
	return mix(ao,1.,smoothstep(.434,.499,border));
}
float dust(vec2 p) { return texture(grit,p).r; }

void fragment(){
	vec3 n = normalize(axis);
	vec3 a = abs(n);
	vec2 uv = a.y>.65 ? pos.xz : vec2(a.z>a.x ? pos.x : pos.z,pos.y);
	float cloud = dust(uv*.057);
	float chips = dust(uv*.61);
	float streak = dust(uv*vec2(.43,.025));
	float stain = smoothstep(.46,.79,.47*cloud+.31*streak+.22*chips);
	vec2 tc = uv * (cloth ? 1.8 : (asphalt ? .24 : (polished ? .25 : .36)));
	vec3 grain = texture(aggregate,tc).rgb;
	vec3 packed = texture(arm,tc).rgb;
	vec2 slope = texture(detail,tc).rg*2.-1.;
	// The procedural batches have no UV tangents. Reconstruct the normal
	// perturbation in world space on the same axes as the projected maps.
	vec3 grad = a.y>.65 ? vec3(slope.x,0.,slope.y) : (a.z>a.x ? vec3(slope,0.) : vec3(0.,slope.y,slope.x));
	vec3 vgrad = mat3(VIEW_MATRIX)*(grad-n*dot(n,grad));
	float strength = glass ? .018 : (polished ? .07 : (metal ? .32 : .86));
	NORMAL = normalize(NORMAL+vgrad*strength);
	vec3 base = pow(max(COLOR.rgb,vec3(.001)),vec3(2.2));
	vec3 surface = base*mix(vec3(1.),grain*2.25,.56)*(.7+.56*chips);
	surface *= mix(vec3(1.),vec3(.31,.25,.2),stain);
	ROUGHNESS = clamp(.4+packed.g*.59,.49,.97);
	if (metal) {
		METALLIC = .73-stain*.52;
		// The oxidised steel set supplies standalone roughness instead of ARM.
		ROUGHNESS = clamp(.16+.56*packed.r+stain*.24,.22,.97);
		packed.r = 1.;
	} else if (glass) {
		surface = base*(.64+.54*streak);
		ROUGHNESS = .095+.21*stain;
		METALLIC = .53;
		SPECULAR = .85;
	} else if (polished) {
		surface = base*mix(vec3(.56),grain*2.1,.74)*(.93+.1*chips);
		ROUGHNESS = .12+packed.g*.25+stain*.35;
		SPECULAR = .61;
	} else if (cloth) {
		surface = base*mix(vec3(1.),grain*2.2,.38)*(.75+.32*chips);
		ROUGHNESS = .91;
		RIM = .12;
		RIM_TINT = .95;
	} else if (asphalt) {
		float wind = dust(pos.xz*vec2(.026,.098));
		float edge = smoothstep(4.5,8.,abs(pos.z+21.))*(1.-smoothstep(9.,19.,abs(pos.z+21.)));
		float sand = smoothstep(.55,.78,.54*wind+.29*cloud+.17*chips+.13*edge);
		surface = mix(grain*(.68+.36*chips),vec3(.53,.33,.17)*(.68+.55*chips),sand);
		ROUGHNESS = mix(packed.g,.95,sand);
	} else {
		float scorch = 1.-smoothstep(2.1,6.5,length((pos-vec3(-14.,16.8,0.))*vec3(.93,.67,1.))+3.8*(cloud-.5)+1.5*(chips-.5));
		surface = mix(surface,vec3(.016,.013,.011)*(.3+chips),scorch);
		float dirt = 1.-smoothstep(0.,.25+cloud*1.6,pos.y);
		surface = mix(surface,vec3(.28,.15,.08)*chips,dirt*.48);
	}
	float occ = visibility(pos+n*(FRONT_FACING?.47:-.47));
	AO = clamp(occ*1.32*packed.r,.12,1.);
	surface *= mix(.49,1.05,occ);
	ALBEDO = OUTPUT_IS_SRGB ? pow(surface,vec3(.4545)) : surface;
}
