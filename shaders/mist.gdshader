shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float strength = 1.0; uniform vec3 tint : source_color = vec3(0.72, 0.78, 0.80);
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p) { float a = 0.5, s = 0.0; for (int i = 0; i < 4; i++) { s += a * n(p); p = p * 2.03 + 7.1; a *= 0.5; } return s; }
void fragment() {
	vec2 p = UV * vec2(3.0, 2.2); float w = fbm(p + vec2(TIME * 0.07, TIME * 0.11) + fbm(p * 1.7 - TIME * 0.05) * 1.3);
	vec2 q = (UV - vec2(0.5, 1.0)) * vec2(2.0, 1.0); float e = smoothstep(1.0, 0.62, length(q) + (w - 0.5) * 0.25);
	ALBEDO = tint * mix(0.10, 0.62, w); ALPHA = clamp((0.55 + w * 0.7) * e, 0.0, 0.96) * strength;
}
