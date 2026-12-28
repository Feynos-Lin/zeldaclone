shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/rays.gdshaderinc"
// Animal fur and feathers: the colour is baked per strand, darker at the root (UV.y = 1).
varying vec3 strand;
void vertex() { VERTEX += vec3(sin(TIME * 1.7 + VERTEX.z * 9.0), 0.0, cos(TIME * 1.3 + VERTEX.x * 11.0)) * 0.0009 * (1.0 - UV.y); }
void fragment() {
	if (!FRONT_FACING) NORMAL = -NORMAL;
	strand = BINORMAL; ALBEDO = COLOR.rgb; ROUGHNESS = 0.75; SPECULAR = 0.12; AO = mix(1.0, 0.45, UV.y); BACKLIGHT = COLOR.rgb * 0.25;
	RAYS
}
void light() {
	vec3 t = normalize(strand + NORMAL * 0.1); vec3 h = normalize(LIGHT + VIEW); float nl = dot(NORMAL, LIGHT); float a = dot(t, h);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * clamp((nl + 0.3) / 1.3, 0.0, 1.0) / PI;
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * smoothstep(-0.2, 0.4, nl) * pow(sqrt(max(0.0, 1.0 - a * a)), 24.0) * (ALBEDO * 0.10 + 0.004);
}
