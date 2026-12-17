extends RefCounted
## Opgooien en vangen, met open hand. 1 beginner: een fiche, laag; soms ketst hij van de vingers.
## 2 geoefend: twee fiches die in de lucht uit elkaar gaan.  3 meester: drie, hoger, en hij grist ze van opzij uit de lucht.

const P = preload("trick_player.gd")
const M = preload("trick_moves.gd")
const COLORS := [100, 1000, 5]
const FIRST := 1.0
const AIR := [0.0, 0.4, 0.46, 0.54]
const STEP := [0.0, 1.35, 1.0, 0.95]
const TURNS := [0, 1, 2, 3]
const LAG := 0.05                # de volgende fiche komt zoveel later neer

static func _throws(level: int) -> Array:
	return [FIRST, FIRST + STEP[level]]

static func secs(level: int, fail: bool) -> float:
	if fail:
		return FIRST + AIR[1] + M.DROP_SECS
	return _throws(level)[-1] + AIR[level] + 2.0 * LAG * (level - 1) + 0.75

static func look(p) -> Vector3:
	return M.show_spot(p) + Vector3(-0.02, 0.16, -0.08)

static func hands(p, t: float) -> void:
	var b := M.show_spot(p) + Vector3(0.0, -0.03, 0.0)
	var th := _throws(p.level)
	var air: float = AIR[p.level]
	if p.fail and t > FIRST + air:
		M.drop_hand(p, FIRST + air, t, b, Vector3(-0.28, 0.1, -1.0), Vector3(-0.1, 1.0, 0.06))
		return
	var ca := [th[0] + air, th[1] + air]
	b.y += M.give(th, ca if p.level < 3 else [ca[0]], t, 0.8 + 0.1 * p.level)
	if p.level == 3 and t > th[1] + 0.1:
		# opzij, handpalm naar de vallende fiches, en ze met een zwaai naar het midden uit de lucht plukken
		var s := P.ss(th[1] + 0.1, th[1] + air * 0.72, t)
		var grab := P.ss(ca[1] - 0.13, ca[1] + 0.12, t)
		var q := b + Vector3(0.1 * s - 0.15 * grab, 0.1 * s - 0.1 * P.ss(ca[1] - 0.03, ca[1] + 0.28, t), 0.0)
		p.aim("R", q, Vector3(-0.28 + 0.2 * s, 0.1, -1.0), Vector3(-sin(s * PI * 0.5), cos(s * PI * 0.5) + 0.1, 0.06))
		return
	M.palm_up(p, "R", b)

static func pose(p, t: float) -> void:
	var h = p.hand["R"]
	var th := _throws(p.level)
	var n: int = p.level
	var air: float = AIR[n]
	if p.fail and t > FIRST + air:
		M.drop_pose(p, h, 0, FIRST + air, t, M.palm_spot(h).translated(Vector3(-0.02, 0.01, -0.03)), Vector3(0.0, 0.9, 0.0))
		return
	var end: float = p.dur - 0.45
	var k := -1
	var open := 0.0
	for i in 2:
		if t >= th[i]:
			k = i
		open = maxf(open, M._hump((t - th[i] - 0.03) / 0.14))
	var grab := n == 3 and k == 1
	var shut := 1.0 - P.ss(0.4, 0.75, t)
	if grab:
		shut = P.ss(th[1] + air - 0.04, th[1] + air + 0.16, t)
	else:
		shut = maxf(shut, P.ss(end, end + 0.2, t))
	M.palm_fingers(h, shut, open)
	var grow := P.ss(0.3, 0.45, t) * (1.0 - P.ss(end + 0.12, end + 0.24, t))
	for j in 3:
		if j >= n:
			p.hide(j)
			continue
		var spot: Transform3D = M.palm_spot(h, j)
		var x := spot
		var key := "f%d" % j
		var long := air + LAG * j
		var u: float = (t - th[k]) / long if k >= 0 else 2.0
		if u < 1.0:
			var from: Transform3D = p.mem.get(key, spot)
			var axis := Vector3(1, 0, 0.25 * (j - 1))
			x = M.fly(from, spot, u, long, TURNS[n] + (j % 2), axis)
			if grab:
				# het eerste stuk gaat recht omhoog en omlaag, de hand haalt hem in
				var plain := M.fly(from, from, u, long, 0.0)
				x.origin = plain.origin.lerp(x.origin, P.ss(0.6, 1.0, u))
			x.origin.x += 0.024 * (j - 0.5 * (n - 1)) * sin(u * PI)
		else:
			p.mem[key] = spot
		if k >= 0:
			p.sound("c%d_%d" % [k, j], th[k] + long, spot.origin, "chip_click", -18.0)
		p.chip_xf(j, x, grow)
