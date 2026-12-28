shader_type spatial;
render_mode sss_mode_skin;
#include "res://shaders/rays.gdshaderinc"
// Skin: the painted face and body, plus pores, uneven colour, a day's dirt and a little sweat.
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic; uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic; uniform sampler2D rough_t : filter_linear_mipmap;
uniform sampler2D pores : hint_normal, filter_linear_mipmap_anisotropic; uniform sampler2D wear : filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0); uniform vec4 glow : source_color = vec4(0.0); uniform float glow_amt = 0.0; uniform float dirt = 0.5; uniform float sss = 0.22;
void fragment() {
	vec3 c = texture(alb, UV).rgb * tint.rgb; vec4 w = texture(wear, UV * 5.0); vec4 w2 = texture(wear, UV * 17.0 + 0.3);
	c *= mix(vec3(1.0), vec3(1.10, 0.90, 0.86), (w.r - 0.5) * 0.9 + 0.12); c *= 0.93 + 0.14 * w2.g;                                          // blotches, ruddiness
	float d = smoothstep(0.50, 0.82, w.g * 0.55 + w2.g * 0.25 + (1.0 - w.r) * 0.28) * dirt; c = mix(c, c * vec3(0.50, 0.42, 0.34) + vec3(0.012, 0.008, 0.005), d);     // grime
	vec2 n = texture(nrm, UV).rg * 2.0 - 1.0; vec2 p = texture(pores, UV * 26.0).rg * 2.0 - 1.0; n += p * 0.40;
	ALBEDO = c; NORMAL_MAP = vec3(clamp(n * 0.5 + 0.5, 0.0, 1.0), 1.0); ROUGHNESS = clamp(texture(rough_t, UV).g + 0.05 + d * 0.25 - (w2.g - 0.5) * 0.12, 0.30, 1.0); SPECULAR = 0.42; SSS_STRENGTH = sss; EMISSION = glow.rgb * glow_amt;
	RAYS
}
