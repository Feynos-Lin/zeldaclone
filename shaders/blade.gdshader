shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/rays.gdshaderinc"
uniform vec3 root = vec3(0.022, 0.035, 0.008); uniform vec3 tip = vec3(0.13, 0.175, 0.045); uniform vec3 dry = vec3(0.24, 0.19, 0.08); uniform float sway = 0.05; uniform float dryness = 0.16;
varying float r;
void vertex() {
	vec3 w = MODEL_MATRIX[3].xyz; r = fract(sin(dot(w.xz + COLOR.r * 3.1, vec2(12.9, 78.2))) * 43758.5);
	float t = TIME * 1.6 + w.x * 0.5 + w.z * 0.4; VERTEX.xz += vec2(sin(t) + 0.4 * sin(t * 2.7), cos(t * 0.8)) * sway * UV.y * UV.y;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.55));
}
void fragment() {
	float y = clamp(UV.y, 0.0, 1.0);   // extrapolated UVs must not reach pow()
	vec3 c = mix(root, mix(tip, dry, step(1.0 - dryness, r)), pow(y, 0.8)) * (0.7 + 0.6 * fract(r * 7.3));
	c *= 0.86 + 0.14 * cos((UV.x - 0.5) * 12.0); ALBEDO = c; ROUGHNESS = 0.5; SPECULAR = 0.3; BACKLIGHT = c * vec3(0.9, 1.0, 0.35); AO = 0.35 + 0.65 * y; AO_LIGHT_AFFECT = 0.5;
	RAYS
}
