extends RefCounted
## How everyone walks, runs, stops and stands. The strides are motion capture of real people
## (assets/motion/motion.json, made by tools/motion), blended by speed and turned towards the way
## the body is really travelling. Feet then lock to the spot they land on, and when someone stops
## or turns in place they shift their feet with real steps instead of sliding.

const Person = preload("res://scripts/person.gd")
const M := 64
const TRUNK := [Person.PP, Person.PW, Person.PR, Person.SP, Person.SW, Person.SR]
const ARMS := [Person.RX, Person.RY, Person.RZ, Person.LX, Person.LY, Person.LZ, Person.QRX, Person.QRY, Person.QRZ, Person.QLX, Person.QLY, Person.QLZ]

static var gaits := {}
static var idles := {}
static var moves := {}           # whole recorded actions: name -> {d, rows, fwd, n}

var body                         # Person
var phase := 0.0
var weight := 0.0                # 0 standing, 1 walking or running
var style := {"slow": "walk", "mid": "jog", "fast": "run", "lean": 1.0, "still": 1.0}
var back := 0.0
var going_back := false
var warp := 0.0
var vel := Vector2.ZERO          # smoothed, in the person's own directions
var lean := Vector2.ZERO
var bank := 0.0
var landed := 0                  # set for one frame as a foot comes down: 1 left, 2 right
var t := 0.0
var hip := 0.0                   # which leg carries the weight, -1..1
var hip_to := 0.6
var hip_t := 2.0
var contact := [true, true]
var last_yaw := INF

# feet
var foot := [Vector3.ZERO, Vector3.ZERO]       # where each foot is, in the world
var fyaw := [0.0, 0.0]
var locked := [false, false]
var off := [Vector3.ZERO, Vector3.ZERO]
var offy := [0.0, 0.0]
var step_t := [-1.0, -1.0]
var from := [Vector3.ZERO, Vector3.ZERO]
var fromy := [0.0, 0.0]
var ready := false
var sink := 0.0


static func load_data() -> void:
	if not gaits.is_empty():
		return
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/motion/motion.json"))
	var n: int = j.keys.size()
	for name in j.gaits:
		var g: Dictionary = j.gaits[name]
		var d := PackedFloat32Array(g.d)
		var mean := PackedFloat32Array()
		mean.resize(n)
		for i in M:
			for c in n:
				mean[c] += d[i * n + c] / M
		gaits[name] = {"T": g.T, "V": absf(g.V) if absf(g.V) > absf(g.S) else absf(g.S), "cl": g.cl, "cr": g.cr, "d": d, "mean": mean, "n": n}
	for name in j.get("moves", {}):
		var d := PackedFloat32Array(j.moves[name].d)
		moves[name] = {"d": d, "rows": d.size() / n, "fwd": j.moves[name].fwd, "n": n}
	for name in j.idles:
		var d := PackedFloat32Array(j.idles[name].d)
		var rows := d.size() / n
		var mean := PackedFloat32Array()
		mean.resize(n)
		for i in rows:
			for c in n:
				mean[c] += d[i * n + c] / rows
		idles[name] = {"dt": j.idles[name].dt, "d": d, "rows": rows, "mean": mean, "n": n}


func _init(b) -> void:
	load_data()
	body = b
	t = randf() * 60.0
	hip_t = randf_range(1.0, 5.0)


static func _at(g: Dictionary, ph: float, c: int) -> float:
	var x := ph * M
	var i := int(x)
	var f := x - i
	var d: PackedFloat32Array = g.d
	var n: int = g.n
	return lerpf(d[(i % M) * n + c], d[((i + 1) % M) * n + c], f)


## A recorded action at time `t`, easing back into the pose `base` between `rel` and `end`.
static func action(name: String, base: PackedFloat32Array, t: float, rel: float, end: float) -> PackedFloat32Array:
	load_data()
	var g: Dictionary = moves[name]
	var n: int = g.n
	var d: PackedFloat32Array = g.d
	var x := clampf(t * 60.0, 0.0, float(int(g.rows) - 1) - 0.001)
	var i := int(x)
	var f := x - i
	var o := base.duplicate()
	var w := 1.0 - smoothstep(rel, end, t)
	for c in n:
		if c == Person.JAW:
			continue
		o[c] = lerpf(base[c], lerpf(d[i * n + c], d[(i + 1) * n + c], f), w)
	return o


## Standing: small real movements of the trunk and arms, weight drifting from leg to leg.
func stand(p: PackedFloat32Array, amount: float, delta: float) -> void:
	t += delta
	var g: Dictionary = idles["still"]
	var span: float = float(g.rows - 1) * float(g.dt) - 1.5
	var u := fposmod(t, span)
	var rows := [[u, smoothstep(0.0, 1.5, u)], [u + span, 1.0 - smoothstep(0.0, 1.5, u)]]
	var n: int = g.n
	var d: PackedFloat32Array = g.d
	var am: float = amount * float(style.still)
	for r in rows:
		if r[1] <= 0.0:
			continue
		var x: float = float(r[0]) / float(g.dt)
		var i := mini(int(x), int(g.rows) - 2)
		var f := x - i
		for c in TRUNK + ARMS.slice(0, 6) + [Person.HP, Person.HW, Person.HR]:
			p[c] += (lerpf(d[i * n + c], d[(i + 1) * n + c], f) - g.mean[c]) * float(r[1]) * am * (0.55 if c in [Person.HP, Person.HR] else 1.5)
	hip_t -= delta
	if hip_t <= 0.0:
		hip_t = randf_range(4.0, 10.0)
		hip_to = (-signf(hip_to) if randf() < 0.75 else signf(hip_to)) * randf_range(0.35, 1.0)
	hip = move_toward(hip, hip_to, delta * (0.25 + absf(hip_to - hip) * 0.9))
	var h := smoothstep(-1.0, 1.0, hip) * 2.0 - 1.0
	p[Person.PX] += h * 0.034 * am
	p[Person.PR] += h * 0.045 * am        # that hip rides up, the shoulders level out against it
	p[Person.SR] -= h * 0.060 * am
	p[Person.HR] += h * 0.022 * am
	p[Person.PY] -= (0.010 + 0.006 * absf(h)) * am
	p[Person.PW] += h * 0.05 * am
	p[Person.SW] -= h * 0.04 * am
	var br := sin(t * 1.75)
	p[Person.SP] += br * 0.010 * am
	p[Person.RY] += br * 0.004 * am
	p[Person.LY] += br * 0.004 * am


## Adds walking or running to pose `p`. `v` is the velocity in the person's own directions (x right,
## y forward) in m/s at size 1. `loose` 1: trunk and arms swing as recorded, 0: held as they are in `p`.
func travel(p: PackedFloat32Array, v: Vector2, delta: float, loose := 1.0, sprint := 0.0, arms := -1.0) -> void:
	landed = 0
	if arms < 0.0:
		arms = loose
	var acc := (v - vel) / maxf(delta, 0.004)
	vel = v
	lean = lean.lerp(acc.limit_length(14.0), 1.0 - exp(-9.0 * delta))
	var spd := v.length()
	var was := weight
	weight = move_toward(weight, 1.0 if spd > 0.25 else 0.0, delta * (6.0 if spd > 0.25 else 4.2))
	if weight <= 0.0:
		contact = [true, true]
		_leans(p, delta)
		return
	if was <= 0.0:
		# lead off with whichever foot is behind, already on its way up
		phase = 0.30 if (p[Person.RFZ] <= p[Person.LFZ]) else 0.80
		going_back = v.y < -0.2 * spd
		back = 1.0 if going_back else 0.0
		warp = 0.0
	var ang := atan2(v.x, v.y) if spd > 0.05 else 0.0
	if spd > 0.3:
		if going_back and absf(ang) < 1.45:
			going_back = false
		elif not going_back and absf(ang) > 1.80:
			going_back = true
	back = move_toward(back, 1.0 if going_back else 0.0, delta * 5.0)
	var want := wrapf(ang - PI, -PI, PI) if going_back else ang
	if spd > 0.3:
		warp = lerpf(warp, clampf(want, -1.8, 1.8), 1.0 - exp(-11.0 * delta))
	# which recordings, and how much of each
	var slow: Dictionary = gaits[style.slow]
	var mid: Dictionary = gaits[style.mid]
	var fast: Dictionary = gaits[style.fast]
	var bk: Dictionary = gaits["back"]
	var a := smoothstep(float(slow.V) * 1.15, lerpf(float(slow.V), float(mid.V), 0.72), spd) if style.mid != style.slow else 0.0
	var b := sprint
	var w := [(1.0 - a) * (1.0 - back), a * (1.0 - b) * (1.0 - back), a * b * (1.0 - back), back]
	var set := [slow, mid, fast, bk]
	var L := 0.0
	var V := 0.0
	for i in 4:
		L += float(set[i].V) * float(set[i].T) * w[i]
		V += float(set[i].V) * w[i]
	var s := clampf(pow(maxf(spd, 0.05) / V, 0.55), 0.45, 1.30)       # a faster pace is part longer stride, part quicker step
	phase = fposmod(phase + delta * maxf(spd, 0.35) / (L * s), 1.0)
	var m := PackedFloat32Array()
	m.resize(Person.N)
	var mean := PackedFloat32Array()
	mean.resize(Person.N)
	var cl := 0.0
	var cr := 0.0
	var n: int = slow.n
	for i in 4:
		if w[i] <= 0.001:
			continue
		var g: Dictionary = set[i]
		var x := phase * M
		var r0 := int(x) % M
		var r1 := (r0 + 1) % M
		var f := x - floorf(x)
		var d: PackedFloat32Array = g.d
		var wi: float = w[i]
		for c in n:
			m[c] += lerpf(d[r0 * n + c], d[r1 * n + c], f) * wi
			mean[c] += g.mean[c] * wi
		cl += g.cl[r0] * wi
		cr += g.cr[r0] * wi
	var now := [cl > 0.5, cr > 0.5]
	for i in 2:
		if now[i] and not contact[i] and spd > 0.4:
			landed = i + 1
	contact = now
	var e := weight * weight * (3.0 - 2.0 * weight)
	# legs: stride scaled to the speed and turned to the direction of travel; the hips turn part way with it
	var hips := warp * 0.52
	var ch := cos(hips)
	var sh := sin(hips)
	var cw := cos(warp)
	var sw := sin(warp)
	for q in 2:
		var o := Person.LFX if q == 0 else Person.RFX
		var rest := -0.09 if q == 0 else 0.09
		var lx := rest + m[o] * 0.8
		var lz := (m[o + 2] - mean[Person.PZ]) * s
		p[o] = lerpf(p[o], lx * ch + lz * sw - rest, e)
		p[o + 1] = lerpf(p[o + 1], maxf(m[o + 1], -0.01) * lerpf(1.0, s, 0.5), e)
		p[o + 2] = lerpf(p[o + 2], -lx * sh + lz * cw, e)
		p[o + 3] = lerpf(p[o + 3], m[o + 3], e)
		p[o + 4] = lerpf(p[o + 4], clampf(m[o + 4], -0.35, 0.35) * 0.7 + warp * 0.72, e)
	var dx := (m[Person.PX] - mean[Person.PX])
	var dz := (m[Person.PZ] - mean[Person.PZ])
	p[Person.PX] = lerpf(p[Person.PX], dx * cw + dz * sw, e)
	p[Person.PZ] = lerpf(p[Person.PZ], -dx * sw + dz * cw, e)
	p[Person.PY] = lerpf(p[Person.PY], m[Person.PY] - 0.012, e)
	# trunk: the recorded sway around a lean that suits the pace
	var fwd: float = (lerpf(lerpf(0.04, 0.15, a), 0.26, a * b) * (1.0 - back)) * float(style.lean)
	var base := {Person.PP: fwd * 0.45, Person.SP: 0.03 + fwd * 0.65}
	var own := float(style.get("own", 0.0)) * a * (1.0 - back)       # lean the way the runner in the recording did
	if own > 0.0:
		base[Person.PP] = lerpf(base[Person.PP], mean[Person.PP], own)
		base[Person.SP] = lerpf(base[Person.SP], mean[Person.SP], own)
	var hold := lerpf(0.55, 1.0, loose)
	for c in TRUNK:
		var dev := m[c] - mean[c]
		var rest2: float = base.get(c, 0.0)
		p[c] = lerpf(p[c], lerpf(p[c] * 0.75, rest2, loose) + dev * hold, e)
	p[Person.PW] += hips * e
	p[Person.SW] -= hips * e * 0.92
	for c in ARMS:
		if c >= Person.QRX:
			p[c] = lerpf(p[c], m[c], e * arms)
		else:
			# whoever carries something heavy swings it less than an empty hand
			p[c] = lerpf(p[c], lerpf(p[c] + (m[c] - mean[c]) * float(style.get("swing", 0.30)), m[c], arms), e)
	# eyes stay on the horizon while everything under them moves
	p[Person.HP] = lerpf(p[Person.HP], -(p[Person.PP] + p[Person.SP]) * 0.80, e * 0.9)
	p[Person.HR] = lerpf(p[Person.HR], -(p[Person.PR] + p[Person.SR]) * 0.65, e)
	p[Person.HW] = lerpf(p[Person.HW], lerpf(p[Person.HW], 0.0, loose) - (m[Person.PW] - mean[Person.PW] + m[Person.SW] - mean[Person.SW]) * 0.85, e)
	_leans(p, delta)


## Weight goes into starting, stopping and cornering.
func _leans(p: PackedFloat32Array, delta: float) -> void:
	var k := float(style.lean)
	p[Person.PP] += clampf(lean.y * 0.013, -0.13, 0.15) * k
	p[Person.SP] += clampf(lean.y * 0.006, -0.05, 0.07) * k
	p[Person.PR] += clampf(lean.x * 0.011, -0.12, 0.12) * k
	p[Person.PY] -= clampf(lean.length() * 0.0035, 0.0, 0.045)
	var yaw: float = body.global_rotation.y
	var rate := 0.0 if last_yaw == INF else clampf(wrapf(yaw - last_yaw, -PI, PI) / maxf(delta, 0.004), -9.0, 9.0)
	last_yaw = yaw
	bank = lerpf(bank, -rate * vel.length() * 0.0075, 1.0 - exp(-7.0 * delta))
	p[Person.PR] += clampf(bank, -0.17, 0.17) * k
	p[Person.SR] += clampf(bank, -0.17, 0.17) * 0.35 * k
	p[Person.HW] += clampf(-rate * 0.05, -0.35, 0.35) * (1.0 - absf(signf(p[Person.TWO])))      # look where you're going to turn


## Things have weight: hands, blade and chest trail a little behind where they're meant to be, sag as each
## foot lands, and swing on when he stops. `amount` 0 only keeps track, 1 is full weight.
const HEFT := {Person.RX: [15.0, 0.62], Person.RY: [15.0, 0.55], Person.RZ: [15.0, 0.62], Person.LX: [16.0, 0.66], Person.LY: [16.0, 0.60], Person.LZ: [16.0, 0.66],
	Person.BX: [12.0, 0.55], Person.BY: [12.0, 0.50], Person.BZ: [12.0, 0.55], Person.SP: [17.0, 0.60], Person.SR: [15.0, 0.62], Person.SW: [16.0, 0.75], Person.HP: [16.0, 0.70], Person.PY: [24.0, 0.62]}
var hx := {}
var hv := {}


func heft(p: PackedFloat32Array, amount: float, delta: float) -> void:
	if hx.is_empty() or delta <= 0.0:
		for c in HEFT:
			hx[c] = p[c]
			hv[c] = 0.0
		return
	if landed > 0 and amount > 0.0:
		var i := clampf(vel.length() / 4.0, 0.25, 1.35)
		hv[Person.PY] -= 0.42 * i
		hv[Person.SP] += 0.75 * i
		hv[Person.RY] -= 0.80 * i
		hv[Person.LY] -= 0.62 * i
		hv[Person.BY] -= 1.7 * i
		hv[Person.HP] += 0.40 * i
		hv[Person.SR] += (0.45 if landed == 1 else -0.45) * i
	hv[Person.RZ] -= lean.y * 0.055 * delta * 60.0 * 0.25
	hv[Person.LZ] -= lean.y * 0.045 * delta * 60.0 * 0.25
	hv[Person.RX] -= lean.x * 0.055 * delta * 60.0 * 0.25
	hv[Person.LX] -= lean.x * 0.045 * delta * 60.0 * 0.25
	var n := maxi(1, ceili(delta / 0.009))
	var h := delta / n
	for c in HEFT:
		var w: float = HEFT[c][0]
		var z: float = HEFT[c][1]
		var was: float = hx[c]
		var x: float = was
		var v: float = hv[c]
		for s in n:
			v += ((p[c] - x) * w * w - 2.0 * z * w * v) * h
			x += v * h
		if amount <= 0.0:
			v = clampf((p[c] - was) / delta, -4.0, 4.0)
			x = p[c]
		hx[c] = x
		hv[c] = v
		p[c] = lerpf(p[c], x, amount)


## Holds feet where they were set down. mode 0: free (air, rolls), 1: by the stride, 2: planted, stepping when they must.
func plant(p: PackedFloat32Array, mode: int, delta: float, quick := 0.27) -> void:
	var sk: Skeleton3D = body.sk
	var xf := sk.global_transform
	var inv := xf.affine_inverse()
	var k: float = body.k
	var face := xf.basis.get_euler().y
	var size := xf.basis.get_scale().x * k
	var err := [0.0, 0.0]
	var want := [Vector3.ZERO, Vector3.ZERO]
	var wyaw := [0.0, 0.0]
	for i in 2:
		var o := Person.LFX if i == 0 else Person.RFX
		var r: Vector3 = body._p("foot.L" if i == 0 else "foot.R")
		wyaw[i] = face - p[o + 4]
		want[i] = xf * Vector3(r.x - p[o] * k, 0.0, r.z + p[o + 2] * k) + _ball(p[o + 3], wyaw[i]) * size
	if not ready or (foot[0] as Vector3).distance_to(want[0]) > 1.6:
		ready = true
		for i in 2:
			foot[i] = want[i]
			fyaw[i] = wyaw[i]
			off[i] = Vector3.ZERO
			offy[i] = 0.0
			step_t[i] = -1.0
	for i in 2:
		var d: Vector3 = want[i] - (foot[i] as Vector3)
		err[i] = Vector2(d.x, d.z).length() + absf(wrapf(wyaw[i] - fyaw[i], -PI, PI)) * 0.17
	for i in 2:
		var o := Person.LFX if i == 0 else Person.RFX
		var lift := 0.0
		if mode == 2:
			if step_t[i] < 0.0:
				var other: int = 1 - i
				if err[i] > 0.105 and (step_t[other] < 0.0 or err[i] > 0.42) and (err[i] >= err[other] or step_t[other] >= 0.0):
					step_t[i] = 0.0
					from[i] = foot[i]
					fromy[i] = fyaw[i]
			if step_t[i] >= 0.0:
				step_t[i] += delta / quick
				var u := minf(step_t[i], 1.0)
				var e := u * u * u * (u * (u * 6.0 - 15.0) + 10.0)
				foot[i] = (from[i] as Vector3).lerp(want[i], e)
				fyaw[i] = fromy[i] + wrapf(wyaw[i] - fromy[i], -PI, PI) * e
				var far := clampf((from[i] as Vector3).distance_to(want[i]) / 0.35, 0.35, 1.0)
				lift = sin(PI * pow(u, 0.8)) * 0.085 * far
				p[o + 3] += (sin(PI * minf(u * 1.6, 1.0)) * 0.45 - sin(PI * u) * 0.10) * far
				if u >= 1.0:
					step_t[i] = -1.0
			locked[i] = step_t[i] < 0.0
		elif mode == 1 and contact[i]:
			step_t[i] = -1.0
			locked[i] = true
			var d: Vector3 = want[i] - (foot[i] as Vector3)
			var far := Vector2(d.x, d.z).length()
			if far > 0.13:                  # the body has moved on: let the foot follow at the leash's end
				foot[i] = (foot[i] as Vector3) + d * (1.0 - 0.13 / far)
			else:
				foot[i] = (foot[i] as Vector3) + d * (1.0 - exp(-1.5 * delta))
			fyaw[i] = fyaw[i] + wrapf(wyaw[i] - fyaw[i], -PI, PI) * (1.0 - exp(-5.0 * delta))
		else:
			if locked[i] or step_t[i] >= 0.0:
				off[i] = (foot[i] as Vector3) - want[i]
				offy[i] = wrapf(fyaw[i] - wyaw[i], -PI, PI)
			locked[i] = false
			step_t[i] = -1.0
			off[i] = (off[i] as Vector3) * exp(-(13.0 if mode == 1 else 20.0) * delta)
			offy[i] *= exp(-13.0 * delta)
			foot[i] = want[i] + off[i]
			fyaw[i] = wyaw[i] + offy[i]
		var r: Vector3 = body._p("foot.L" if i == 0 else "foot.R")
		var q: Vector3 = inv * ((foot[i] as Vector3) - _ball(p[o + 3], fyaw[i]) * size)
		p[o] = (r.x - q.x) / k
		p[o + 2] = (q.z - r.z) / k
		p[o + 4] = clampf(wrapf(face - fyaw[i], -PI, PI), -1.3, 1.3)
		p[o + 1] += lift
	# a wide stance sits lower: never overreach the legs of a foot that's down
	if mode != 0:
		var room := 1.0
		for i in 2:
			if locked[i]:
				var o := Person.LFX if i == 0 else Person.RFX
				var r := Vector2(p[o] - p[Person.PX], p[o + 2] - p[Person.PZ]).length()
				var up := p[o + 1] + maxf(sin(p[o + 3]), 0.0) * 0.075
				room = minf(room, sqrt(maxf(0.04, 0.748 - r * r)) - 0.863 + up)
		sink = lerpf(sink, clampf(p[Person.PY] - room, 0.0, 0.06), 1.0 - exp(-22.0 * delta))
	else:
		sink = lerpf(sink, 0.0, 1.0 - exp(-12.0 * delta))
	p[Person.PY] -= sink


## From the ankle to the ball of the foot, which is what really stays put while the heel lifts.
func _ball(pitch: float, yaw: float) -> Vector3:
	var z := 0.13 * cos(pitch) - 0.085 * sin(pitch)
	return Vector3(sin(yaw) * z, 0.0, cos(yaw) * z)
