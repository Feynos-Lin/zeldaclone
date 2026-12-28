shader_type spatial;
#include "res://shaders/rays.gdshaderinc"
// World surfaces. use_tri: world triplanar; otherwise mesh UVs in metres.
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float scale = 0.5; uniform float bump = 1.0; uniform bool use_tri = false; uniform vec3 tint = vec3(1.0);
uniform float moss = 0.0;   // greener on upward faces
varying vec3 wp; varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize(mat3(MODEL_MATRIX) * NORMAL); }
void fragment() {
	vec3 a, o, n; 
	if (use_tri) {
		vec3 w = pow(abs(wn), vec3(5.0)); w /= max(w.x + w.y + w.z, 1e-5); vec3 p = wp * scale;
		a = texture(alb, p.zy).rgb * w.x + texture(alb, p.xz).rgb * w.y + texture(alb, p.xy).rgb * w.z;
		o = texture(orm, p.zy).rgb * w.x + texture(orm, p.xz).rgb * w.y + texture(orm, p.xy).rgb * w.z;
		vec2 nx = texture(nrm, p.zy).xy * 2.0 - 1.0, ny = texture(nrm, p.xz).xy * 2.0 - 1.0, nz = texture(nrm, p.xy).xy * 2.0 - 1.0;
		vec3 d = vec3(0.0, -nx.y, nx.x) * w.x + vec3(ny.x, 0.0, -ny.y) * w.y + vec3(nz.x, -nz.y, 0.0) * w.z;
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wn + d * bump), 0.0)).xyz) * (FRONT_FACING ? 1.0 : -1.0);
	} else {
		vec2 u = UV * scale; a = texture(alb, u).rgb; o = texture(orm, u).rgb; NORMAL_MAP = texture(nrm, u).xyz; NORMAL_MAP_DEPTH = bump;
	}
	// large-scale variation hides tiling
	float v = texture(orm, wp.xz * 0.043 + wp.y * 0.031).b;
	a *= tint * mix(0.72, 1.18, v);
	float patches = texture(orm, wp.xz * 0.11 + wp.y * 0.07).b * 0.65 + texture(orm, wp.zx * 0.31).b * 0.35;
	float up = smoothstep(0.42, 0.95, wn.y + (patches - 0.5) * 1.5 + (o.b - 0.5) * 0.25) * moss;
	// rain has streaked the steep faces
	float streak = texture(orm, vec2((wp.x + wp.z) * 0.23, wp.y * 0.025)).b; a *= mix(1.0, mix(0.62, 1.12, streak), use_tri ? (1.0 - abs(wn.y)) * 0.8 : 0.0);
	a = mix(a, vec3(0.045, 0.062, 0.014) * (0.5 + o.b), up);
	ALBEDO = a; ROUGHNESS = clamp(o.g, 0.3, 1.0); AO = o.r; AO_LIGHT_AFFECT = 0.35; SPECULAR = 0.35;
	RAYS
}
