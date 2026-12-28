shader_type spatial;
#include "res://shaders/rays.gdshaderinc"
// The hero's painted weapons, lit as what they're made of: grey is steel, brown is wood or leather.
uniform sampler2D front_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D grain : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wear : filter_linear_mipmap, repeat_enable;
uniform vec3 glow_color : source_color = vec3(1.0, 0.72, 0.35);
uniform float glow = 0.0;
uniform float tint_flash = 0.0;
varying vec3 op; varying vec3 on;
void vertex() { op = VERTEX; on = NORMAL; }
void fragment() {
	vec3 back = max(COLOR.rgb, vec3(0.0));
	back = mix(pow((back + 0.055) / 1.055, vec3(2.4)), back / 12.92, step(back, vec3(0.04045)));
	vec3 c = mix(back, texture(front_tex, UV).rgb, COLOR.a);
	float hi = max(c.r, max(c.g, c.b)), lo = min(c.r, min(c.g, c.b));
	float steel = smoothstep(0.42, 0.22, (hi - lo) / max(hi, 0.02)) * smoothstep(0.03, 0.10, hi);
	vec3 w = pow(abs(on), vec3(4.0)); w /= max(w.x + w.y + w.z, 1e-4); vec3 p = op * 3.0;
	vec3 d = vec3(0.0, texture(grain, p.zy).yx * 2.0 - 1.0) * w.x + vec3(texture(grain, p.xy).xy * 2.0 - 1.0, 0.0) * w.z;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(d, 0.0)).xyz * 0.22);
	vec2 q = w.x > max(w.y, w.z) ? op.zy : (w.y > w.z ? op.xz : op.xy); vec4 a = texture(wear, q * 2.1); vec4 b = texture(wear, q * vec2(9.0, 5.0));
	float dull = smoothstep(0.35, 0.72, a.g * 0.6 + b.g * 0.4); float rust = smoothstep(0.62, 0.80, a.g * 0.5 + (1.0 - a.r) * 0.5) * 0.7;
	ALBEDO = mix(c * 0.42 * (0.65 + 0.6 * b.g), vec3(0.50) * mix(1.0, clamp(dot(c, vec3(0.33)) * 1.6, 0.35, 1.15), 0.6) * mix(0.55, 0.95, dull) * (1.0 - 0.35 * b.b), steel); ALBEDO = mix(ALBEDO, vec3(0.14, 0.065, 0.03) * (0.5 + b.g), rust * steel);
	METALLIC = steel * 0.95 * (1.0 - rust * 0.8); ROUGHNESS = mix(0.78, mix(0.66, 0.50, dull) + b.b * 0.15 + rust * 0.35, steel); SPECULAR = 0.45;
	EMISSION = glow_color * glow * (0.4 + steel) * 1.6 + vec3(tint_flash);
	RAYS
}
