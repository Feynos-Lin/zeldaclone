shader_type spatial;
#include "res://shaders/rays.gdshaderinc"
// Stands in for the engine's own simple material where ray-traced light has to reach it.
uniform vec4 col : source_color = vec4(1.0); uniform sampler2D alb : source_color, hint_default_white, filter_linear_mipmap_anisotropic; uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic; uniform sampler2D rough_t : hint_default_white, filter_linear_mipmap;
uniform float rough = 1.0; uniform float metal = 0.0; uniform float spec = 0.5; uniform float bump = 1.0; uniform bool painted = false; uniform vec3 uv_s = vec3(1.0); uniform vec4 rough_ch = vec4(0.0, 1.0, 0.0, 0.0);
void fragment() {
	vec2 u = UV * uv_s.xy; vec3 c = texture(alb, u).rgb * col.rgb; if (painted) c *= COLOR.rgb;
	ALBEDO = c; ROUGHNESS = rough * dot(texture(rough_t, u), rough_ch); METALLIC = metal; SPECULAR = spec; NORMAL_MAP = texture(nrm, u).xyz; NORMAL_MAP_DEPTH = bump;
	RAYS
}
