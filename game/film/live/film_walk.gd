class_name FilmWalk
extends RefCounted
## He stands, sets off, walks, turns and stops on the dunes. The walk is one cycle of a captured slow walk (CMU 07_04, gait.json); a foot that is down stays
## where it is in the world, the next one goes where the hips will be. The sword stays in his right hand as at the end of the film. Film axes, metres.

const SIDES := ["L", "R"]
const LIFT := 0.30                      ## where in the cycle a standing foot begins to leave: first the heel comes up
const OFF := 0.44                       ## and where it has left
const PACE := 0.94                      ## metres a second at which his step is as long as the captured one (legs this short swing 1.3 times quicker than a man's)
var rig: FilmRig
var land: FilmLand
var g: Dictionary
var N := 64

var at := Vector2.ZERO                  ## the middle between his hips
var heading := 0.0                      ## 0: north; + to his left
var go := Vector2.ZERO                  ## how fast he goes
var want := Vector2.ZERO                ## how fast he is asked to go
var phase := 0.0
var amount := 0.0                       ## how much he walks (0: stands)
var feet := {}
var clock := 0.0
var stand: Dictionary                   ## the film's last pose, seen from between his hips
var stand_sword: Transform3D
var hold := Transform3D()               ## the sword now
var look := Vector2(0.0, 0.0)           ## where his head turns: to his left, up
var landed: Array = []                  ## feet that came down in this picture: [place, heading, foot (1 left, -1 right)]
var _hip := 0.0
var _hip_v := 0.0
var _since := 0.0
var _lo := 0.0
var _lo_v := 0.0
var _off := 0.0                         ## how much higher the film left him than he would stand by himself; it wears off
var _head := Vector2.ZERO
var _tip := 0.0
var _turn := 0.0
var _lean := 0.0
var _slope := Vector2.ZERO
var _first := true
var _was_drift := 0.0
var _was_level := 0.0
var _arm := Vector3.ZERO                 ## how far the film left his left hand from where it would hang; wears off
var ankle := 0.0
var _led := false                       ## the game says where he is: he is at his pace and stands again within a few hundredths of a second ...
var _sets := 0.0                        ## ... so his first step is a quick one (1, until that foot is down) ...
const BEHIND := Vector2(0.14, 0.42)     ## ... and a foot left this far behind (metres) follows ...
const FOLLOWS := 1.7                    ## ... this quickly (steps of a foot a second)


func _init(r: FilmRig, l: FilmLand) -> void:
	rig = r
	land = l
	g = JSON.parse_string(FilmData.text(FilmRig.DIR + "gait.json"))
	N = int(g.n)
	for k: String in ["go", "up", "tip", "bob", "sway", "ahead", "handL", "handR"]:
		g[k] = PackedFloat32Array(g[k])
	for k: String in ["pelvis_R", "chest_R", "head_R"]:
		for i in 3:
			g[k][i] = PackedFloat32Array(g[k][i])
	ankle = rig.j("foot.L").z - 0.012


static func turn(a: float) -> Basis:
	return Basis(Vector3(0, 0, 1), a)


static func flat(v: Vector2) -> Vector3:
	return Vector3(v.x, v.y, 0.0)


func ahead() -> Vector2:
	return Vector2(sin(heading), -cos(heading))


func left() -> Vector2:
	return Vector2(cos(heading), sin(heading))


## a curve of the walk at a phase (it ends where it begins; `far`: it ends one on)
func cv(c: PackedFloat32Array, p: float, far := 0.0) -> float:
	var x := fposmod(p, 1.0) * N
	var i := int(x)
	return lerpf(c[i % N], c[i + 1] if i + 1 < N else c[0] + far, x - i)


## take over from a pose (the film's last one): where he stands and how he holds himself
func start(q: Dictionary, sword: Transform3D) -> void:
	var p: Vector3 = q.pelvis
	at = Vector2(p.x, p.y)
	heading = 0.0
	stand = q.duplicate(true)
	stand_sword = Transform3D(sword.basis, sword.origin - p)
	feet.clear()
	var ground := 0.0
	for sd: String in SIDES:
		var f: Vector3 = q["foot" + sd]
		var xy := Vector2(f.x, f.y)
		feet[sd] = {"a": xy, "b": xy, "za": f.z - ankle, "zb": f.z - ankle, "na": land.facing(xy), "nb": land.facing(xy), "ya": 0.0, "yb": 0.0, "moves": false, "big": 0.0, "home": xy - at, "own": (q["foot%s_R" % sd] as Basis)}
		ground += (f.z - ankle) * 0.5
	_hip = p.z
	_hip_v = 0.0
	_was_drift = 0.020 * sin(clock * 0.8) + 0.012 * sin(clock * 1.7 + 1.0)
	_was_level = 0.004 * sin(clock * 1.55)
	stand.high = p.z - ground
	_head = Vector2.ZERO
	_first = true
	_since = 0.0
	hold = sword


## he begins turned another way than the film leaves him (after start(): a clip that begins somewhere else)
func turned(way: float) -> void:
	heading = way
	var mid := flat(at)
	stand.handL = mid + turn(way) * ((stand.handL as Vector3) - mid)
	for sd: String in SIDES:
		var f: Dictionary = feet[sd]
		var sunk: float = f.za - land.height(f.a)
		f.a = _home(sd)
		f.b = f.a
		f.za = land.height(f.a) + sunk
		f.zb = f.za
		f.na = land.facing(f.a)
		f.nb = f.na
		f.ya = way
		f.yb = way


## from another way of moving into this one: he is at `p`, turned to `way`, going `v`; his feet stay where they are (ankles), and he holds himself as at the
## end of the film (start() has been called with that pose)
func take(p: Vector2, way: float, v: Vector2, ankles: Dictionary, hip: float) -> void:
	at = p
	heading = way
	go = v
	want = v
	for sd: String in SIDES:
		var a: Vector3 = ankles[sd]
		var xy := Vector2(a.x, a.y)
		var f: Dictionary = feet[sd]
		f.a = xy
		f.b = xy
		f.za = land.height(xy)
		f.zb = f.za
		f.na = land.facing(xy)
		f.nb = f.na
		f.ya = way
		f.yb = way
		f.moves = false
		f.big = 0.0
	phase = 0.0
	amount = 0.0
	_hip = hip
	_hip_v = 0.0
	_lo = hip
	_lo_v = 0.0
	_off = 0.0
	_arm = Vector3.ZERO
	_turn = 0.0
	_lean = 0.0
	_tip = 0.0
	_since = 1.0
	_first = false


## he is led by something else that knows where he is
func led(p: Vector2, way: float, v: Vector2, dt: float) -> void:
	_led = true
	var k := 1.0 - exp(-dt / 0.12)
	at = at.lerp(p, k)
	go = go.lerp(v, k)
	heading = wrapf(heading + wrapf(way - heading, -PI, PI) * k, -PI, PI)


## the pose dt seconds on. Never more than a sixtieth of a second at once: in longer steps the spring under his hips swings up by itself (at 17
## pictures a second they shook by a hand's breadth, and shook the robe off him)
func step(dt: float) -> Dictionary:
	var n := maxi(1, ceili(dt * 60.0 - 0.01))
	var down := []
	var q := {}
	for i in n:
		q = _step(dt / n)
		down.append_array(landed)
	landed = down
	return q


func _step(dt: float) -> Dictionary:
	clock += dt
	landed.clear()
	# how steep it is, the way he goes
	var n := land.facing(at, 0.25)
	_slope = _slope.lerp(Vector2(-n.x, -n.y) / maxf(n.z, 0.2), 1.0 - exp(-dt / 0.25))              # how much it rises towards x and y
	var fast := want.length()
	var dir := want / fast if fast > 0.01 else ahead()
	var rise := _slope.dot(ahead())
	var steep := _ss(0.12, 0.62, absf(rise))
	var target := dir * minf(fast, 1.35) * (1.0 - (0.12 if rise < 0.0 else 0.45) * steep)          # down a dune goes nearly as quickly as on the flat, up it is slow
	# he turns before he goes
	var off := wrapf(atan2(dir.x, -dir.y) - heading, -PI, PI)
	target *= clampf(1.25 - absf(off) * 0.9, 0.12, 1.0) if fast > 0.01 else 0.0
	var w := clampf(off * 2.6, -1.9, 1.9) if fast > 0.01 else 0.0
	_turn = lerpf(_turn, w, 1.0 - exp(-dt / 0.16))
	heading = wrapf(heading + _turn * dt, -PI, PI)
	var along := ahead() * target.length()
	go = go.move_toward(along, dt * (1.15 if along.length() > go.length() else 1.5))
	at += go * dt
	var v := go.length()
	var short := (1.0 - (0.42 if rise < 0.0 else 0.30) * steep) * (1.0 if v < PACE else pow(PACE / v, 0.22))      # quicker steps rather than longer ones, down a dune and in a hurry
	var stride: float = g.stride * sqrt(clampf(v / PACE, 0.10, 2.0)) * short
	# which foot goes when
	var busy := false
	for sd: String in SIDES:
		busy = busy or feet[sd].moves
	var need := v > 0.04 or fast > 0.05
	if not need:
		for sd: String in SIDES:
			need = need or _home(sd).distance_to(feet[sd].a) > 0.10 or absf(wrapf(heading - feet[sd].ya, -PI, PI)) > 0.55
	if need and not busy and amount < 0.02:                                                       # from standing: the foot that is farther behind goes first
		var back := 0.0
		var side: String = "R"
		for sd: String in SIDES:
			var e: Vector2 = _home(sd) - (feet[sd].a as Vector2)
			var b: float = (e.dot(ahead()) if fast > 0.05 else e.length() + 0.15 * absf(wrapf(heading - feet[sd].ya, -PI, PI))) + (0.02 if sd == "R" else 0.0)
			if b > back:
				back = b
				side = sd
		phase = LIFT - 0.01 + (0.0 if side == "L" else 0.5)
		_sets = 1.0 if _led else 0.0
	var least := 0.62
	if _led:                                                                                     # (his hips went down by 30 cm to reach a foot half a metre behind him)
		for sd: String in SIDES:
			if not feet[sd].moves:
				least = maxf(least, lerpf(0.62, FOLLOWS, _ss(BEHIND.x, BEHIND.y, _home(sd).distance_to(feet[sd].a))))
	var rate := maxf(v / stride * (1.0 + _sets), least if busy or need else 0.0)
	var was := phase
	phase += rate * dt
	amount = move_toward(amount, 1.0 if (busy or need) and v > 0.03 else 0.0, dt / (0.45 if v > 0.03 else 0.6))
	var gz := 0.0
	var q := {}
	var ank := {}
	for sd: String in SIDES:
		var f: Dictionary = feet[sd]
		var o := 0.0 if sd == "L" else 0.5
		var p0 := fposmod(was - o, 1.0)
		var p := fposmod(phase - o, 1.0)
		if p0 > 0.8 and p < 0.2 and f.moves:                                                      # down
			f.a = f.b
			f.za = f.zb
			f.na = f.nb
			f.ya = f.yb
			f.moves = false
			_sets = 0.0
			landed.append([f.a, f.ya, 1.0 if sd == "L" else -1.0])
		if p0 < LIFT and p >= LIFT and p0 < p and (need or _home(sd).distance_to(f.a) > 0.05):
			f.moves = true
			f.big = 0.0
		if f.moves and p < 0.93:                                                                 # where it will come down
			var left_ := (1.0 - p) / maxf(rate, 0.3)
			var h := heading + clampf(_turn, -1.2, 1.2) * left_ * 0.7
			var b := at + go * left_ + Vector2(sin(h), -cos(h)) * (float(g.reach) * sqrt(clampf(v / PACE, 0.0, 1.6)) * short)
			var s := 1.0 if sd == "L" else -1.0
			var home: Vector2 = f.home
			b += Vector2(cos(h), sin(h)) * lerpf(home.x, s * maxf(float(g.wide), 0.055), minf(v / 0.4, 1.0)) + Vector2(-sin(h), cos(h)) * (home.y * (1.0 - minf(v / 0.4, 1.0)))
			f.b = b if p < 0.55 else (f.b as Vector2).lerp(b, 1.0 - exp(-dt / 0.06))
			f.yb = h
			f.zb = land.height(f.b)
			f.nb = land.facing(f.b)
			f.big = clampf(((f.b as Vector2) - (f.a as Vector2)).length() / 0.55 + absf(wrapf(f.yb - f.ya, -PI, PI)) * 0.35, 0.0, 1.0)
		var k: float = cv(g.go, p, 1.0) if f.moves else 0.0
		var big := sqrt(float(f.big)) if f.moves or p < 0.3 else 0.0
		var xy: Vector2 = (f.a as Vector2).lerp(f.b, k) if f.moves else f.a
		var z := lerpf(f.za, f.zb, k) if f.moves else float(f.za)
		var up := cv(g.up, p) * big
		var tip := cv(g.tip, p) * big
		tip *= 0.75 if tip > 0.0 else 1.0 - 0.45 * steep
		if f.moves and p > OFF:
			up = maxf(up, land.height(xy) - z + 0.012 * big * sin(clampf((p - OFF) / (1.0 - OFF), 0.0, 1.0) * PI))
		gz += z * 0.5
		ank[sd] = Vector3(xy.x, xy.y, z + ankle + up)
		var nn: Vector3 = ((f.na as Vector3).lerp(f.nb, k) if f.moves else f.na as Vector3)
		var yaw := lerp_angle(f.ya, f.yb, _ss(0.0, 1.0, k)) if f.moves else float(f.ya)
		var own := 0.16 if sd == "L" else -0.20
		nn = Vector3(nn.x, nn.y, maxf(nn.z, 0.3)).normalized().lerp(Vector3(0, 0, 1), 0.65 * sin(PI * k) if f.moves else 0.0)      # (in the air it hangs level again)
		var tilt := Basis(Quaternion(Vector3(0, 0, 1), nn.normalized()))
		q["foot%s_R" % sd] = tilt * turn(yaw + own) * Basis(Vector3(1, 0, 0), -tip)
		q["foot" + sd] = ank[sd]
		q["toe" + sd] = clampf(-tip, 0.0, 0.75) * (1.0 - _ss(0.52, 0.64, p)) if p > 0.25 else 0.0      # his toes stay on the sand while the heel comes up
	# the trunk
	var a := amount * sqrt(clampf(v / PACE, 0.0, 1.45)) * short
	var sq := sqrt(clampf(a, 0.0, 1.0))
	var br := sin(clock * TAU / 3.4)
	var c := at + left() * (cv(g.sway, phase) * sq * 0.85) + ahead() * (cv(g.ahead, phase) * a)
	var high := gz + lerpf(stand.high, float(g.hip) + ankle, sq * 0.8) + cv(g.bob, phase) * a * (1.0 - 0.6 * steep) - 0.045 * steep * sq      # (on a slope his knees stay bent)
	var lo := high                                                                                # not so high that a standing leg would have to stretch; and he lets himself down in time for the foot that is about to land
	var most := 1e9
	for sd: String in SIDES:
		var p := fposmod(phase - (0.0 if sd == "L" else 0.5), 1.0)
		var on := clampf(1.0 - _ss(OFF - 0.08, OFF + 0.10, p) + _ss(0.58, 0.97, p), 0.0, 1.0) if feet[sd].moves else 1.0
		var l: float = rig.limb["leg" + sd][0] + rig.limb["leg" + sd][1]
		var hip := c + left() * (0.075 if sd == "L" else -0.075)
		var d := hip.distance_to(Vector2(ank[sd].x, ank[sd].y))
		var top := func(k: float) -> float: return ank[sd].z + sqrt(maxf(l * l * k * k - d * d, 0.09)) + 0.004
		lo = _smin(lo, lerpf(high + 0.06, top.call(0.986), on), 0.045)
		var held := clampf(1.0 - _ss(0.33, 0.45, p) + _ss(0.80, 0.99, p), 0.0, 1.0) if feet[sd].moves else 1.0
		most = minf(most, float(top.call(0.995)) + 0.12 * (1.0 - held))
	if _first:
		_hip = lo
		_off = stand.high + gz - _hip
	else:
		_off *= exp(-dt / 0.5)
	_since += dt
	const W := 14.0                                                                               # (a spring without swing, that knows how fast its goal moves)
	_lo_v = 0.0 if _first else lerpf(_lo_v, clampf((lo - _lo) / dt, -0.8, 0.8), 1.0 - exp(-dt / 0.050))
	_lo = lo
	_hip_v += ((lo - _hip) * W * W - (_hip_v - _lo_v) * 2.0 * W) * dt
	_hip += _hip_v * dt
	var over := _hip + _off - most
	if over > -0.012:                                                                             # the last centimetre before the leg would tear is soft
		var give := 0.012 * exp(-(over + 0.012) / 0.012)
		_hip = lerpf(_hip, most - _off - give, _ss(0.0, 0.7, _since))
	q.pelvis = Vector3(c.x, c.y, _hip + _off)
	var H := turn(heading)
	_lean = lerpf(_lean, clampf(rise, -0.6, 0.6) * 0.25 * sq + go.length() * 0.045 * sq, 1.0 - exp(-dt / 0.3))        # downhill he leans back a little, uphill into it
	var wave := func(k: String, s: float) -> Basis: return FilmRig.exp_(Vector3(cv(g[k][0], phase), cv(g[k][1], phase), cv(g[k][2], phase)) * s)
	q.pelvis_R = H * Basis(Vector3(1, 0, 0), _lean * 0.35) * (wave.call("pelvis_R", a) as Basis) * (stand.pelvis_R as Basis)
	q.chest_R = H * Basis(Vector3(1, 0, 0), _lean + deg_to_rad(-0.9) * br) * Basis(Vector3(0, 0, 1), clampf(_turn, -1.0, 1.0) * 0.10) * (wave.call("chest_R", a) as Basis) * FilmRig.mix_(stand.chest_R, Basis(Vector3(1, 0, 0), deg_to_rad(3.0)), sq)
	_head = _head.lerp(Vector2(clampf(look.x + _turn * 0.22, -1.0, 1.0), look.y), 1.0 - exp(-dt / 0.45))
	var drift := 0.020 * sin(clock * 0.8) + 0.012 * sin(clock * 1.7 + 1.0) - _was_drift
	var level := H * Basis(Vector3(0, 0, 1), _head.x + drift) * Basis(Vector3(1, 0, 0), -_head.y + 0.05 + 0.010 * sin(clock * 1.1)) * Basis(Vector3(0, 1, 0), 0.12 * _head.x) * (wave.call("head_R", a * 0.6) as Basis)
	q.head_R = FilmRig.mix_(H * Basis(Vector3(0, 0, 1), _head.x + drift) * (stand.head_R as Basis), FilmRig.mix_(level, q.chest_R, 0.10), _ss(0.0, 0.7, sq))
	q.clavL = stand.clavL + Vector2(0.02 * br, 0.0)
	q.clavR = stand.clavR
	for sd: String in SIDES:
		q["knee" + sd] = H * Vector3(0.24 if sd == "L" else -0.26, -1.0, 0.0)
		q["elbow" + sd] = H * (stand["elbow" + sd] as Vector3)
		q["curl" + sd] = stand["curl" + sd]
	rig.trunk(q)
	for sd: String in SIDES:                                                                      # a leg is never pulled quite straight: near its full length the foot is held back a little
		var o: Vector3 = rig.X[rig.ix["upperleg01." + sd]]
		var d: Vector3 = q["foot" + sd] - o
		var l: float = rig.limb["leg" + sd][0] + rig.limb["leg" + sd][1]
		var free := l * 0.975
		if feet[sd].moves and d.length() > free:
			q["foot" + sd] = o + d.normalized() * (l * 0.9985 - (l * 0.9985 - free) * exp(-(d.length() - free) / (l * 0.9985 - free)))
	# left arm hangs and swings
	var sh := rig.X[rig.ix["upperarm01.L"]]
	var arm: float = rig.limb.armL[0] + rig.limb.armL[1]
	var sw := cv(g.handL, phase) * a
	var hang: Vector3 = H * (Vector3(0.20, -0.10 - sw / arm * 1.15, -1.0).normalized() * (arm * (0.9414 - 0.035 * maxf(sw, 0.0) / 0.12)) + Vector3(0, 0.006 * sin(clock * 0.9), 0))
	if _first:
		_arm = H.transposed() * (stand.handL - sh - hang)
	_arm *= exp(-dt / 0.8)
	q.handL = sh + hang + H * _arm
	q.handL_R = H * Basis(Vector3(1, 0, 0), -sw / arm * 0.9) * (stand.handL_R as Basis)
	# the sword: carried low at his right, its tip kept off the sand
	var s := Transform3D(H * Basis(Vector3(1, 0, 0), -cv(g.handR, phase - 0.05) * a * 0.55) * stand_sword.basis, q.pelvis + H * (stand_sword.origin + Vector3(0, -cv(g.handR, phase) * a * 0.55, 0.004 * sin(clock * 1.55) - _was_level)))
	var need_ := 0.0
	var axis := Vector3(s.basis.z.y, -s.basis.z.x, 0.0).normalized()
	for i in 3:
		var z_ := Basis(axis, need_) * s.basis.z
		var e := s.origin + z_ * 0.90
		var gap := 0.055 - (e.z - land.height(Vector2(e.x, e.y)))
		if gap > 0.0:
			need_ += asin(clampf(gap / 0.9, 0.0, 0.8))
	_tip = lerpf(_tip, need_, 1.0 - exp(-dt / 0.10)) if not _first else need_
	s.basis = Basis(axis, _tip) * s.basis
	hold = s
	rig.hold(q, s, rig.X[rig.ix["upperarm01.R"]], H * Vector3(-0.2212, -0.9752, 0.0))
	_first = false
	return q


static func _smin(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)


static func _ss(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## where a foot belongs when he stands
func _home(sd: String) -> Vector2:
	var h: Vector2 = feet[sd].home
	return at + left() * h.x + Vector2(-sin(heading), cos(heading)) * h.y
