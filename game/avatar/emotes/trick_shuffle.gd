extends RefCounted
## Fiches schudden met een hand: twee stapeltjes van vier staan naast elkaar. Duim en ringvinger duwen ze naar elkaar toe, de
## vingertoppen tillen de binnenranden op, en de fiches vallen om en om in elkaar. Daarna gaat de bovenste helft
## eraf en ernaast, en nog een keer. De volgorde klopt echt: na drie keer schudden liggen acht fiches weer op kleur.
##   1 beginner: langzaam, twee keer; soms springt de bovenste eraf.   2 geoefend: drie keer, vlot.
##   3 meester: zes keer, snel, en de afgenomen helft draait een slag tussen de vingers.

const P = preload("trick_player.gd")
const M = preload("trick_moves.gd")
const COLORS := [100, 100, 100, 100, 1000, 1000, 1000, 1000]
const N := 4
const IN := 0.85
const OUT := 0.55
const MERGE := [0.0, 1.25, 0.62, 0.36]
const CUT := [0.0, 1.15, 0.58, 0.36]
const TIMES := [0, 2, 3, 6]
const SLIP := 0.68               # beginner: op dit punt van het samenvoegen springt de bovenste eraf

static func secs(level: int, fail: bool) -> float:
	return IN + TIMES[level] * MERGE[level] + (TIMES[level] - 1) * CUT[level] + OUT + (M.FETCH + 0.35 if fail else 0.0) + 0.15

## Welke pas op tijd t: [soort, deel 0..1, ronde, seconden sinds het begin van de pas].
static func _where(p, t: float) -> Array:
	var x := t - IN
	if x < 0.0:
		return ["in", t / IN, 0, t]
	for k in TIMES[p.level]:
		if x < MERGE[p.level]:
			return ["merge", x / MERGE[p.level], k, x]
		x -= MERGE[p.level]
		if k == 0 and p.fail:
			if x < M.FETCH + 0.35:
				return ["fetch", 0.0, k, x]
			x -= M.FETCH + 0.35
		if k < TIMES[p.level] - 1:
			if x < CUT[p.level]:
				return ["cut", x / CUT[p.level], k, x]
			x -= CUT[p.level]
	return ["out", clampf(x / OUT, 0.0, 1.0), TIMES[p.level] - 1, x]

static func look(p) -> Vector3:
	return M.felt_spot(p)

static func hands(p, t: float) -> void:
	var s := M.felt_spot(p)
	var w := _where(p, t)
	var q := s
	var back := 0.0
	match w[0]:
		"in": q.y += M.enter(w[1], 0.35, 1.0)[0]
		"merge": q.y += 0.008 * P.ss(0.4, 0.9, w[1])
		"cut": q += _top(w[1]) * 0.6 + Vector3.UP * 0.014 * (1.0 - P.ss(0.6, 0.9, w[1]))
		"fetch":
			var f := _slip(p, w[3])
			if f[1] != null:
				q = q.lerp((f[1] as Vector3) - Vector3.UP * 0.008, P.ss(0.35, 0.8, w[3]) * (1.0 - P.ss(1.6, 1.85, w[3])))
		"out":
			var l := M.leave(w[1], 0.2, 1.0)
			q.y += l[0]
			back = l[2]
	# duim ver genoeg voor het buitenste stapeltje zolang ze naast elkaar staan
	M.felt_hand(p, q + Vector3(0.012, -0.01, -0.004) * _apart(w), back)

static func _apart(w: Array) -> float:
	match w[0]:
		"in": return P.ss(0.3, 0.9, w[1])
		"merge": return 1.0 - P.ss(0.3, 0.8, w[1])
		"cut": return P.ss(0.75, 1.0, w[1])
	return 0.0

## Waar de afgenomen helft is t.o.v. zijn plek boven op de stapel.
static func _top(u: float) -> Vector3:
	var side := P.ss(0.2, 0.7, u)
	var y := 0.012 * P.ss(0.12, 0.4, u) - (0.012 + P.H * N) * P.ss(0.6, 0.86, u)
	return M.E * -(P.R + 0.001) * side + Vector3.UP * y

## De gevallen fiche tijdens "fetch" (x seconden na het samenvoegen).
static func _slip(p, x: float) -> Array:
	var top := M.felt_spot(p) + Vector3.UP * P.H * 7.5
	return M.slip(p, top, top, x + (1.0 - SLIP) * MERGE[1], 0.75)

## Volgorde (onder naar boven) na k keer perfect schudden.
static func _order(k: int) -> Array:
	var o := [0, 1, 2, 3, 4, 5, 6, 7]
	for i in k:
		var z := []
		for j in N:
			z.append(o[j])
			z.append(o[j + N])
		o = z
	return o

static func pose(p, t: float) -> void:
	var h = p.hand["L"]
	var s := M.felt_spot(p)
	var w := _where(p, t)
	if w[0] == "in" or w[0] == "merge":
		_riffle(p, h, s, w)
		return
	var u: float = w[1]
	var up := Vector3.UP
	var half := P.R + 0.001
	var r: float = P.R + h.PAD * h.thick
	# een stapel van acht
	var o := _order(w[2] + 1)
	var top := Vector3.ZERO            # verplaatsing van de bovenste en de onderste helft
	var low := Vector3.ZERO
	var spin := 0.0
	var grow := 1.0
	var f := []
	match w[0]:
		"cut":
			top = _top(u)
			low = M.E * half * P.ss(0.2, 0.7, u)              # de onderste helft schuift de andere kant op
			spin = TAU * P.ss(0.22, 0.78, u) if p.level == 3 else 0.0
			if u > 0.86:
				p.sound("c%d" % w[2], 0.0, s, "chip_click", -20.0)
		"out":
			var l := M.leave(u, 0.2, 1.0)
			top = Vector3(0.0, l[0], l[2])
			low = top
			grow = l[1]
		"fetch":
			f = _slip(p, w[3])
	for n in N * 2:
		if n == 7 and not f.is_empty():
			p.chip_xf(o[n], f[0])
			continue
		p.chip(o[n], s + (top if n >= N else low) + up * P.H * (n + 0.5), up, 0.4 * o[n] + (spin if n >= N else 0.0), grow)
	match w[0]:
		"cut":
			M.grip(h, s + top + up * P.H * (N + 2.0), 0.006 * (1.0 - P.ss(0.0, 0.14, u)) + 0.006 * P.ss(0.86, 0.95, u))
			if u > 0.8:
				# meteen weer klaar voor de volgende keer: de duim gaat naar het andere stapeltje
				var a: Array = h.copy()
				_outside(h, s, half, r + 0.008, up * P.H * 2.0, 0.0)
				h.blend(a, P.ss(0.82, 1.0, u))
		"fetch":
			M.grip(h, s + up * P.H * 3.5, 0.01)
			if f[1] != null:
				var a: Array = h.copy()
				M.grip(h, f[1], f[2])
				h.blend(a, P.ss(0.35, 0.7, w[3]) * (1.0 - P.ss(1.6, 1.85, w[3])))
			p.sound("slip", 0.0, M.side_spot(p), "chip_call", -19.0)
			p.sound("put", t - w[3] + 1.45, s, "chip_click", -18.0)
		"out":
			M.grip(h, s + top + up * P.H * 3.5)

## Twee stapeltjes, elk `sep` van het midden: duim en wijsvinger om het ene, middelvinger, ringvinger en pink om het andere.
static func _outside(h, s: Vector3, sep: float, r: float, y: Vector3, lift: float) -> void:
	var k := clampf(sep / P.R, 0.0, 1.0)          # 1 = los naast elkaar, 0 = een stapel
	var a := s + M.E * sep + y
	var b := s - M.E * sep + y
	var up := Vector3.UP * lift
	h.reach(0, a + (M.E * 0.72 - M.FWD * 0.69) * r)
	h.reach(1, a + (M.E * lerpf(0.5, 0.05, k) + M.FWD * lerpf(0.85, 1.0, k)) * r + up)
	h.reach(2, b + (M.E * lerpf(-0.2, 0.25, k) + M.FWD).normalized() * r + up)
	h.reach(3, b + (M.E * lerpf(-0.85, -0.6, k) + M.FWD * lerpf(0.65, 0.8, k)).normalized() * r)
	h.reach(4, b + (M.E * -1.0 + M.FWD * lerpf(0.05, 0.2, k)).normalized() * r)

## Samenvoegen van twee stapeltjes.
static func _riffle(p, h, s: Vector3, w: Array) -> void:
	var up := Vector3.UP
	var lift := 0.0
	var grow := 1.0
	var m := 0.0
	if w[0] == "in":
		var e := M.enter(w[1], 0.35, 1.0)
		lift = e[0]
		grow = e[1]
	else:
		m = w[1]
	var o := _order(w[2])
	var push := P.ss(0.2, 0.78, m)
	var sep := (P.R + 0.001) * (1.0 - push)
	var bend := P.ss(0.0, 0.2, m)                          # binnenranden omhoog
	for j in N:
		for b in 2:
			var i: int = o[j + N * b]
			var sg := 1.0 if b == 0 else -1.0                 # stapel 0 ligt aan de duimkant
			var n := 2 * j + b                                # plek in de geschudde stapel
			var fall := P.ss(0.44 + 0.05 * n, 0.5 + 0.05 * n, m)      # om en om, van onder naar boven
			var outer := lerpf(P.H * j, P.H * n, P.ss(0.2, 0.5, m))
			var inner := lerpf(P.H * j, P.H * n, P.ss(0.05, 0.3, m)) + (0.006 + 0.0012 * n) * bend * (1.0 - fall)
			if p.fail and w[0] == "merge" and n == 7 and m > SLIP:
				var top := s + up * P.H * 7.5
				p.chip_xf(i, M.slip(p, top, top, (m - SLIP) * MERGE[1], 9.0)[0])
				continue
			var tilt := asin(clampf((inner - outer) / (P.R * 2.0), -0.6, 0.6))
			var c := s + M.E * sg * sep + up * ((inner + outer) * 0.5 + P.H * 0.5 + lift)
			p.chip(i, c, Basis(M.FWD, sg * tilt) * up, 0.4 * i, grow)
			if fall > 0.5:
				p.sound("r%d_%d" % [w[2], n], 0.0, c, "chip_click", -21.0 - 2.0 * (n % 2))
	var open := 0.008 * (1.0 - P.ss(0.0, 0.12, m)) + 0.006 * P.ss(0.9, 1.0, m)
	_outside(h, s, sep, P.R + h.PAD * h.thick + open, up * (P.H * lerpf(2.0, 3.5, push) + lift), 0.006 * bend * (1.0 - push))
