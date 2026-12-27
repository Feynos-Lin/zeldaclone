shader_type spatial;
render_mode cull_disabled;
// Strand hair: soft wrapped diffuse, two highlights running across the strands, light glowing through from behind.
// It moves: scripts/hair.gd swings a ring of springs around the head, and every strand follows the nearest two,
// the root not at all and the tip the most.
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic; uniform float shine = 0.35; uniform float glow = 0.35;
uniform mat4 head_inv = mat4(1.0); uniform vec3 sway[12]; uniform float hang = 0.0; uniform float reach = 0.10;
varying float tip; varying vec3 strand;
void vertex() {
	if (hang > 0.0) {
		vec3 q = (head_inv * vec4(VERTEX, 1.0)).xyz;
		float a = (atan(q.x, q.z) / TAU + 0.5) * 12.0; int i = int(floor(a)) % 12; float f = fract(a);
		vec3 d = mix(sway[i], sway[(i + 1) % 12], f * f * (3.0 - 2.0 * f));
		float t = 1.0 - UV.y; float own = 0.78 + 0.44 * fract(UV.x * 37.0);           // no two strands move quite alike
		d *= t * t * (1.6 - 0.6 * t) * own * hang;
		d -= NORMAL * min(dot(d, NORMAL), 0.0) * 0.92;                                    // it can't go into the head
		float l = length(d); float r = reach * t; VERTEX += d - normalize(NORMAL + vec3(0.0, 1e-4, 0.0)) * l * l * 0.8 / max(r, 0.01) * 0.25;
	}
}
void fragment() {
	if (!FRONT_FACING) NORMAL = -NORMAL;
	strand = BINORMAL; tip = 1.0 - UV.y; vec3 c = texture(alb, UV).rgb; ALBEDO = c * vec3(0.235, 0.300, 0.370) * mix(0.5, 1.0, smoothstep(0.0, 0.5, tip));
	ROUGHNESS = 0.6; SPECULAR = 0.05; AO = mix(0.35, 1.0, smoothstep(0.0, 0.55, tip)); BACKLIGHT = c * glow * 0.6;
}
void light() {
	vec3 t = normalize(strand); vec3 h = normalize(LIGHT + VIEW); float nl = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * clamp((nl + 0.35) / 1.35, 0.0, 1.0) / PI;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 4.0) * glow * 0.35 / PI;
	float a = dot(normalize(t + NORMAL * 0.12), h); float b = dot(normalize(t - NORMAL * 0.16), h);
	float s1 = pow(sqrt(max(0.0, 1.0 - a * a)), 90.0); float s2 = pow(sqrt(max(0.0, 1.0 - b * b)), 22.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * smoothstep(-0.2, 0.4, nl) * ((ALBEDO * 0.7 + 0.03) * s1 * 0.06 + ALBEDO * s2 * 0.09) * shine;
}
