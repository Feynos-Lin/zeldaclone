#[compute]
#version 460
#extension GL_EXT_ray_query : require
// Bounced light and open sky, traced with real rays at half resolution, then averaged over time.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
struct Inst { vec4 alb; uint vbase; uint ibase; uint kind; uint pad; };      // kind 0 solid, 1 leaves (half the rays slip through), 2 people
layout(set = 0, binding = 0) uniform accelerationStructureEXT scene;
layout(set = 0, binding = 1, std430) readonly buffer Insts { Inst inst[]; };
layout(set = 0, binding = 2, std430) readonly buffer Verts { float vert[]; };
layout(set = 0, binding = 3, std430) readonly buffer Idx { uint idx[]; };
layout(set = 0, binding = 4) uniform sampler2D depth_t;
layout(set = 0, binding = 5) uniform sampler2D normal_t;
layout(set = 0, binding = 6) uniform sampler2D hist_t;
layout(set = 0, binding = 7) uniform sampler2D hist_nd;
layout(set = 0, binding = 8, rgba16f) writeonly uniform image2D out_l;
layout(set = 0, binding = 9, rgba16f) writeonly uniform image2D out_nd;
layout(set = 0, binding = 10, std140) uniform P {
	mat4 cam;          // view -> world
	mat4 prev;         // world -> last frame's view
	vec4 proj;         // P00, P11, near, far
	vec4 pproj;        // last frame's P00, P11
	vec4 sun_dir;      // towards the sun; w: rays per pixel
	vec4 sun_col;      // w: longest ray
	vec4 amb;          // w: frame number
	ivec4 n;           // lamps, reset, full width, full height
	vec4 lamp_p[12];   // xyz, range
	vec4 lamp_c[12];
} u;
uint seed;
float rnd() { seed = seed * 747796405u + 2891336453u; uint w = ((seed >> ((seed >> 28u) + 4u)) ^ seed) * 277803737u; w = (w >> 22u) ^ w; return float(w) * (1.0 / 4294967296.0); }
float linz(float d) { return u.proj.z * u.proj.w / (u.proj.z + d * (u.proj.w - u.proj.z)); }
vec3 v3(uint i) { return vec3(vert[i * 3u], vert[i * 3u + 1u], vert[i * 3u + 2u]); }
bool open(vec3 o, vec3 d, float far) {
	rayQueryEXT q; rayQueryInitializeEXT(q, scene, gl_RayFlagsTerminateOnFirstHitEXT | gl_RayFlagsCullBackFacingTrianglesEXT, 0xff, o, 0.02, d, far);
	for (int i = 0; i < 24 && rayQueryProceedEXT(q); i++) if (rnd() < 0.5) rayQueryConfirmIntersectionEXT(q);
	return rayQueryGetIntersectionTypeEXT(q, true) == gl_RayQueryCommittedIntersectionNoneEXT;
}
vec2 oct(vec3 n) { n /= abs(n.x) + abs(n.y) + abs(n.z); return n.z >= 0.0 ? n.xy : (1.0 - abs(n.yx)) * vec2(n.x >= 0.0 ? 1.0 : -1.0, n.y >= 0.0 ? 1.0 : -1.0); }
vec3 unoct(vec2 e) { vec3 v = vec3(e, 1.0 - abs(e.x) - abs(e.y)); if (v.z < 0.0) v.xy = (1.0 - abs(v.yx)) * vec2(v.x >= 0.0 ? 1.0 : -1.0, v.y >= 0.0 ? 1.0 : -1.0); return normalize(v); }
void main() {
	ivec2 p = ivec2(gl_GlobalInvocationID.xy), hs = imageSize(out_l), fs = u.n.zw; if (any(greaterThanEqual(p, hs))) return;
	int f = int(u.amb.w); ivec2 fp = min(p * 2 + ivec2(f & 1, (f >> 1) & 1), fs - 1);
	float d = texelFetch(depth_t, fp, 0).r;
	if (d <= 0.0) { imageStore(out_l, p, vec4(0, 0, 0, 1)); imageStore(out_nd, p, vec4(0, 0, 0, 0)); return; }
	seed = uint(p.x) * 1973u + uint(p.y) * 9277u + uint(f) * 26699u; rnd();
	float z = linz(d); vec2 uv = (vec2(fp) + 0.5) / vec2(fs); vec3 vp = vec3((uv.x * 2.0 - 1.0) / u.proj.x, (1.0 - uv.y * 2.0) / u.proj.y, -1.0) * z;
	vec3 vn = texelFetch(normal_t, fp, 0).xyz * 2.0 - 1.0; vn = length(vn) > 0.1 ? normalize(vn) : vec3(0, 0, 1);
	vec3 wp = (u.cam * vec4(vp, 1.0)).xyz, wn = normalize(mat3(u.cam) * vn); vec3 o = wp + wn * (0.015 + z * 0.0025);
	int rays = int(u.sun_dir.w); vec4 sum = vec4(0.0); float far = u.sun_col.w;
	vec3 t = normalize(abs(wn.y) < 0.9 ? cross(wn, vec3(0, 1, 0)) : cross(wn, vec3(1, 0, 0))), b = cross(wn, t);
	for (int r = 0; r < rays; r++) {
		float a = rnd() * 6.2831853, s = rnd(), q0 = sqrt(s); vec3 dir = normalize(t * cos(a) * q0 + b * sin(a) * q0 + wn * sqrt(max(0.0, 1.0 - s)) + wn * 0.001);
		rayQueryEXT q; rayQueryInitializeEXT(q, scene, gl_RayFlagsCullBackFacingTrianglesEXT, 0xff, o, 0.01, dir, far);
		for (int i = 0; i < 32 && rayQueryProceedEXT(q); i++) if (rnd() < 0.5) rayQueryConfirmIntersectionEXT(q);
		if (rayQueryGetIntersectionTypeEXT(q, true) == gl_RayQueryCommittedIntersectionNoneEXT) { sum.a += 1.0; continue; }
		float ht = rayQueryGetIntersectionTEXT(q, true); Inst I = inst[rayQueryGetIntersectionInstanceCustomIndexEXT(q, true)]; vec3 hp = o + dir * ht, hn;
		if (I.kind == 2u) hn = -dir;
		else {
			uint pr = I.ibase + uint(rayQueryGetIntersectionPrimitiveIndexEXT(q, true)) * 3u; vec3 A = v3(I.vbase + idx[pr]), B = v3(I.vbase + idx[pr + 1u]), C = v3(I.vbase + idx[pr + 2u]);
			hn = normalize(mat3(rayQueryGetIntersectionObjectToWorldEXT(q, true)) * cross(B - A, C - A)); if (dot(hn, dir) > 0.0) hn = -hn;
		}
		vec3 L = u.amb.rgb * (0.35 + 0.35 * max(hn.y, 0.0)); vec3 ho = hp + hn * 0.03; float nl = dot(hn, u.sun_dir.xyz); if (I.kind == 1u) nl = 0.25 + 0.6 * abs(nl);
		if (nl > 0.0 && dot(u.sun_col.rgb, vec3(1.0)) > 0.002 && open(ho, u.sun_dir.xyz, 60.0)) L += u.sun_col.rgb * nl;
		if (u.n.x > 0) {
			int j = min(int(rnd() * float(u.n.x)), u.n.x - 1); vec3 v = u.lamp_p[j].xyz - ho; float dl = length(v); v /= max(dl, 0.001); float x = dl / u.lamp_p[j].w, at = pow(max(0.0, 1.0 - x * x * x * x), 2.0) / max(dl, 0.25), c = max(dot(hn, v), 0.0) * at;
			if (c > 0.0005 && open(ho, v, max(dl - 0.35, 0.03))) L += u.lamp_c[j].rgb * c * float(u.n.x);
		}
		L *= I.alb.rgb; float m = max(L.r, max(L.g, L.b)); if (m > 3.0) L *= 3.0 / m;
		sum.rgb += L; sum.a += smoothstep(far * 0.4, far, ht);
	}
	sum /= float(rays); float count = 1.0;
	vec3 pv = (u.prev * vec4(wp, 1.0)).xyz; vec2 puv = vec2(0.5) + 0.5 * vec2(pv.x * u.pproj.x, -pv.y * u.pproj.y) / max(-pv.z, 0.001);
	if (u.n.y == 0 && all(greaterThan(puv, vec2(0.0))) && all(lessThan(puv, vec2(1.0)))) {
		vec2 g = puv * vec2(hs) - 0.5; ivec2 b0 = ivec2(floor(g)); vec2 fr = g - vec2(b0); vec4 acc = vec4(0.0); float w = 0.0, cn = 0.0;
		for (int i = 0; i < 4; i++) {
			ivec2 c = clamp(b0 + ivec2(i & 1, i >> 1), ivec2(0), hs - 1); vec4 nd = texelFetch(hist_nd, c, 0); float bw = ((i & 1) == 1 ? fr.x : 1.0 - fr.x) * ((i >> 1) == 1 ? fr.y : 1.0 - fr.y);
			if (nd.z <= 0.0 || abs(nd.z + pv.z) > 0.03 * nd.z + 0.03 || dot(unoct(nd.xy), wn) < 0.6) continue;
			acc += texelFetch(hist_t, c, 0) * bw; cn += nd.w * bw; w += bw;
		}
		if (w > 0.05) { count = min(cn / w + 1.0, 24.0); sum = mix(acc / w, sum, 1.0 / count); }
	}
	if (any(isnan(sum)) || any(isinf(sum))) sum = vec4(0, 0, 0, 1);
	imageStore(out_l, p, sum); imageStore(out_nd, p, vec4(oct(wn), z, count));
}
