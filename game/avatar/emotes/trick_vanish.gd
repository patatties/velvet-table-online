extends RefCounted
## Fiche laten verdwijnen, zoals een goochelaar het echt doet: de rechterhand toont de fiche, legt hem in de linkerhand (niet
## echt: hij blijft onder de gebogen vingers van de rechterhand hangen), de linkerhand gaat dicht, weer open: leeg. Daarna
## plukt de rechterhand hem uit de lucht. Er verdwijnt dus niets: wie achter de speler zit, ziet het geheim.
##   1 beginner: traag; soms valt de fiche uit zijn hand terwijl de linkerhand opengaat.  2 geoefend: vloeiend.
##   3 meester: snel, en op het laatst ligt er ook een rode fiche in de lege hand.

const P = preload("trick_player.gd")
const M = preload("trick_moves.gd")
const COLORS := [1000, 5]
const TEMPO := [1.0, 1.3, 1.0, 0.82]
# tijdstippen (s, maal TEMPO)
const SHOW := 0.95
const PUT := 1.9
const AWAY := 2.7
const OPEN := 3.75
const PLUCK := 4.9
const FOUND := 5.5
const END := 6.5

static func secs(level: int, fail: bool) -> float:
	if fail:
		return (OPEN + 0.35) * TEMPO[1] + M.DROP_SECS
	return (END + 0.45) * TEMPO[level]

static func look(p) -> Vector3:
	return Vector3(0.0, M.show_spot(p).y, -0.4)

static func hands(p, t: float) -> void:
	var bad: float = p.dur - M.DROP_SECS
	var s: float = t / TEMPO[p.level]
	var b := M.show_spot(p)
	var l := M.show_spot(p, "L") + Vector3(0.035, -0.03, 0.0)
	# standen van de rechterhand: tonen (vingers omhoog), rug naar de tafel (de fiche zit erachter), boven de linkerhand
	var f_show := Vector3(-0.75, 0.45, -0.75)
	var p_show := Vector3(-0.4, -0.55, 0.75)
	var f_back := Vector3(-0.85, 0.05, -0.6)
	var p_back := Vector3(-0.15, -0.6, 0.8)
	var over := l + Vector3(0.115, 0.085, -0.04)
	var away := b + Vector3(0.02, -0.01, 0.0)
	var k := _keys([
		[0.0, b, f_back, p_back],
		[SHOW - 0.1, b + Vector3(-0.01, 0.05, -0.02), f_show, p_show],
		[PUT - 0.35, b + Vector3(-0.03, 0.06, -0.02), f_show, p_show],
		[PUT + 0.2, over, Vector3(-1.0, -0.2, -0.45), Vector3(-0.2, -1.0, 0.1)],
		[PUT + 0.5, over, Vector3(-1.0, -0.15, -0.45), Vector3(-0.2, -1.0, 0.1)],
		[AWAY + 0.25, away, f_back, p_back],
		[OPEN - 0.55, away, f_back, p_back],
		[OPEN - 0.25, b + Vector3(-0.07, 0.05, -0.05), f_back, p_back],
		[OPEN + 0.05, away, f_back, p_back],
		[PLUCK, away, f_back, p_back],
		[FOUND, b + Vector3(-0.02, 0.1, -0.04), f_show, p_show],
		[END - 0.2, b + Vector3(-0.02, 0.09, -0.04), f_show, p_show],
		[END + 0.3, b, f_back, p_back]], s)
	if p.fail and t > bad:
		M.drop_hand(p, bad, t, away, f_back, p_back)
	else:
		p.aim("R", k[0], k[1], k[2])
	# linkerhand: open, dicht, omhoog, leeg laten zien
	var f_up := Vector3(0.28, 0.1, -1.0)
	var p_up := Vector3(0.1, 1.0, 0.0)
	var f_empty := Vector3(0.3, -0.5, -0.9)          # vingers iets omlaag: de overkant kijkt in de handpalm
	var p_empty := Vector3(0.05, 0.9, -0.5)
	k = _keys([
		[0.0, l + Vector3(0, -0.02, 0), f_up, p_up],
		[PUT + 0.3, l, f_up, p_up],
		[AWAY, l, f_up, Vector3(0.35, 0.9, 0.0)],
		[OPEN - 0.5, l + Vector3(0.0, 0.05, -0.03), Vector3(0.4, 0.3, -1.0), Vector3(0.6, 0.6, 0.0)],
		[OPEN + 0.25, l + Vector3(-0.01, 0.085, -0.04), f_empty, p_empty],
		[END - 0.1, l + Vector3(-0.01, 0.08, -0.04), f_empty, p_empty],
		[END + 0.4, l, f_up, p_up]], s)
	p.aim("L", k[0], k[1], k[2])
	p.a.smile_add = -0.25 * P.ss(bad, bad + 0.3, t) if p.fail else 0.45 * P.ss(OPEN, OPEN + 0.4, s)

## Tussen standen [tijd, pols, vingers, handpalm]: [pols, vingers, handpalm] op tijd s.
static func _keys(l: Array, s: float) -> Array:
	for i in l.size() - 1:
		if s < l[i + 1][0]:
			var u := P.ss(l[i][0], l[i + 1][0], s)
			return [(l[i][1] as Vector3).lerp(l[i + 1][1], u), (l[i][2] as Vector3).normalized().slerp((l[i + 1][2] as Vector3).normalized(), u),
				(l[i][3] as Vector3).normalized().slerp((l[i + 1][3] as Vector3).normalized(), u)]
	return [l[-1][1], l[-1][2], l[-1][3]]

## Fiche tussen duim en vingertoppen, met het vlak naar de tafel.
static func _shown(h) -> Transform3D:
	var n := Vector3(0.12, 0.12, -1.0).normalized()
	var x := n.cross(Vector3.UP).normalized()
	return Transform3D(Basis(x, n, x.cross(n)), h.out(h.v(0.107, -0.05, 0.022) * h.size))

## Verborgen onder de gebogen middel- en ringvinger.
static func _hidden(h) -> Transform3D:
	var n: Vector3 = h.h.basis * h.v(0.1, 1, 0).normalized()
	var x: Vector3 = h.h.basis * h.v(1, -0.1, 0).normalized()
	return Transform3D(Basis(x, n, x.cross(n)), h.out(h.base[2] * 0.5 + h.base[3] * 0.5 + h.v(-0.014, -0.0185 * h.thick, 0.0)))

static func _pinch(h, x: Transform3D) -> void:
	var n: Vector3 = x.basis.y
	var q: Vector3 = h.h.basis * h.v(0.45, 0.9, 0.0)
	q = (q - n * q.dot(n)).normalized()
	var r: float = P.R + h.PAD * h.thick * 0.85
	h.reach(0, x.origin - q * r)
	h.reach(1, x.origin + q.rotated(n, 0.45) * r)
	h.reach(2, x.origin + q.rotated(n, -0.35) * r)

static func pose(p, t: float) -> void:
	var h = p.hand["R"]
	var l = p.hand["L"]
	var s: float = t / TEMPO[p.level]
	var bad: float = p.dur - M.DROP_SECS
	# links: open, dicht om niets, open
	var shut := P.ss(PUT + 0.3, AWAY - 0.05, s) * (1.0 - P.ss(OPEN - 0.1, OPEN + 0.3, s))
	if p.level == 3:
		shut = maxf(shut, P.ss(PLUCK - 0.25, PLUCK, s) * (1.0 - P.ss(FOUND + 0.15, FOUND + 0.45, s)))
	shut = maxf(shut, 0.35 * (1.0 - P.ss(0.3, 0.8, s)))
	if not p.fail:
		shut = maxf(shut, P.ss(END, END + 0.25, s))
	M.palm_fingers(l, shut, 0.75 * P.ss(OPEN - 0.05, OPEN + 0.3, s))
	if p.level == 3:
		p.chip_xf(1, M.palm_spot(l), P.ss(PLUCK, PLUCK + 0.1, s) * (1.0 - P.ss(END + 0.14, END + 0.26, s)))
	else:
		p.hide(1)
	if p.fail and t > bad:
		M.drop_pose(p, h, 0, bad, t, _hidden(h), Vector3.ZERO)
		return
	# rechts: de fiche zit bij de vingertoppen (1) of verborgen in de hand (0)
	var tip := P.ss(SHOW - 0.3, SHOW + 0.05, s) * (1.0 - P.ss(PUT + 0.12, PUT + 0.42, s)) + P.ss(PLUCK + 0.2, FOUND - 0.05, s) * (1.0 - P.ss(END - 0.1, END + 0.15, s))
	h.curls([[0.55, 0.8, 0.4], [0.75, 1.15, 0.6], [0.78, 1.18, 0.6], [0.78, 1.05, 0.5]])
	h.thumb(0.45, 0.3)
	if tip > 0.0:
		var a: Array = h.copy()
		h.curls([[0.4, 0.6, 0.3], [0.5, 0.7, 0.35], [0.45, 0.55, 0.3], [0.4, 0.45, 0.3]])
		_pinch(h, _shown(h))
		h.blend(a, tip)
	if s > END:
		var a: Array = h.copy()
		h.curls([[1.1, 1.3, 0.7], [1.1, 1.35, 0.7], [1.15, 1.35, 0.7], [1.2, 1.35, 0.7]])
		h.blend(a, P.ss(END, END + 0.25, s))
	var x := _hidden(h).interpolate_with(_shown(h), tip)
	p.chip_xf(0, x, P.ss(0.35, 0.5, s) * (1.0 - P.ss(END + 0.14, END + 0.26, s)))
	p.sound("found", (FOUND - 0.05) * TEMPO[p.level], x.origin, "chip_click", -20.0)
