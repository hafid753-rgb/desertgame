shader_type sky;
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform bool dusk = false;
uniform vec3 solar;
void sky() {
	vec3 ray = EYEDIR;
	float up = max(0.0, ray.y);
	float mu = max(0.0,dot(ray,solar));
	float low = exp(-up*4.6);
	vec3 zenith = dusk ? vec3(.023,.047,.11) : vec3(.042,.164,.312);
	vec3 horizon = dusk ? vec3(.47,.2,.144) : vec3(1.14,.794,.54);
	vec3 air = mix(zenith,horizon,low);
	air += vec3(1.,.47,.20)*(pow(mu,6.)*.34 + pow(mu,74.)*.56);
	vec2 p = ray.xz/(up+.09)*vec2(.086,.137);
	float field = texture(clouds,p).r*.63 + texture(clouds,p*2.78+vec2(.18,.63)).r*.25
		+ texture(clouds,p*7.72).r*.12;
	float veil = smoothstep(.445,.64,field)*smoothstep(.015,.15,up);
	float rim = smoothstep(.035,.19,field-texture(clouds,p+solar.xz*.007).r);
	vec3 lit = mix(vec3(.28,.31,.38),vec3(1.45,1.08,.72),.23+rim*.58+mu*.25);
	air = mix(air,lit*(dusk ? vec3(.43,.33,.34) : vec3(1.)),veil*.88);
	air += vec3(1.,.78,.51)*(pow(mu,540.)*1.8+smoothstep(.999913,.999955,mu)*14.)*(1.-veil*.78);
	COLOR = mix(air,zenith*.46, smoothstep(.0,.34,-ray.y));
}
