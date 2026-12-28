#[compute]
#version 450
// Smooths the traced light along surfaces, never across edges.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 0) uniform sampler2D src;
layout(set = 0, binding = 1) uniform sampler2D nd_t;
layout(set = 0, binding = 2, rgba16f) writeonly uniform image2D dst;
layout(push_constant) uniform PC { int stride; float p0, p1, p2; } pc;
vec3 unoct(vec2 e) { vec3 v = vec3(e, 1.0 - abs(e.x) - abs(e.y)); if (v.z < 0.0) v.xy = (1.0 - abs(v.yx)) * vec2(v.x >= 0.0 ? 1.0 : -1.0, v.y >= 0.0 ? 1.0 : -1.0); return normalize(v); }
void main() {
	ivec2 p = ivec2(gl_GlobalInvocationID.xy), s = imageSize(dst); if (any(greaterThanEqual(p, s))) return;
	vec4 c = texelFetch(src, p, 0), nd = texelFetch(nd_t, p, 0); if (nd.z <= 0.0) { imageStore(dst, p, c); return; }
	vec3 n = unoct(nd.xy); float w = 1.0, young = 1.0 + 6.0 / nd.w; vec4 a = c; const float k[3] = float[](1.0, 0.6, 0.2);
	for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) {
		if (x == 0 && y == 0) continue; ivec2 q = p + ivec2(x, y) * pc.stride; if (any(lessThan(q, ivec2(0))) || any(greaterThanEqual(q, s))) continue;
		vec4 m = texelFetch(nd_t, q, 0); if (m.z <= 0.0) continue; float dz = abs(m.z - nd.z) / (0.012 * nd.z * float(pc.stride) + 0.02);
		vec4 v = texelFetch(src, q, 0); float e = k[abs(x)] * k[abs(y)] * exp(-dz) * pow(max(dot(n, unoct(m.xy)), 0.0), 12.0) * exp(-abs(v.a - c.a) * 2.5 / young); a += v * e; w += e;
	}
	imageStore(dst, p, a / w);
}
