"""Procedural PBR materials for the photoreal test scene (all tile seamlessly).
Usage: make_materials.py <out dir>
Each material: <name>_a.jpg albedo (sRGB), <name>_n.png normal (OpenGL), <name>_r.png R=AO G=roughness B=height.
Foliage cards: leaves_card / fern_card / pine_card with alpha."""
import sys, numpy as np, cv2
OUT = sys.argv[1]; S = 2048
rng = np.random.default_rng(5)

def noise(beta, lo=1, hi=S // 2, sx=1.0, sy=1.0, seed=0, n=S):
    r = np.random.default_rng(seed)
    fy = np.fft.fftfreq(n)[:, None] * n * sy; fx = np.fft.rfftfreq(n)[None] * n * sx
    f = np.hypot(fx, fy); f[0, 0] = 1
    amp = np.where((f >= lo) & (f <= hi), f ** (-beta), 0).astype(np.float32)
    ph = r.uniform(0, 2 * np.pi, amp.shape).astype(np.float32)
    v = np.fft.irfft2(amp * np.exp(1j * ph), s=(n, n)).astype(np.float32)
    return (v - v.mean()) / v.std()

def st(x, a, b): 
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def mix(a, b, t): return a + (b - a) * t[..., None]
def C(*c): return np.array(c, np.float32)
def wblur(x, s):
    p = int(s * 3) + 1
    return cv2.GaussianBlur(cv2.copyMakeBorder(x, p, p, p, p, cv2.BORDER_WRAP), (0, 0), s)[p:-p, p:-p]

def save(name, alb, h, rough, nstr):
    """h in texels of relief; nstr scales it."""
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * .5 * nstr; gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * .5 * nstr
    nz = 1 / np.sqrt(gx * gx + gy * gy + 1)
    n = np.stack([-gx * nz, gy * nz, nz], -1) * .5 + .5
    ao = np.clip(1 - np.maximum(0, wblur(h, 14) - h) * .10 - np.maximum(0, wblur(h, 4) - h) * .12, .15, 1)
    hn = (h - h.min()) / (np.ptp(h) + 1e-6)
    alb = np.clip(alb * (0.55 + 0.45 * ao[..., None]), 0, 1) ** .8   # lift to measured real-world albedo levels
    cv2.imwrite(f'{OUT}/{name}_a.jpg', (alb[..., ::-1] * 255).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 92])
    cv2.imwrite(f'{OUT}/{name}_n.png', (n[..., ::-1] * 255).astype(np.uint8))
    cv2.imwrite(f'{OUT}/{name}_r.png', (np.clip(np.stack([hn, rough, ao], -1), 0, 1) * 255).astype(np.uint8))
    print(name, flush=True)

def stamp(alb, h, sprite, sh, a, cx, cy, ang, sc, tint, lift):
    """Composite one sprite (rgb, relief, alpha) with wrap-around."""
    k = sprite.shape[0]; r = int(k * sc * .75) + 2
    M = cv2.getRotationMatrix2D((k / 2, k / 2), ang, sc); M[:, 2] += r - k / 2
    d = (2 * r, 2 * r)
    A = cv2.warpAffine(a, M, d, flags=cv2.INTER_AREA); 
    if A.max() < .3: return
    RGB = cv2.warpAffine(sprite, M, d); HH = cv2.warpAffine(sh, M, d)
    ys = np.arange(cy - r, cy + r) % S; xs = np.arange(cx - r, cx + r) % S; ix = np.ix_(ys, xs)
    base = h[ix]; bed = cv2.GaussianBlur(base, (0, 0), 6)
    A3 = A[..., None]
    alb[ix] = alb[ix] * (1 - A3) + RGB * tint * A3
    h[ix] = base * (1 - A) + (bed + lift + HH * sc) * A
    # contact shadow around it
    sh2 = cv2.GaussianBlur(A, (0, 0), 3) * (1 - A) * .35
    alb[ix] *= (1 - sh2)[..., None]

def leaf_sprite(kind, k=128):
    y, x = np.mgrid[0:k, 0:k].astype(np.float32); u = (x - k / 2) / (k / 2); v = (y - k / 2) / (k / 2)
    t = np.clip((v + .92) / 1.84, 0, 1); sp = lambda q: np.maximum(np.sin(np.pi * q), 0)
    w = {'beech': .50 * sp(t ** .85) ** .8, 'oak': (.46 * sp(t ** .75) ** .8) * (1 + .26 * np.sin(t * 27)), 'thin': .2 * sp(t) ** .7}[kind]
    inside = (w - np.abs(u)); a = np.clip(inside * k / 2 + .5, 0, 1) * (t > 0) * (t < 1)
    stem = (np.abs(u) < .022) & (v > .8); a = np.maximum(a, stem.astype(np.float32))
    vein = np.exp(-(u / .022) ** 2) + .7 * np.exp(-((np.sin((t * 9 + np.abs(u) * 2.6) * np.pi)) / .16) ** 2) * (np.abs(u) < w)
    curl = (u * u) * 9 + np.sin(t * 5) * 2.0
    rgb = np.stack([.8 + .3 * vein, .8 + .28 * vein, .8 + .2 * vein], -1) * (1 - .25 * np.exp(-inside * 14))[..., None]
    return rgb.astype(np.float32), (curl - vein * .8).astype(np.float32), a.astype(np.float32)
SPR = [leaf_sprite('beech'), leaf_sprite('oak'), leaf_sprite('thin')]
def twig(k=160):
    y, x = np.mgrid[0:k, 0:k].astype(np.float32); u = (x - k / 2 - 6 * np.sin(y / 23)) ; r = 3.2 + np.sin(y / 9) * .5
    a = np.clip(r - np.abs(u) + .5, 0, 1) * (np.abs(y - k / 2) < k * .47)
    hh = np.sqrt(np.clip(r * r - u * u, 0, None)) * 1.2
    return np.repeat((.75 + .1 * hh)[..., None], 3, 2).astype(np.float32), hh.astype(np.float32), a.astype(np.float32)
TW = twig()
def scatter(alb, h, n, sprites, cols, smin, smax, lift):
    for _ in range(n):
        sp = sprites[rng.integers(len(sprites))]; c = cols[rng.integers(len(cols))] * rng.uniform(.7, 1.2)
        stamp(alb, h, *sp, rng.integers(S), rng.integers(S), rng.uniform(0, 360), rng.uniform(smin, smax), c, lift)
def pebbles(alb, h, n, rmin, rmax):
    for _ in range(n):
        k = 64; y, x = np.mgrid[0:k, 0:k].astype(np.float32); X = (x - 32) / 30; Y = (y - 32) / (30 * rng.uniform(.6, 1))
        ang = np.arctan2(Y, X); rr = np.hypot(X, Y) * (1 + .12 * np.sin(ang * 3 + rng.uniform(0, 6)) + .06 * np.sin(ang * 5 + rng.uniform(0, 6)))
        a = np.clip((1 - rr) * 14, 0, 1); hh = np.sqrt(np.clip(1 - rr * rr, 0, 1)) * 14
        g = rng.uniform(.75, 1.05); sp = np.full((k, k, 3), g, np.float32) * (1 + .06 * rng.standard_normal((k, k, 1)).astype(np.float32))
        r = rmin * (rmax / rmin) ** (rng.random() ** 2)
        stamp(alb, h, sp, hh.astype(np.float32), a.astype(np.float32), rng.integers(S), rng.integers(S), rng.uniform(0, 360), r / 30, C(*[(.36, .33, .30), (.42, .38, .32), (.28, .27, .27)][rng.integers(3)]), .4)
def voro(n, seed, jx=1., jy=1.):
    """Tileable F1/F2 distances and cell ids."""
    r = np.random.default_rng(seed); from scipy.spatial import cKDTree
    p = r.random((n, 2)); 
    for _ in range(3):   # relax a little
        t = np.concatenate([p + [i, j] for i in (-1, 0, 1) for j in (-1, 0, 1)]); q = r.random((60000, 2)); _, i = cKDTree(t).query(q); i %= n
        p = np.stack([np.bincount(i, q[:, 0], n), np.bincount(i, q[:, 1], n)], 1) / np.maximum(np.bincount(i, minlength=n), 1)[:, None] * .5 + p * .5
    t = np.concatenate([p + [i, j] for i in (-1, 0, 1) for j in (-1, 0, 1)]) * [jx, jy]
    g = (np.arange(S // 2) + .5) / (S // 2); wx = noise(1.8, 2, 60, seed=seed + 1)[::2, ::2] * .006; wy = noise(1.8, 2, 60, seed=seed + 2)[::2, ::2] * .006
    Q = np.stack([(g[None] + wx) * jx, (g[:, None] + wy) * jy], -1).reshape(-1, 2)
    dd, ii = cKDTree(t).query(Q, k=2, workers=-1); m = S // 2
    up = lambda a, f=cv2.INTER_LINEAR: cv2.resize(a.reshape(m, m).astype(np.float32), (S, S), interpolation=f)
    return up(dd[:, 0]), up(dd[:, 1]), up(ii[:, 0] % n, cv2.INTER_NEAREST).astype(int)

fine = noise(.6, 60, seed=1); mid = noise(1.3, 8, 200, seed=2); big = noise(1.6, 1, 12, seed=3)
# ---- forest floor
h = mid * 3 + fine * 1.0; alb = mix(C(.13, .088, .058), C(.21, .15, .10), st(mid + fine * .5, -1.5, 1.5))
scatter(alb, h, 500, [TW], [C(.24, .17, .12), C(.3, .25, .2)], .3, 1.0, 1.0)
scatter(alb, h, 6500, SPR, [C(.36, .20, .09), C(.28, .15, .075), C(.42, .28, .13), C(.22, .125, .07), C(.33, .16, .07), C(.30, .23, .15)], .38, .85, .9)
scatter(alb, h, 160, [TW], [C(.27, .2, .15)], .4, 1.2, 1.5)
save('floor', alb, h, .78 + fine * .04, .55)
# ---- mossy turf
h = mid * 4 + fine * 2; alb = mix(C(.075, .10, .03), C(.16, .19, .06), st(mid + fine * .7, -1.6, 1.8))
scatter(alb, h, 9000, [SPR[2]], [C(.15, .22, .06), C(.2, .27, .08), C(.12, .18, .05), C(.3, .3, .13)], .22, .6, .8)
scatter(alb, h, 350, SPR[:2], [C(.36, .21, .1), C(.42, .3, .14)], .3, .65, 1.)
save('turf', alb, h, .85 + fine * .03, .5)
# ---- trodden dirt path
h = big * 3 + mid * 2.2 + fine * .7; alb = mix(C(.20, .145, .10), C(.33, .25, .175), st(big * .6 + mid * .6 + fine * .3, -1.6, 1.6))
pebbles(alb, h, 2600, 3, 26); scatter(alb, h, 260, SPR[:2] + [TW], [C(.34, .2, .1), C(.28, .2, .13)], .25, .6, .7)
save('path', alb, h, .82 - st(big, .5, 2) * .25 + fine * .04, .6)
# ---- bark: stretched plates with deep fissures
f1, f2, cid = voro(420, 11, 1.0, .22); e = f2 - f1 + noise(1.1, 20, 400, 1, .4, seed=15) * .0012; r2 = noise(1.1, 4, 400, 1, .22, seed=12)
plate = st(e, .0, .009); h = plate * 20 + r2 * 2.4 * plate + noise(.7, 60, 1000, 1, .3, seed=13) * 1.2
alb = mix(C(.075, .055, .042), C(.36, .30, .245), plate * np.clip(.72 + r2 * .16, .2, 1.2)); moss = st(noise(1.7, 1, 40, seed=14) + mid * .4, .9, 2.0) * plate
alb = mix(alb, C(.17, .20, .08), moss * .65); save('bark', alb, h, .88 + fine * .03, .75)
# ---- rubble stone wall
f1, f2, cid = voro(110, 21, 1.0, 1.35); e = f2 - f1; r = np.random.default_rng(4); tone = r.uniform(.72, 1.2, 110)[cid]; warm = r.uniform(0, 1, 110)[cid]
stn = st(e + noise(1.2, 10, 300, seed=23) * .0016, .005, .017); face = noise(1.4, 6, 300, seed=22)
h = stn * 26 + face * 2.6 * stn + fine * 1.0 + (r.uniform(-4, 4, 110)[cid]) * stn; col = mix(C(.31, .31, .30), C(.42, .37, .30), warm) * (tone * (1 + face * .10 + fine * .06))[..., None]
alb = mix(C(.34, .30, .25) * (1 + fine * .08)[..., None], col, stn); alb = mix(alb, C(.15, .18, .08), st(big + face * .5, 1.0, 2.4) * .7); save('stone', alb, h, .84 + face * .04, .6)
# ---- bare rock with lichen and moss
rk = noise(1.5, 3, 400, seed=24); ck = 1 - st(np.abs(noise(1.35, 3, 60, seed=25)), 0, .05)
h = rk * 5 + fine - ck * 9; alb = mix(C(.25, .245, .235), C(.44, .425, .40), st(rk + fine * .3, -1.8, 1.8)); alb = mix(alb, C(.47, .47, .38), st(noise(1.0, 10, 80, seed=26), 1.3, 1.9) * .6)
alb = mix(alb, C(.14, .18, .06), st(noise(1.6, 2, 60, seed=27) + mid * .3, .5, 1.5) * .8); alb = mix(alb, C(.1, .09, .08), ck * .7); save('rock', alb, h, .85 + fine * .03, .6)
# ---- aged lime plaster
tr = noise(1.5, 5, 200, 1, 1, seed=31); cr = np.abs(noise(1.25, 3, 90, seed=32)); crack = 1 - st(cr, .0, .022); crack *= st(big, .2, 1.2)
h = tr * 1.8 + fine * .45 - crack * 5; alb = mix(C(.60, .54, .44), C(.76, .71, .61), st(big * .7 + tr * .4, -1.7, 1.5)) * (1 + fine * .02)[..., None]
alb = mix(alb, C(.45, .36, .26), st(noise(1.7, 1, 30, 2.4, .5, seed=33), .8, 2.6) * .55); alb = mix(alb, C(.2, .17, .14), crack * .8); save('plaster', alb, h, .9 + tr * .02, .6)
# ---- weathered oak timber (grain along v)
gr = noise(1.0, 6, 1000, 1, .04, seed=41); g2 = noise(1.6, 3, 80, 1, .08, seed=42); ring = np.sin((g2 * 2.2 + gr * .35) * 5)
chk = 1 - st(np.abs(noise(1.1, 4, 160, 1, .03, seed=43)), .0, .07); chk *= st(noise(1.6, 1, 20, seed=44), .0, 1.2)
h = gr * 2.2 + ring * 1.0 - chk * 12; alb = mix(C(.15, .10, .066), C(.30, .215, .145), st(gr * .7 + ring * .6, -1.8, 1.8)); alb = mix(alb, C(.33, .31, .28), st(big + gr * .3, .3, 2.2) * .5)
alb = mix(alb, C(.05, .035, .025), chk * .85); save('timber', alb, h, .8 + gr * .03, .6)
# ---- thatch: strands along v
h = noise(1.2, 8, 600, 1, .05, seed=51) * 3; alb = mix(C(.16, .12, .075), C(.30, .235, .145), st(h, -5, 5))
k = 192; y, x = np.mgrid[0:k, 0:k].astype(np.float32); u = x - k / 2 - 3 * np.sin(y / 60); a = np.clip(2.6 - np.abs(u) + .5, 0, 1) * (np.abs(y - k / 2) < k * .48)
STRAW = (np.repeat((.85 + .07 * (2.6 - np.abs(u)))[..., None], 3, 2).astype(np.float32), (np.sqrt(np.clip(7 - u * u, 0, None)) * 1.3).astype(np.float32), a.astype(np.float32))
for _ in range(15000):
    stamp(alb, h, *STRAW, rng.integers(S), rng.integers(S), rng.normal(0, 7), rng.uniform(.5, 1.2), [C(.46, .37, .23), C(.38, .30, .19), C(.55, .46, .30), C(.27, .21, .14)][rng.integers(4)] * rng.uniform(.75, 1.15), .8)
alb = mix(alb, alb * C(.55, .62, .42), st(big + mid * .4, .5, 2.2)); save('thatch', alb, h, .86 + fine * .03, .5)

# ---------------------------------------------------------------- foliage cards (supersampled via cv2 AA drawing)
def card(name, fn, n=1024):
    rgb = np.zeros((n, n, 3), np.float32); A = np.zeros((n, n), np.float32); H = np.zeros((n, n), np.float32); fn(rgb, A, H, n)
    col = rgb.copy(); idx = A > .02     # bleed colour outwards so mip edges stay green
    b = rgb * A[..., None]; w = A.copy()
    for s in (4, 16, 64): 
        bb = cv2.GaussianBlur(b, (0, 0), s); ww = cv2.GaussianBlur(w, (0, 0), s); fillc = bb / np.maximum(ww, 1e-4)[..., None]; m = (~idx) & (ww > 1e-3); col[m] = fillc[m]; idx |= m
    cv2.imwrite(f'{OUT}/{name}.png', (np.clip(np.dstack([np.clip(col[..., ::-1], 0, 1) ** .8, A]), 0, 1) * 255).astype(np.uint8))
    gx = cv2.Sobel(H, cv2.CV_32F, 1, 0) * .12; gy = cv2.Sobel(H, cv2.CV_32F, 0, 1) * .12; nz = 1 / np.sqrt(gx**2 + gy**2 + 1)
    cv2.imwrite(f'{OUT}/{name}_n.png', ((np.stack([-gx * nz, gy * nz, nz], -1) * .5 + .5)[..., ::-1] * 255).astype(np.uint8)); print(name, flush=True)
def put(rgb, A, H, sp, cx, cy, ang, sc, tint):
    k = sp[0].shape[0]; n = A.shape[0]; M = cv2.getRotationMatrix2D((k / 2, k * .98), ang, sc); M[0, 2] += cx - k / 2; M[1, 2] += cy - k * .98
    a = cv2.warpAffine(sp[2], M, (n, n), flags=cv2.INTER_AREA); rgb[:] = rgb * (1 - a[..., None]) + cv2.warpAffine(sp[0], M, (n, n)) * tint * a[..., None]
    A[:] = np.maximum(A, a); H[:] = H * (1 - a) + cv2.warpAffine(sp[1], M, (n, n)) * a
def line(rgb, A, p, q, w, c):
    m = np.zeros(A.shape, np.uint8); cv2.line(m, tuple(int(v * 16) for v in p), tuple(int(v * 16) for v in q), 255, max(1, int(w)), cv2.LINE_AA, 4); m = m / 255.; rgb[:] = rgb * (1 - m[..., None]) + c * m[..., None]; A[:] = np.maximum(A, m)
def leaves(rgb, A, H, n):
    def spray(p, ang, L, d):
        q = p + np.array([np.sin(ang), -np.cos(ang)]) * L; line(rgb, A, p, q, 7 - d * 2.2, C(.16, .11, .07))
        if d < 2:
            for i in range(5): 
                t = .25 + i * .17; spray(p + (q - p) * t, ang + (1 if i % 2 else -1) * rng.uniform(.5, .95), L * rng.uniform(.38, .55), d + 1)
        for i in range(9 if d else 6):
            t = rng.uniform(.25, 1.02); c = p + (q - p) * t; g = rng.uniform(.75, 1.25)
            put(rgb, A, H, SPR[rng.integers(2)], c[0], c[1], -np.degrees(ang) + (1 if i % 2 else -1) * rng.uniform(15, 80), rng.uniform(.55, .85), C(.155, .235, .06) * g if rng.random() > .1 else C(.32, .29, .08) * g)
    spray(np.array([n / 2, n * .98]), 0, n * .72, 0)
card('leaves_card', leaves)
def fern(rgb, A, H, n):
    p0 = np.array([n / 2, n * .99]); N = 19; line(rgb, A, p0, (n / 2, n * .03), 7, C(.2, .22, .08))
    for i in range(N):
        t = i / N; y = n * (.93 - t * .88); L = n * .44 * np.sin(np.pi * min(1, (t * .86 + .14)) ** .8) * (1 - t * .35)
        for s in (-1, 1):
            q = np.array([n / 2 + s * L, y - L * .28]); p = np.array([n / 2, y]); line(rgb, A, p, q, 3, C(.18, .25, .07)); m = max(4, int(L / 19))
            for j in range(m):
                c = p + (q - p) * (j + .5) / m
                for e in (-1, 1): put(rgb, A, H, SPR[2], c[0], c[1], -s * 65 + e * 62, (.40 * (1 - .6 * j / m)) * (.5 + L / n * .9), C(.15, .26, .06) * rng.uniform(.8, 1.2))
card('fern_card', fern)
def pine(rgb, A, H, n):
    def tw(p, ang, L, d):
        q = p + np.array([np.sin(ang), -np.cos(ang)]) * L; line(rgb, A, p, q, 8 - d * 2.5, C(.17, .11, .07))
        if d < 2:
            for i in range(9 if d == 0 else 5):
                t = .1 + i / (9.5 if d == 0 else 5.5); tw(p + (q - p) * t, ang + (1 if i % 2 else -1) * rng.uniform(.7, 1.0), L * (.52 if d == 0 else .4) * (1.05 - t * .75), d + 1)
        for i in range(int(L / 2.6)):
            c = p + (q - p) * rng.random(); an = ang + rng.choice([-1, 1]) * rng.uniform(.5, 1.1); l = rng.uniform(20, 34); line(rgb, A, c, c + np.array([np.sin(an), -np.cos(an)]) * l, 2, C(.075, .15, .06) * rng.uniform(.7, 1.45))
    tw(np.array([n / 2, n * .99]), 0, n * .93, 0)
card('pine_card', pine)
