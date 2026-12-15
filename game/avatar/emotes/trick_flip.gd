extends RefCounted
## Duimflip: de fiche ligt op de gebogen wijsvinger, de duim schiet eronder omhoog. Hij gaat tollend de lucht in en valt in de
## open hand, of meteen weer op de vinger voor de volgende.
##   1 beginner: een keer, laag; soms schiet hij scheef weg.  2 geoefend: twee keer.  3 meester: drie keer, hoger en sneller.

const P = preload("trick_player.gd")
const M = preload("trick_moves.gd")
const COLORS := [1000]
const FIRST := [0.0, 1.15, 1.1, 1.0]
const AIR := [[], [0.46], [0.42, 0.52], [0.36, 0.4, 0.6]]
const TURNS := [[], [3], [4, 6], [4, 5, 9]]
const REST := [0.0, 0.0, 0.34, 0.2]
const ASTRAY := 0.3              # beginner: zolang gaat de fiche nog mee voor hij scheef wegvalt

static func _throws(level: int) -> Array:
	var t: float = FIRST[level]
	var out := []
	for a in AIR[level]:
		out.append(t)
		t += a + REST[level]
	return out

static func secs(level: int, fail: bool) -> float:
	if fail:
		return FIRST[1] + ASTRAY + M.DROP_SECS
	return _throws(level)[-1] + AIR[level][-1] + 0.85

static func look(p) -> Vector3:
	return M.show_spot(p) + Vector3(-0.02, 0.15, -0.06)

static func hands(p, t: float) -> void:
	var b := M.show_spot(p) + Vector3(0.0, -0.02, 0.0)
	var th := _throws(p.level)
	var f := Vector3(-0.45, 0.02, -1.0)
	var palm := Vector3(-0.8, -0.35, 0.3)
	if p.fail and t > th[0] + ASTRAY:
		M.drop_hand(p, th[0] + ASTRAY, t, b, f, palm)
		return
	var air: Array = AIR[p.level]
	for k in th.size():
		b.y += -0.012 * M._hump((t - th[k] + 0.1) / 0.12) + 0.016 * M._hump((t - th[k] - 0.03) / 0.09)
		b.y -= 0.02 * M._hump((t - th[k] - air[k] - 0.06) / 0.1)
	# laatste keer: de hand draait open
	var o: float = P.ss(th[-1] + 0.1, th[-1] + air[-1] * 0.75, t) if not p.fail else 0.0
	p.aim("R", b + Vector3(0.0, -0.015, 0.0) * o, f.lerp(Vector3(-0.28, 0.1, -1.0), o), palm.normalized().slerp(Vector3(-0.1, 1.0, 0.06).normalized(), o))

## De fiche op de zijkant van de gebogen wijsvinger, boven de duim.
static func _perch(h) -> Transform3D:
	var k: Vector3 = h.v(0, 0, 1)
	var at: Vector3 = h.joint(1, 1, 0.1) + h.v(-0.004, 0.0, 0.0) + k * (0.0095 * h.size * h.thick + P.H * 0.5 + 0.001)
	var n: Vector3 = (k + h.v(0.12, 0, 0)).normalized()
	var x: Vector3 = h.v(1, 0, 0)
	x = (x - n * x.dot(n)).normalized()
	return h.h * Transform3D(Basis(x, n, x.cross(n)), at)

static func pose(p, t: float) -> void:
	var h = p.hand["R"]
	var th := _throws(p.level)
	var air: Array = AIR[p.level]
	if p.fail and t > th[0] + ASTRAY:
		M.drop_pose(p, h, 0, th[0] + ASTRAY, t, p.mem.get("last", _perch(h)), Vector3(0.0, -0.4, 0.0))
		return
	var k := -1
	var kick := 0.0                # duim: wegschieten en terug
	var cock := 0.0                # spannen
	for i in th.size():
		if t >= th[i]:
			k = i
		kick = maxf(kick, P.ss(th[i] - 0.035, th[i] + 0.02, t) * (1.0 - P.ss(th[i] + 0.12, th[i] + 0.28, t)))
		cock = maxf(cock, P.ss(th[i] - 0.25, th[i] - 0.12, t) * (1.0 - P.ss(th[i] - 0.035, th[i], t)))
	var last := k == th.size() - 1
	var o: float = P.ss(th[-1] + 0.06, th[-1] + air[-1] * 0.7, t) if not p.fail else 0.0
	var end: float = p.dur - 0.5
	# vuist met de wijsvinger als plankje
	h.curls([[0.75, 1.35, 0.75], [1.15, 1.45, 0.8], [1.25, 1.45, 0.8], [1.3, 1.45, 0.8]])
	var perch := _perch(h)
	var up: Vector3 = h.h.basis * h.v(0, 0, 1)
	var fw: Vector3 = h.h.basis * h.v(1, 0, 0)
	h.reach(0, perch.origin - up * (P.H * 0.5 + h.PAD * h.thick + 0.006 * cock) + fw * 0.011 + (up * 0.034 + fw * 0.012) * kick)
	var fist: Array = h.copy()
	M.palm_fingers(h, P.ss(end, end + 0.2, t) if not p.fail else 0.0, 0.6 * (1.0 - P.ss(end - 0.2, end, t)))
	h.blend(fist, o)
	var grow := P.ss(0.5, 0.75, t) * (1.0 if p.fail else 1.0 - P.ss(end + 0.12, end + 0.24, t))
	var x := perch
	if k < 0:
		p.mem["from"] = perch
		# eerst ligt hij onder de vingers, dan schuift de duim hem op zijn plek
		var hid := Transform3D(perch.basis, h.out(h.joint(1, 0, 0.6) + h.v(0.0, -0.03, 0.012)))
		x = hid.interpolate_with(perch, P.ss(FIRST[p.level] - 0.5, FIRST[p.level] - 0.22, t))
	else:
		var u: float = (t - th[k]) / air[k]
		x = M.palm_spot(h) if last and not p.fail else perch
		if u < 1.0:
			x = M.fly(p.mem.get("from", perch), x, u, air[k], TURNS[p.level][k], Vector3(1.0, 0.0, 0.15))
			if p.fail:
				x.origin += Vector3(-0.07, 0.03, -0.03) * u
		else:
			p.mem["from"] = x
		p.sound("f%d" % k, th[k], perch.origin, "chip_click", -19.0)
		if not p.fail:
			p.sound("c%d" % k, th[k] + air[k], x.origin, "chip_click", -22.0)
	p.mem["last"] = x
	p.chip_xf(0, x, grow)
