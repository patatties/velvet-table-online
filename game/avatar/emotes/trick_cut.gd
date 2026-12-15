extends RefCounted
## Stapel knippen: de bovenste helft gaat eraf en ernaast, de onderste komt erbovenop, met een hand. De twee kleuren laten zien
## dat er echt geknipt wordt.
##   1 beginner: langzaam, twee keer, de stapel staat scheef; soms glijdt de bovenste eraf.   2 geoefend: drie keer.
##   3 meester: snel, elke helft draait een slag in de lucht, en de laatste keer vallen de fiches een voor een uit de hand.

const P = preload("trick_player.gd")
const M = preload("trick_moves.gd")
const COLORS := [5000, 5000, 5000, 5000, 5, 5, 5, 5]
const N := 4
const IN := 0.85
const OUT := 0.55
const CUT := [0.0, 2.3, 1.25, 0.78]
const TIMES := [0, 2, 3, 5]
const RAIN := 0.75
const LOFT := 0.05               # meester: zo hoog houdt hij de bovenste helft voor hij ze laat vallen
const SLIP := 0.9                # beginner: op dit punt van de knip glijdt de bovenste eraf

static func secs(level: int, fail: bool) -> float:
	return IN + CUT[level] * TIMES[level] + (RAIN if level == 3 else 0.0) + (M.FETCH + 0.35 if fail else 0.0) + OUT + 0.15

static func look(p) -> Vector3:
	return M.felt_spot(p)

static func _where(p, t: float) -> Array:
	var x := t - IN
	if x < 0.0:
		return ["in", t / IN, 0, t]
	var c: float = CUT[p.level]
	for k in TIMES[p.level]:
		if x < c:
			return ["cut", x / c, k, x]
		x -= c
		if k == 0 and p.fail:
			if x < M.FETCH + 0.35:
				return ["fetch", 0.0, 1, x]
			x -= M.FETCH + 0.35
	if p.level == 3:
		if x < RAIN:
			return ["rain", x / RAIN, TIMES[3], x]
		x -= RAIN
	return ["out", clampf(x / OUT, 0.0, 1.0), TIMES[p.level], x]

## Plek van de hele stapel na k keer knippen (om en om links en rechts).
static func _spot(p, k: int) -> Vector3:
	return M.felt_spot(p) + M.E * ((P.R + 0.003) * (1.0 if k % 2 == 0 else -1.0))

## Tijdens een knip: [onderkant eerste helft, onderkant tweede helft, welke de hand vast heeft (0..1), opening, draai 1, draai 2].
static func _halves(p, u: float, k: int) -> Array:
	var a := _spot(p, k)
	var b := _spot(p, k + 1)
	var up := Vector3.UP
	var x := P.ss(0.12, 0.4, u)
	var first := a.lerp(b, P.ss(0.1, 0.9, x)) + up * (P.H * N * (1.0 - P.ss(0.45, 1.0, x)) + 0.03 * sin(x * PI))
	var y := P.ss(0.6, 0.9, u)
	var second := a.lerp(b, P.ss(0.15, 0.85, y)) + up * (P.H * N * P.ss(0.0, 0.5, y) + 0.034 * sin(y * PI))
	var open := 0.01 * (1.0 - P.ss(0.0, 0.1, u)) + 0.012 * (P.ss(0.4, 0.46, u) - P.ss(0.54, 0.6, u)) + 0.01 * P.ss(0.9, 0.96, u)
	return [first, second, P.ss(0.42, 0.57, u), open, TAU * x, TAU * y]

## De gevallen fiche tijdens "fetch".
static func _slip(p, x: float) -> Array:
	var top := _spot(p, 1) + Vector3.UP * P.H * 7.5
	return M.slip(p, top, top, x + (1.0 - SLIP) * CUT[1], 0.6)

static func hands(p, t: float) -> void:
	var w := _where(p, t)
	var q := _spot(p, w[2])
	var back := 0.0
	match w[0]:
		"in": q.y += M.enter(w[1], 0.35, 1.0)[0]
		"cut":
			var l := _halves(p, w[1], w[2])
			q = (l[0] as Vector3).lerp(l[1], l[2]) + Vector3.UP * 0.022 * sin(l[2] * PI)
			q.y -= P.H * N * (1.0 - P.ss(0.0, 0.15, w[1])) * 0.5
		"fetch":
			var f := _slip(p, w[3])
			if f[1] != null:
				q = q.lerp((f[1] as Vector3) - Vector3.UP * 0.008, P.ss(0.3, 0.7, w[3]) * (1.0 - P.ss(1.6, 1.85, w[3])))
		"rain": q.y += LOFT * (P.ss(0.0, 0.2, w[1]) - 0.7 * P.ss(0.8, 1.0, w[1]))
		"out":
			var l := M.leave(w[1], 0.2, 1.0)
			q.y += l[0]
			back = l[2]
	M.felt_hand(p, q, back)

## Beginner: de fiches liggen niet netjes op elkaar.
static func _mess(p, i: int, k: int) -> Vector3:
	var m: float = [0.0, 0.0022, 0.0006, 0.0][p.level]
	return Vector3(sin(i * 12.9 + k * 4.1), 0.0, cos(i * 7.3 + k * 2.7)) * m

static func pose(p, t: float) -> void:
	var h = p.hand["L"]
	var w := _where(p, t)
	var u: float = w[1]
	var k: int = w[2]
	var up := Vector3.UP
	var s := _spot(p, k)
	var o := [0, 1, 2, 3, 4, 5, 6, 7] if k % 2 == 0 else [4, 5, 6, 7, 0, 1, 2, 3]
	if w[0] == "cut":
		_cut(p, h, u, k, o)
		return
	var lift := Vector3.ZERO
	var grow := 1.0
	var f := []
	var loft := 0.0
	match w[0]:
		"in":
			var e := M.enter(u, 0.35, 1.0)
			lift.y = e[0]
			grow = e[1]
		"out":
			var l := M.leave(u, 0.2, 1.0)
			lift = Vector3(0.0, l[0], l[2])
			grow = l[1]
		"fetch": f = _slip(p, w[3])
		"rain": loft = LOFT * P.ss(0.0, 0.2, u)
	for n in N * 2:
		if n == 7 and not f.is_empty():
			p.chip_xf(o[n], f[0])
			continue
		var c := s + lift + up * P.H * (n + 0.5) + _mess(p, o[n], k)
		if w[0] == "rain" and n >= N:
			# de duim laat ze een voor een los: vrije val op de stapel eronder
			var v := maxf(u - (0.3 + 0.11 * (n - N)), 0.0) * RAIN
			c.y += maxf(loft - 0.5 * M.G * v * v, 0.0)
			if v > sqrt(2.0 * LOFT / M.G):
				p.sound("d%d" % n, 0.0, c, "chip_click", -19.0)
		p.chip(o[n], c, up, 0.5 * o[n], grow)
	match w[0]:
		"rain":
			M.grip(h, s + up * (loft + P.H * 6.5), 0.004 * P.ss(0.25, 0.4, u) + 0.008 * P.ss(0.75, 0.9, u))
		"fetch":
			M.grip(h, s + up * P.H * 5.0, 0.012)
			if f[1] != null:
				var a: Array = h.copy()
				M.grip(h, f[1], f[2])
				h.blend(a, P.ss(0.3, 0.65, w[3]) * (1.0 - P.ss(1.6, 1.85, w[3])))
			p.sound("slip", 0.0, M.side_spot(p), "chip_call", -19.0)
		_:
			M.grip(h, s + lift + up * P.H * 5.0, 0.01 * P.ss(0.8, 1.0, u) if w[0] == "in" else 0.0)

static func _cut(p, h, u: float, k: int, o: Array) -> void:
	var up := Vector3.UP
	var l := _halves(p, u, k)
	for n in N * 2:
		if p.fail and k == 0 and n == N - 1 and u > SLIP:
			var top := _spot(p, 1) + up * P.H * 7.5
			p.chip_xf(o[n], M.slip(p, top, top, (u - SLIP) * CUT[1], 9.0)[0])
			continue
		var d: Vector3 = l[0] if n >= N else l[1]
		var tw: float = 0.0
		if p.level == 3:
			tw = l[4] if n >= N else l[5]
		var m := _mess(p, o[n], k).lerp(_mess(p, o[n], k + 1), P.ss(0.15, 0.35, u) if n >= N else P.ss(0.65, 0.85, u))
		p.chip(o[n], d + up * P.H * (n % N + 0.5) + m, up, 0.5 * o[n] + tw)
	M.grip(h, (l[0] as Vector3).lerp(l[1], l[2]) + up * (P.H * 2.0 + 0.022 * sin(l[2] * PI)), l[3])
	var s := _spot(p, k + 1)
	if u > 0.4:
		p.sound("a%d" % k, 0.0, s, "chip_call", -20.0)
	if u > 0.9:
		p.sound("b%d" % k, 0.0, s, "chip_bet", -20.0)
