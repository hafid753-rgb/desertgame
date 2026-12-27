// Inverted-hull outline, used as next_pass of the toon materials.
// Adapted from GDQuest godot-shaders (outline3D.gdshader), MIT licence:
// https://github.com/gdquest-demos/godot-shaders
//
// The hull goes out along the normals, but never towards the eye. Where a move
// shears the cloth, a face can be turned away from the eye while its normals
// still point at it: there the hull came out in front of the robe and covered
// it in black (whole flaps in a deep blow, scratches in the folds). Without
// that part of the way, and set a few millimetres farther back along the line
// of sight, it stays behind the cloth it belongs to. A step along the line of
// sight moves nothing in the picture: the outline itself stays as it was.
#ifdef PRESSED
#include "res://game/shaders/lies_on_cloth.gdshaderinc"
#endif

uniform float thickness = 0.012;
uniform vec4 outline_color : source_color = vec4(0.14, 0.08, 0.07, 1.0);
const float BEHIND = 0.005;

void vertex() {
	if (IN_SHADOW_PASS) {
		VERTEX = vec3(0.0);           // (the thing itself throws the shadow already)
	} else {
		vec3 n = NORMAL;
#ifdef PRESSED
		vec3 p = (MODEL_MATRIX * vec4(pressed(VERTEX, n), 1.0)).xyz;
#else
		vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#endif
		n = normalize(MODEL_NORMAL_MATRIX * n);
		vec3 eye = normalize(CAMERA_POSITION_WORLD - p);
		n -= eye * max(dot(n, eye), 0.0);
		p += (n * thickness - eye * BEHIND) * length(MODEL_MATRIX[0].xyz);
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	}
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
