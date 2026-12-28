shader_type spatial;
#include "res://shaders/rays.gdshaderinc"
uniform sampler2D a0 : source_color, filter_linear_mipmap_anisotropic; uniform sampler2D n0 : hint_normal, filter_linear_mipmap_anisotropic; uniform sampler2D o0 : filter_linear_mipmap_anisotropic;
uniform sampler2D a1 : source_color, filter_linear_mipmap_anisotropic; uniform sampler2D n1 : hint_normal, filter_linear_mipmap_anisotropic; uniform sampler2D o1 : filter_linear_mipmap_anisotropic;
uniform sampler2D a2 : source_color, filter_linear_mipmap_anisotropic; uniform sampler2D n2 : hint_normal, filter_linear_mipmap_anisotropic; uniform sampler2D o2 : filter_linear_mipmap_anisotropic;
varying vec2 p;
void vertex() { p = VERTEX.xz; }
void fragment() {
	vec2 u = p * 0.42; vec2 q = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 0.31 + 0.37;
	float m = smoothstep(0.35, 0.65, texture(o0, p * 0.021).b);  // swap between two rotated samplings
	vec3 A0 = mix(texture(a0, u).rgb, texture(a0, q).rgb, m), A1 = mix(texture(a1, u).rgb, texture(a1, q).rgb, m), A2 = mix(texture(a2, u).rgb, texture(a2, q).rgb, m);
	vec3 O0 = mix(texture(o0, u).rgb, texture(o0, q).rgb, m), O1 = mix(texture(o1, u).rgb, texture(o1, q).rgb, m), O2 = mix(texture(o2, u).rgb, texture(o2, q).rgb, m);
	vec3 w = COLOR.rgb + vec3(O0.b, O1.b, O2.b) * 0.55 * step(0.02, COLOR.rgb);
	float top = max(w.r, max(w.g, w.b)) - 0.18; w = max(w - top, 0.0); w /= w.r + w.g + w.b;
	vec3 al = A0 * w.r + A1 * w.g + A2 * w.b; vec3 o = O0 * w.r + O1 * w.g + O2 * w.b;
	float big = texture(o1, p * 0.013).b; al *= mix(0.7, 1.25, big);
	float wet = w.b * smoothstep(0.42, 0.25, O2.b) * 0.8;
	al = mix(al, vec3(dot(al, vec3(0.3, 0.55, 0.15))) * vec3(1.02, 1.0, 0.92), 0.42 * w.r + 0.12);
	ALBEDO = al * (1.0 - wet * 0.45); ROUGHNESS = mix(o.g, 0.28, wet); AO = o.r; AO_LIGHT_AFFECT = 0.3; SPECULAR = 0.35;
	NORMAL_MAP = mix(texture(n0, u), texture(n0, q), m).xyz * w.r + mix(texture(n1, u), texture(n1, q), m).xyz * w.g + mix(texture(n2, u), texture(n2, q), m).xyz * w.b;
	NORMAL_MAP_DEPTH = 1.1;
	RAYS
}
