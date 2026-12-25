#[compute]
#version 450
// Puts a piece of a picture where it belongs in the whole (film_pieces.gd). at: its corner there, size: how large it is
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0) uniform sampler2D piece;
layout(set = 0, binding = 1, rg16f) uniform restrict writeonly image2D whole;
layout(push_constant, std430) uniform Push { ivec2 at; ivec2 size; } pc;

void main() {
	ivec2 q = ivec2(gl_GlobalInvocationID.xy); if (any(greaterThanEqual(q, pc.size))) { return; }
	imageStore(whole, pc.at + q, vec4(texelFetch(piece, q, 0).xy, 0.0, 0.0));
}
