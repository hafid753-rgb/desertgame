#[compute]
#version 450
// A star seen through the lens: its own small blur spread over the lens's disc (a little brighter at the rim). One row a star size, one column a quarter pixel.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
#include "look.glslinc"
layout(r32f, set = 0, binding = 1) uniform restrict writeonly image2D lut;

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy); float d = float(px.x) * 0.125; float sg = (0.50 + 0.10 * float(px.y)); float r = R_INF;
	if (r <= 0.7) { imageStore(lut, px, vec4(exp(-d * d / (2.0 * sg * sg)) / (2.0 * PI * sg * sg))); return; }
	float sum = 0.0; float tot = 0.0; const int N = 900;
	for (int i = 0; i < N; i++) { float q = sqrt((float(i) + 0.5) / float(N)) * (r + 0.5); float a = float(i) * 2.39996323; float w = clamp(r + 0.5 - q, 0.0, 1.0) * (1.0 + 0.5 * pow(q / r, 4.0)); vec2 e = vec2(d - q * cos(a), q * sin(a)); sum += w * exp(-dot(e, e) / (2.0 * sg * sg)); tot += w; }
	imageStore(lut, px, vec4(sum / tot / (2.0 * PI * sg * sg)));
}
