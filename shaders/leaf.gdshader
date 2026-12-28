shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
#include "res://shaders/rays.gdshaderinc"
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic, repeat_disable; uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint = vec3(1.0); uniform float sway = 0.05; uniform vec3 trans = vec3(0.55, 0.6, 0.14);
varying float vv;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; float t = TIME * 1.3 + w.x * 0.35 + w.z * 0.27;
	VERTEX += vec3(sin(t), sin(t * 1.7) * 0.4, cos(t * 0.8)) * sway * (0.3 + COLOR.a) + vec3(sin(t * 5.1 + w.y * 3.0)) * sway * 0.12;
	vv = COLOR.r * fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9, 78.2))) * 43758.5) * 0.5 + COLOR.r * 0.6;
}
void fragment() {
	vec4 t = texture(alb, UV); ALPHA = t.a; ALPHA_SCISSOR_THRESHOLD = 0.42;
	ALBEDO = t.rgb * tint * (0.65 + vv * 0.8); NORMAL_MAP = texture(nrm, UV).xyz; NORMAL_MAP_DEPTH = 0.8;
	ROUGHNESS = 0.62; SPECULAR = 0.3; BACKLIGHT = t.rgb * trans * 1.6; AO = COLOR.g; AO_LIGHT_AFFECT = 0.5;
	RAYS
}
