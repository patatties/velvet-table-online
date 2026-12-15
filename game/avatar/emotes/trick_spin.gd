extends RefCounted
## Fiche laten tollen op het vilt: duim en middelvinger zetten hem rechtop en draaien hem weg. Hij tolt op zijn kant, gaat
## steeds schever en rolt uit op zijn rand: hoe platter, hoe sneller het rondgaan (zoals een echte munt).
##   1 beginner: slappe draai, hij valt gauw; soms klapt hij meteen om en moet het over.   2 geoefend: lang en mooi uitrollen.
##   3 meester: zet de tollende fiche stil met een vinger, geeft hem een nieuwe slinger en plukt hem tollend van het vilt.

const P = preload("trick_player.gd")
const M = preload("trick_moves.gd")
const COLORS := [5]
const IN := 0.8
const FLICK := 0.22
const PICK := 1.0
const SIDE := 2.498              # rechtop tussen duim (kant van het lichaam) en middelvinger (overkant)
const THUMB := Vector3(0.6, 0, 0.8)

## [duur van het tollen, hoeksnelheid, einde: "fall" uitrollen, "stop" vinger erop]
static func _runs(level: int, fail: bool) -> Array:
	match level:
		1: return [[0.45, 7.0, "fall"], [1.5, 17.0, "fall"]] if fail else [[1.6, 17.0, "fall"]]
		2: return [[2.9, 30.0, "fall"]]
	return [[1.25, 40.0, "stop"], [1.25, -40.0, "stop"]]

static func _gap(fail: bool) -> float:
	return 1.15 if fail else 0.3

static func secs(level: int, fail: bool) -> float:
	var t := IN
	for r in _runs(level, fail):
		t += FLICK + r[0]
	return t + _gap(fail) * (_runs(level, fail).size() - 1) + (PICK if level < 3 else 0.75) + 0.1

static func look(p) -> Vector3:
	return M.felt_spot(p)

## [soort, seconden in de pas, ronde]
static func _where(p, t: float) -> Array:
	if t < IN:
		return ["in", t, 0]
	var x := t - IN
	var l := _runs(p.level, p.fail)
	for k in l.size():
		if x < FLICK:
			return ["flick", x, k]
		x -= FLICK
		if x < l[k][0]:
			return ["spin", x, k]
		x -= l[k][0]
		if k < l.size() - 1:
			if x < _gap(p.fail):
				return ["again", x, k]
			x -= _gap(p.fail)
	return ["pick", x, l.size() - 1]

static func hands(p, t: float) -> void:
	var s := M.felt_spot(p) + Vector3.UP * P.R
	var w := _where(p, t)
	var x: float = w[1]
	var r: Array = _runs(p.level, p.fail)[w[2]]
	var q := s
	var back := 0.0
	var off := 0.0
	var high := 0.0
	match w[0]:
		"in": q.y += 0.05 * (1.0 - P.ss(0.45, 0.8, x))
		"spin":
			off = P.ss(0.0, 0.22, x)
			if r[2] == "stop":
				high = P.ss(r[0] - 0.4, r[0] - 0.12, x)
				off *= 1.0 - high
			elif p.fail and w[2] == 0:
				off *= 0.6
		"again":
			off = 0.0 if p.level == 3 else 0.6 * (1.0 - P.ss(0.1, 0.45, x))
			high = 1.0 - 0.6 * P.ss(0.0, 0.2, x) if p.level == 3 else 0.0
		"flick": high = 0.4 * (1.0 - P.ss(0.0, 0.12, x)) if p.level == 3 and w[2] > 0 else 0.0
		"pick":
			high = 1.0 - P.ss(0.0, 0.15, x) if p.level == 3 else 0.0
			if p.level < 3:
				off = 1.0 - P.ss(0.0, 0.35, x)
				q.y += 0.03 * P.ss(0.55, 0.8, x) - P.R * 0.7 * (P.ss(0.0, 0.35, x) - P.ss(0.5, 0.8, x))
				back = 0.04 * P.ss(0.6, 1.0, x)
			else:
				q.y += 0.06 * P.ss(0.1, 0.4, x)
				back = 0.04 * P.ss(0.3, 0.75, x)
	q += Vector3(-0.028, 0.04, 0.03) * off
	# de wijsvinger komt van boven op de rand: hand even hoger
	M.felt_hand(p, q + Vector3.UP * (-0.014 + 0.034 * high), back + 0.014 * high)

## Stand van de fiche na x seconden tollen. Alles is uitgerekend (geen natuurkundemotor): rechtop zakt het tempo langzaam,
## daarna valt hij om en loopt het rondrollen juist op tot hij plat ligt.
static func _spin(p, x: float, r: Array, dir0: float) -> Transform3D:
	var s := M.felt_spot(p)
	var d: float = r[0]
	var w0: float = r[1]
	var d1 := d
	if r[2] != "stop":
		d1 = d * (0.2 if absf(w0) < 10.0 else (0.45 if absf(w0) < 20.0 else 0.6))
	var a := minf(x, d1)
	var slow := 0.25 * w0 / maxf(d, 0.1)
	var psi := dir0 + w0 * a - 0.5 * slow * a * a
	var lean0 := 0.1 if r[2] != "stop" else 0.04
	var al := PI * 0.5 - lean0 * smoothstep(0.0, 1.0, a / d1)
	var body := 0.0
	var move := 0.012 * smoothstep(0.0, 1.0, a / d1)
	if x > d1:
		var u := x - d1
		var q := clampf(u / (d - d1), 0.0, 1.0)
		al = (PI * 0.5 - lean0) * pow(1.0 - q, 0.8)
		var turn := (w0 - slow * d1) * 0.5 * u + signf(w0) * 16.0 * (d - d1) * q * q * q
		body = -turn * cos(al)
		psi += turn
	var at := s + Vector3(cos(x * 2.1) - 1.0, 0.0, sin(x * 2.1)) * move + Vector3.UP * P.H * 0.5
	if r[2] == "stop":
		# de vinger remt hem af, met het vlak weer tussen duim en middelvinger
		var k := P.ss(d - 0.09, d, x)
		var end := dir0 + w0 * d - 0.5 * slow * d * d
		psi = lerpf(psi, SIDE + roundf((end - SIDE) / PI) * PI, k)
		al = lerpf(al, PI * 0.5, k)
	return M.lean(at, al, psi, body)

static func pose(p, t: float) -> void:
	var h = p.hand["L"]
	var s := M.felt_spot(p)
	var up := Vector3.UP
	var c := s + up * P.R
	var w := _where(p, t)
	var x: float = w[1]
	var l := _runs(p.level, p.fail)
	var r: Array = l[w[2]]
	var wind: float = -0.5 * signf(r[1])      # eerst een stukje terugdraaien, dan wegslaan
	var stand := SIDE
	var grow := 1.0
	var chip := Transform3D.IDENTITY
	var hold := 1.0                # duim en middelvinger aan de fiche
	var press := 0.0               # wijsvinger erbovenop
	var lie := false
	match w[0]:
		"in":
			c.y += 0.05 * (1.0 - P.ss(0.45, 0.8, x))
			grow = P.ss(0.32, 0.5, x)
			stand = SIDE + wind * P.ss(0.55, 0.8, x)
		"flick":
			stand = SIDE + wind * (1.0 - P.ss(0.0, 1.0, x / FLICK)) + 0.5 * r[1] * x * x / FLICK
			if w[2] > 0 and p.level == 3:
				press = 1.0 - P.ss(0.0, 0.1, x)
			p.sound("flick%d" % w[2], 0.0, s, "chip_click", -21.0)
		_:
			var y: float = x if w[0] == "spin" else float(r[0])
			chip = _spin(p, y, r, SIDE + 0.5 * r[1] * FLICK)
			hold = 1.0 - P.ss(0.0, 0.1, x) if w[0] == "spin" else 0.0
			if r[2] == "stop":
				press = P.ss(r[0] - 0.22, r[0] - 0.06, x) if w[0] == "spin" else 1.0
			elif w[0] == "spin":
				# uitrollen: tikjes die elkaar steeds sneller opvolgen
				for i in 5:
					p.sound("w%d_%d" % [w[2], i], t - x + r[0] * (0.78 + 0.05 * i - 0.004 * i * i), s, "chip_click", -27.0 + i)
			lie = r[2] != "stop"
	if w[0] == "again" and p.level == 3:
		# duim en middelvinger pakken hem weer, de wijsvinger blijft erop
		hold = P.ss(0.0, 0.12, x)
		var to := M.lean(s + up * P.H * 0.5, PI * 0.5, SIDE - wind * P.ss(0.12, 0.3, x))
		to.origin += (chip.origin - c) * (1.0 - P.ss(0.0, 0.2, x))
		chip = to
	elif w[0] == "again":
		# mislukt: oprapen en weer rechtop zetten
		var k := P.ss(0.55, 1.0, x)
		hold = P.ss(0.25, 0.5, x)
		var to := M.lean(s + up * P.H * 0.5, PI * 0.5, SIDE + wind)
		chip = Transform3D(Basis(chip.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), k)),
			chip.origin.lerp(to.origin, k) + up * 0.015 * sin(k * PI))
	elif w[0] == "pick":
		hold = P.ss(0.15, 0.4, x) if p.level < 3 else P.ss(0.0, 0.1, x)
		chip.origin += up * (0.05 * P.ss(0.48, 0.8, x) if p.level < 3 else 0.07 * P.ss(0.1, 0.4, x))
		chip.origin += Vector3(0, 0, 0.04) * (P.ss(0.55, 0.95, x) if p.level < 3 else P.ss(0.3, 0.7, x))
		grow = 1.0 - (P.ss(0.72, 0.9, x) if p.level < 3 else P.ss(0.5, 0.68, x))
	elif w[0] != "spin":
		chip = M.lean(c - up * (P.R - P.H * 0.5), PI * 0.5, stand)
	p.chip_xf(0, chip, grow)
	# losse hand die klaar hangt
	h.curls([[0.35, 0.6, 0.3], [0.5, 0.75, 0.4], [0.65, 0.85, 0.45], [0.75, 0.9, 0.5]])
	h.thumb(0.35, 0.25)
	var loose: Array = h.copy()
	var m := chip.origin
	var e := chip.basis.y.cross(up)                   # in het vlak van de fiche
	if (lie and w[0] != "spin") or e.length() < 0.1:
		e = THUMB
	e = e.normalized()
	if e.dot(THUMB) < 0.0:
		e = -e
	var rr: float = P.R + h.PAD * h.thick * 0.9 + 0.012 * (1.0 - hold)
	h.reach(0, m + e * rr)
	h.reach(2, m - e * rr)
	h.curl(1, 0.15, 0.55, 0.3, 0.12)          # wijsvinger erboven, los
	h.blend(loose, hold)
	if press > 0.0:
		var b: Array = h.copy()
		h.reach(1, m + up * (P.R + h.PAD * h.thick * 0.9 + 0.025 * (1.0 - press)))
		h.blend(b, press)
	if w[0] == "pick":
		var g: Array = h.copy()
		h.curls([[0.9, 1.25, 0.7], [0.95, 1.3, 0.7], [1.0, 1.3, 0.7], [1.05, 1.3, 0.7]])
		h.thumb(0.85, 0.5)
		h.blend(g, P.ss(0.65, 0.95, x) if p.level < 3 else P.ss(0.42, 0.7, x))
		p.sound("pick", t - x + 0.4, s, "chip_click", -24.0)
