shader_type spatial;
render_mode cull_disabled;
// Strand hair: soft wrapped diffuse, two highlights running across the strands, light glowing through from behind.
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic; uniform float shine = 0.35; uniform float glow = 0.35;
varying float tip; varying vec3 strand;
void fragment() {
	if (!FRONT_FACING) NORMAL = -NORMAL;
	strand = BINORMAL; tip = 1.0 - UV.y; vec3 c = texture(alb, UV).rgb; ALBEDO = c * vec3(0.44, 0.50, 0.56) * mix(0.5, 1.0, smoothstep(0.0, 0.5, tip));
	ROUGHNESS = 0.6; SPECULAR = 0.12; AO = mix(0.35, 1.0, smoothstep(0.0, 0.55, tip)); BACKLIGHT = c * glow;
}
void light() {
	vec3 t = normalize(strand); vec3 h = normalize(LIGHT + VIEW); float nl = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * clamp((nl + 0.35) / 1.35, 0.0, 1.0) / PI;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 4.0) * glow * 0.35 / PI;
	float a = dot(normalize(t + NORMAL * 0.12), h); float b = dot(normalize(t - NORMAL * 0.16), h);
	float s1 = pow(sqrt(max(0.0, 1.0 - a * a)), 90.0); float s2 = pow(sqrt(max(0.0, 1.0 - b * b)), 22.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * smoothstep(-0.2, 0.4, nl) * (vec3(s1 * 0.012) + ALBEDO * s2 * 0.09) * shine;
}
