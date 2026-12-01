// The takouba's light through a crossed diffraction grating (owner's
// reference clip: a light behind fingers seen through rainbow film).
// Not painted by eye. A crossed grating sends light of wavelength lambda into
// orders (m, n) at angles sin(theta) = lambda * |(m, n)| / d, in the direction
// of (m, n) on the grating's lattice. Small angles: on screen the order sits
// at r = K * |(m, n)| * lambda / 550 nm from the source, so every order is a
// dash running blue (inner) -> red (outer), orders on one lattice line form a
// spoke of repeating rainbows, and orders 2 and 3 overlap (3 x 380 < 2 x 700)
// exactly as in the clip. Each wavelength is weighted by the source's own
// Planck spectrum B(lambda, T): an ember-red blade has dashes with no blue.
// Order brightness falls as the single-slit envelope, ~1/|(m,n)|^2.
// Orders up to |m|,|n| = 2 give 16 spoke directions, as in the clip.
// Plus the source image (Gaussian) and the lens's veiling glare (the
// point-spread wings fall ~1/r^2). Screen space, added after tonemapping, so
// motion blur never smears it (it is in the lens, not the world).
shader_type canvas_item;
render_mode blend_add, unshaded;

uniform vec2 src_uv = vec2(0.5);
uniform float aspect = 1.777;
uniform float intensity = 0.0;
uniform float temp = 9000.0;
uniform vec3 tint = vec3(1.0);        // linear blackbody colour of the source
uniform float k_order = 0.065;        // first order at 550 nm, in screen heights
uniform float core_size = 0.007;
uniform float dash_w = 0.0026;
uniform float grating_rot = 0.38;
uniform float glare = 0.5;

float g1(float x, float mu, float s1, float s2) {
	float d = (x - mu) / (x < mu ? s1 : s2);
	return exp(-0.5 * d * d);
}

vec3 cie_rgb(float nm) {
	float x = 1.056 * g1(nm, 599.8, 37.9, 31.0) + 0.362 * g1(nm, 442.0, 16.0, 26.7) - 0.065 * g1(nm, 501.1, 20.4, 26.2);
	float y = 0.821 * g1(nm, 568.8, 46.9, 40.5) + 0.286 * g1(nm, 530.9, 16.3, 31.1);
	float z = 1.217 * g1(nm, 437.0, 11.8, 36.0) + 0.681 * g1(nm, 459.0, 26.0, 13.8);
	vec3 rgb = vec3(3.2406 * x - 1.5372 * y - 0.4986 * z,
		-0.9689 * x + 1.8758 * y + 0.0415 * z,
		0.0557 * x - 0.2040 * y + 1.0570 * z);
	rgb = max(rgb, vec3(0.0));
	// a dispersed line is monochromatic, outside the sRGB gamut: map it to
	// the gamut edge (full saturation) instead of letting it go pastel
	return rgb / max(max(rgb.r, rgb.g), max(rgb.b, 1e-4)) * min(1.0, (y + 0.15) * 1.6);
}

float planck_rel(float nm, float t) {
	// B(nm, T) / B(peak in the visible, T)
	float c2 = 1.4388e7;
	float pk = clamp(2.8978e6 / t, 380.0, 720.0);
	float b = 1.0 / (pow(nm, 5.0) * (exp(c2 / (nm * t)) - 1.0));
	float bp = 1.0 / (pow(pk, 5.0) * (exp(c2 / (pk * t)) - 1.0));
	return b / bp;
}

void fragment() {
	vec2 p = (SCREEN_UV - src_uv) * vec2(aspect, 1.0);
	float r = length(p);
	vec3 col = vec3(0.0);
	if (intensity > 0.001 && r < k_order * 3.6) {
		// source image + veiling glare
		float core = exp(-r * r / (2.0 * core_size * core_size));
		float halo = (core_size * core_size * 4.0) / (r * r + core_size * core_size * 4.0);
		col += tint * (core * 2.2 + halo * glare);
		float cr = cos(grating_rot), sr = sin(grating_rot);
		// the aperture's own star: short white spokes on the lattice axes
		for (int i = 0; i < 4; i++) {
			float a = grating_rot + float(i) * 0.785398;
			vec2 d = vec2(cos(a), sin(a));
			float al = abs(dot(p, d));
			float ac = dot(p, vec2(-d.y, d.x));
			col += tint * exp(-ac * ac / (2.0 * dash_w * dash_w * 0.5)) * exp(-al / (k_order * 0.45)) * 0.7;
		}
		for (int m = -2; m <= 2; m++) {
			for (int n = -2; n <= 2; n++) {
				if (m == 0 && n == 0) continue;
				vec2 g = vec2(float(m), float(n));
				g = vec2(cr * g.x - sr * g.y, sr * g.x + cr * g.y);
				float gl = length(g);
				vec2 dir = g / gl;
				float along = dot(p, dir);
				if (along <= 0.0) continue;
				float across = dot(p, vec2(-dir.y, dir.x));
				float lam = along / (k_order * gl) * 550.0;
				if (lam < 330.0 || lam > 780.0) continue;
				// the dash is the source image dispersed: its width is the
				// source size, a touch wider at higher orders
				float w = dash_w * (0.8 + 0.25 * gl);
				float a = exp(-across * across / (2.0 * w * w));
				// the source's size also smears each dash along the spoke
				a *= smoothstep(330.0, 395.0, lam) * smoothstep(780.0, 690.0, lam);
				float env = 1.0 / (gl * gl);
				col += cie_rgb(clamp(lam, 380.0, 720.0)) * planck_rel(lam, temp) * a * env * 2.2;
			}
		}
	}
	COLOR = vec4(col * intensity, 1.0);
}
