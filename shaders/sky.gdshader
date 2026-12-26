shader_type sky;
// Gradient sky with sun glow, drifting cloud, stars and Wrenmoor's oversized pale moon.
uniform vec3 top = vec3(0.1, 0.2, 0.5); uniform vec3 horizon = vec3(0.6); uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0); uniform vec3 sun_col = vec3(1.0);
uniform vec3 moon_dir = vec3(0.0, 0.5, 0.8); uniform float night = 0.0; uniform float energy = 1.0;
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float h3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p) { float a = 0.5, s = 0.0; for (int i = 0; i < 5; i++) { s += a * vn(p); p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p; a *= 0.5; } return s; }
void sky() {
	vec3 d = EYEDIR; float y = max(d.y, 0.0); vec3 c = mix(horizon, top, pow(y, 0.42));
	float sd = max(dot(d, normalize(sun_dir)), 0.0);
	c += sun_col * (pow(sd, 6.0) * 0.12 + pow(sd, 48.0) * 0.5) * (0.4 + 0.6 * exp(-y * 3.0));
	c += sun_col * smoothstep(0.99985, 0.99995, sd) * 60.0 * (AT_CUBEMAP_PASS ? 0.0 : 1.0);
	float cl = 0.0;
	if (d.y > 0.02) {
		vec2 q = d.xz / (d.y + 0.12) * 0.9 + vec2(TIME * 0.0035, 0.0); float n = fbm(q); cl = smoothstep(0.46, 0.80, n) * smoothstep(0.02, 0.22, d.y);
		float lit = smoothstep(0.75, 0.42, fbm(q + normalize(sun_dir.xz + 0.001) * 0.12)); vec3 cc = mix(horizon * 0.55 + top * 0.25, horizon * 1.15 + sun_col * 0.35, lit); c = mix(c, cc, cl * 0.75);
	}
	if (night > 0.01) {
		vec3 g = d * 210.0; vec3 id = floor(g); float st = h3(id); float tw = 0.7 + 0.3 * sin(TIME * (1.0 + st * 3.0) + st * 90.0);
		c += vec3(0.85, 0.9, 1.0) * step(0.9972, st) * smoothstep(0.55, 0.1, length(fract(g) - 0.5)) * 1.3 * tw * night * (1.0 - cl) * smoothstep(0.0, 0.25, d.y);
		vec3 m = normalize(moon_dir), u = normalize(cross(vec3(0.0, 1.0, 0.0), m)), v = cross(m, u); vec2 p = vec2(dot(d, u), dot(d, v)) / 0.085; float r = length(p); float md = step(0.0, dot(d, m));
		float disc = smoothstep(1.0, 0.975, r) * md; float cr = fbm(p * 1.7 + 4.0) * 0.6 + fbm(p * 5.0) * 0.25; vec3 mc = vec3(0.92, 0.94, 1.0) * mix(0.55, 1.25, smoothstep(0.25, 0.62, cr)) * (0.55 + 0.45 * sqrt(max(0.0, 1.0 - r * r)));
		c = mix(c, mc * 1.9, disc * night * (1.0 - cl * 0.55));
		c += vec3(0.35, 0.45, 0.7) * (0.10 / (1.0 + pow(max(r - 0.9, 0.0), 2.0) * 2.5)) * night * md;
	}
	if (d.y < 0.0) c = mix(c, horizon * 0.25, clamp(-d.y * 4.0, 0.0, 1.0));
	COLOR = c * energy;
}
