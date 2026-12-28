#[compute]
#version 450
// Half resolution to full, taking only from neighbours on the same surface.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 0) uniform sampler2D src;
layout(set = 0, binding = 1) uniform sampler2D nd_t;
layout(set = 0, binding = 2, rgba16f) writeonly uniform image2D dst;
layout(set = 0, binding = 3) uniform sampler2D depth_t;
layout(push_constant) uniform PC { int stride; float near, far, p2; } pc;
void main() {
	ivec2 p = ivec2(gl_GlobalInvocationID.xy), s = imageSize(dst), hs = textureSize(src, 0); if (any(greaterThanEqual(p, s))) return;
	float d = texelFetch(depth_t, p, 0).r; if (d <= 0.0) { imageStore(dst, p, vec4(0, 0, 0, 1)); return; }
	float z = pc.near * pc.far / (pc.near + d * (pc.far - pc.near)); vec2 g = (vec2(p) + 0.5) * 0.5 - 0.5; ivec2 b = ivec2(floor(g)); vec4 a = vec4(0.0), best = vec4(0, 0, 0, 1); float w = 0.0, bd = 1e9;
	for (int y = -1; y <= 2; y++) for (int x = -1; x <= 2; x++) {
		ivec2 q = clamp(b + ivec2(x, y), ivec2(0), hs - 1); float m = texelFetch(nd_t, q, 0).z; if (m <= 0.0) continue; float dz = abs(m - z); vec4 v = texelFetch(src, q, 0); if (dz < bd) { bd = dz; best = v; }
		vec2 o = vec2(b + ivec2(x, y)) - g; float e = exp(-dot(o, o) * 1.1) * exp(-dz / (0.008 * z + 0.01)); a += v * e; w += e;
	}
	imageStore(dst, p, w > 0.02 ? a / w : best);
}
