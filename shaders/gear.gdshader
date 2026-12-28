shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/rays.gdshaderinc"
// Everything people wear. The weave, hide or steel tiles over it; on top come the things that make clothes look lived in:
// creases where the body bends (UV2.x), fading, stains, scuffs, and mud that climbs from the ground (UV2.y is height).
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic; uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic; uniform sampler2D rme : filter_linear_mipmap;
uniform sampler2D wear : filter_linear_mipmap; uniform sampler2D crease : hint_default_black, filter_linear_mipmap_anisotropic;
uniform float tile = 0.15; uniform int kind = 0;           // 0 cloth, 1 leather, 2 metal, 3 wood and rope
uniform vec4 tint : source_color = vec4(1.0); uniform vec4 glow : source_color = vec4(0.0); uniform float glow_amt = 0.0; uniform float dirt = 1.0; uniform float size = 1.0;
varying float bend; varying float high;
void vertex() { bend = UV2.x; high = 1.0 - UV2.y; }       // glTF stores V upside down
void fragment() {
	vec2 m = UV * tile;                                        // metres across the cloth
	vec4 w = texture(wear, m * 1.05); vec4 w2 = texture(wear, m * 3.7 + 0.37);
	vec3 c = texture(alb, UV).rgb * COLOR.rgb * tint.rgb; vec3 r = texture(rme, UV).rgb; float rough = r.g; float metal = r.b;
	vec2 n = texture(nrm, UV).rg * 2.0 - 1.0; float ao = 1.0;
	float lum = dot(c, vec3(0.3, 0.59, 0.11));
	if (kind <= 1) {
		vec4 k = texture(crease, m * vec2(3.1, 5.2)); vec4 k2 = texture(crease, m.yx * vec2(1.5, 1.2) + 0.2);
		float s = (kind == 0 ? 1.0 : 0.55) * (0.25 + 0.95 * bend);
		n = n * (kind == 0 ? 0.9 : 1.0) + (k.rg * 2.0 - 1.0) * s * 0.62 + (k2.rg * 2.0 - 1.0) * s * 0.50;
		ao = 1.0 - clamp(0.35 - k.a, 0.0, 0.35) * s * 0.55; c *= 1.0 + (k.a - 0.25) * 0.22 * s;      // rubbed on the ridges, dark between them
		c = mix(c, vec3(lum) * vec3(1.08, 1.04, 0.96) * 1.22, smoothstep(0.52, 0.86, w.r) * (kind == 0 ? 0.42 : 0.22));      // sun-faded
		c *= mix(1.0, 0.58, smoothstep(0.54, 0.24, w.r * 0.65 + w2.g * 0.35) * 0.95);                    // old stains
		c *= 0.86 + 0.28 * w2.g;
	}
	if (kind == 1) { float sc = w2.b * 0.75 + texture(wear, m * 8.0).b * 0.5; c = mix(c, vec3(lum) * vec3(1.7, 1.45, 1.15) + 0.015, clamp(sc, 0.0, 1.0) * 0.42); rough = clamp(rough - 0.10 * smoothstep(0.5, 0.8, w.g) + sc * 0.15, 0.3, 1.0); }
	if (kind == 2) {
		float t = smoothstep(0.40, 0.70, w2.g * 0.6 + w.r * 0.4); c *= mix(vec3(0.50, 0.47, 0.43), vec3(0.92), t); rough = clamp(rough + 0.16 * (1.0 - t) + w2.b * 0.12, 0.26, 0.95);
		float ru = smoothstep(0.60, 0.80, w.g * 0.55 + (1.0 - w.r) * 0.45); c = mix(c, vec3(0.16, 0.075, 0.035) * (0.6 + 0.8 * w2.g), ru * 0.75 * dirt); metal *= 1.0 - ru * 0.7 * dirt; rough = mix(rough, 0.9, ru * dirt);
	}
	// mud: solid at the boots, spatter towards the knee, dust above
	float line = high / size - (0.10 + (w.r - 0.5) * 0.34 + (w2.g - 0.5) * 0.20); float mud = smoothstep(0.24, -0.06, line) * dirt; float spat = smoothstep(0.68, 0.76, texture(wear, m * 5.3).g) * smoothstep(0.85, 0.15, high / size) * dirt;
	mud = clamp(mud * (0.45 + 0.75 * w2.g) + spat * 0.75, 0.0, 0.94); c = mix(c, vec3(0.115, 0.082, 0.055) * (0.65 + 0.7 * w2.g), mud); rough = mix(rough, 0.93, mud); metal *= 1.0 - mud; n *= 1.0 - 0.35 * mud;
	ALBEDO = c; ROUGHNESS = rough; METALLIC = metal; SPECULAR = kind == 0 ? 0.22 : 0.42; NORMAL_MAP = vec3(clamp(n * 0.5 + 0.5, 0.0, 1.0), 1.0); NORMAL_MAP_DEPTH = 1.0; AO = ao; AO_LIGHT_AFFECT = 0.35;
	if (kind == 0) { RIM = 0.10; RIM_TINT = 0.95; }
	EMISSION = glow.rgb * glow_amt;
	RAYS
}
