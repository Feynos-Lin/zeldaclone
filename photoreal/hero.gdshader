shader_type spatial;
// The painted hero sculpt under physically based light, with fine cloth/skin relief.
uniform sampler2D front_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable; uniform sampler2D detail : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 op; varying vec3 on;
void vertex() { op = VERTEX; on = NORMAL; }
void fragment() {
	vec3 back = pow((max(COLOR.rgb, 0.0) + 0.055) / 1.055, vec3(2.4)); vec3 c = mix(back, texture(front_tex, UV).rgb, COLOR.a);
	float skin = smoothstep(0.62, 0.8, c.r / (c.g + c.b + 0.001)) * step(0.2, c.r);
	vec3 w = pow(abs(on), vec3(4.0)); w /= w.x + w.y + w.z; vec3 p = op * 3.2;
	vec3 d = vec3(0.0, texture(detail, p.zy).yx * 2.0 - 1.0) * w.x + vec3(texture(detail, p.xy).xy * 2.0 - 1.0, 0.0) * w.z;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(d, 0.0)).xyz * mix(0.35, 0.08, skin));
	ALBEDO = c * 0.95; ROUGHNESS = mix(0.85, 0.48, skin); SPECULAR = 0.4; SSS_STRENGTH = skin * 0.25;
}
