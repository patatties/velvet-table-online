extends RefCounted
## Knokkelrol: de fiche rolt over de eerste kootjes van wijs-, middel- en ringvinger, en de duim brengt hem onder de hand
## door terug. Elke pas is een rol zonder slippen om een vinger: hij begint rechtop geklemd tussen twee vingers, ligt
## halverwege plat op de vinger en staat aan de andere kant weer rechtop (de booglengte om een vinger is bijna een fiche breed).
##   1 beginner: langzaam, heen en dezelfde weg terug, met haperingen; soms glipt hij weg.
##   2 geoefend: rondjes, vloeiend.   3 meester: snel, meer rondjes, en aan het einde springt hij op en vangt hij hem.

const P = preload("trick_player.gd")
const Moves = preload("trick_moves.gd")
const COLORS := [1000]
const ROLL := [0.0, 0.44, 0.24, 0.155]        # seconden per vinger, per niveau
const UNDER := [0.0, 0.0, 0.46, 0.3]
const LOOPS := [0, 1, 3, 4]
const AT := 0.55                 # plek op het eerste kootje waar de fiche rolt

## Opeenvolging van passen: [soort, begin, einde, vinger]. Een keer per uitvoering.
static func plan(level: int, fail: bool) -> Array:
	var l := []
	var t := [0.75]
	var add := func(kind: String, secs: float, f := 0): l.append([kind, t[0], t[0] + secs, f]); t[0] += secs
	var r: float = ROLL[level]
	add.call("up", 0.3)
	if level == 1:
		add.call("hold", 0.15)
		for f in [1, 2, 3]:
			if fail and f == 3:
				break
			add.call("roll", r * (1.0 if f != 2 else 1.25), f)
			add.call("gap", 0.1, f)
		if fail:
			add.call("drop", Moves.DROP_SECS)
		else:
			for f in [3, 2, 1]:
				add.call("back", r, f)
				add.call("gap", 0.07, f - 1)
			add.call("down", 0.35)
	else:
		for k in LOOPS[level]:
			for f in [1, 2, 3]:
				add.call("roll", r, f)
			add.call("under", UNDER[level])
		if level == 3:
			add.call("pop", 0.62)
		add.call("down", 0.28)
	add.call("end", 0.2)
	return l

static func secs(level: int, fail: bool) -> float:
	return plan(level, fail)[-1][2]

static func look(p) -> Vector3:
	return Moves.show_spot(p) + Vector3(-0.03, 0.02, -0.06)

static func hands(p, t: float) -> void:
	if not p.mem.has("plan"):
		p.mem["plan"] = plan(p.level, p.fail)
	var b: Vector3 = Moves.show_spot(p)
	# de hand deint een beetje mee met het rollen
	b += Vector3(0.004 * sin(t * 5.0), 0.003 * sin(t * 7.3), 0.0)
	var s: Array = _step(p, t)
	if s[0] == "pop":
		b.y -= 0.018 * sin(P.part(s[1], s[1] + 0.2, t) * PI) - 0.012 * sin(P.part(s[1] + 0.12, s[1] + 0.4, t) * PI)
	var tilt := 0.12
	p.aim("R", b, Vector3(-0.3, 0.3 + tilt, -1.0), Vector3(-0.12, -1.0, -0.25))
	if s[0] == "drop":
		Moves.drop_hand(p, s[1], t, b, Vector3(-0.3, 0.42, -1.0), Vector3(-0.12, -1.0, -0.25))

static func _step(p, t: float) -> Array:
	var l: Array = p.mem["plan"]
	for s in l:
		if t < s[2]:
			return s if t >= s[1] else ["wait", 0.0, l[0][1], 0]
	return l[-1]

static func pose(p, t: float) -> void:
	var h = p.hand["R"]
	var s: Array = _step(p, t)
	var u: float = P.part(s[1], s[2], t)
	# waar is de fiche: pos = aantal vingers dat hij gepasseerd is (0 = voor de wijsvinger .. 3 = na de ringvinger)
	var pos := 0.0
	match s[0]:
		"roll": pos = s[3] - 1.0 + _pace(u, p.level)
		"back": pos = s[3] - _pace(u, p.level)
		"gap": pos = s[3]
		"under": pos = 3.0
		"drop": pos = 2.0
	# vingers: een losse vuist met vlakke eerste kootjes; de vinger onder de fiche zakt iets, de volgende komt omhoog om hem
	# over te nemen
	var fist := [[0.42, 1.1, 0.5], [0.46, 1.12, 0.5], [0.5, 1.16, 0.5], [0.58, 1.2, 0.5]]
	var on: bool = s[0] in ["roll", "back", "gap", "hold"]
	for f in 4:
		var c: Array = fist[f].duplicate()
		if on:
			var x := pos - f                       # 0..1 als de fiche over deze vinger rolt
			c[0] += 0.1 * _bump(x - 0.5, 0.5) - 0.2 * _bump(x + 0.12, 0.42) - 0.07 * _bump(x - 1.1, 0.4)
			c[1] += 0.1 * _bump(x - 0.5, 0.5) - 0.18 * _bump(x + 0.12, 0.42)
		elif s[0] == "under":
			c[1] -= 0.25 * sin(u * PI)
		elif s[0] in ["down", "end"]:
			var k := P.ss(s[1], s[2], t) if s[0] == "down" else 1.0
			c = [c[0] + 0.35 * k, c[1] + 0.25 * k, c[2] + 0.2 * k]
		elif s[0] == "wait":
			c = [c[0] + 0.3, c[1] + 0.2, c[2] + 0.2]
		elif s[0] == "pop":
			var o := P.ss(s[1] + 0.05, s[1] + 0.2, t) - P.ss(s[2] - 0.12, s[2], t)
			c = [c[0] - 0.35 * o, c[1] - 0.75 * o, c[2] - 0.35 * o]
		h.curl(f + 1, c[0], c[1], c[2])
	var x := Transform3D.IDENTITY
	var g := 1.0
	var thumb = null                 # punt (handruimte) waar de duim heen gaat
	var low: Vector3 = _under(h, 0.0).origin + h.v(-0.012, -0.012, 0.0)
	match s[0]:
		"wait", "up":
			x = _palm(h).interpolate_with(_at(h, 0.0), P.ss(0.0, 1.0, u) if s[0] == "up" else 0.0)
			g = P.ss(0.35, 0.6, t)
			thumb = x.origin + _push(h, x)
		"hold", "gap", "roll", "back":
			x = _at(h, pos)
			# de duim zet de fiche aan en gaat dan vast onder de hand door naar de andere kant
			thumb = (x.origin + _push(h, x)).lerp(low, P.ss(0.1, 1.3, pos))
			if s[0] == "gap" or s[0] == "roll":
				p.sound("k%.2f" % s[1], s[2] - 0.02, h.out(x.origin), "chip_click", -24.0)
		"under":
			x = _under(h, u)
			thumb = x.origin + h.v(-0.006, -0.011, 0.004).lerp(_push(h, x), P.ss(0.6, 1.0, u))
		"pop":
			# omhoog met de duim, drie keer om, en terug in de hand
			var v0: Transform3D = _at(h, 0.0)
			var fly := P.part(s[1] + 0.12, s[2] - 0.1, t)
			var tf: float = (s[2] - 0.1 - s[1] - 0.12)
			var a0: Vector3 = p.mem.get("pop", h.out(v0.origin))
			if fly <= 0.0:
				p.mem["pop"] = h.out(v0.origin)
				x = v0
			elif fly < 1.0:
				var to: Vector3 = h.out(_palm(h).origin)
				var w := a0.lerp(to, fly) + Vector3.UP * 4.905 * tf * tf * fly * (1.0 - fly)
				x = Transform3D(v0.basis * Basis(Vector3.RIGHT, fly * TAU * 2.5), h.into(w))
			else:
				x = _palm(h)
			thumb = h.joint(0, 0) + h.v(0.05, 0.02 * P.ss(s[1], s[1] + 0.14, t) - 0.02, 0.035)
			p.sound("pop", s[1] + 0.12, a0)
			p.sound("catch", s[2] - 0.1, h.out(x.origin), "chip_click", -18.0)
		"down", "end":
			x = _at(h, 0.0).interpolate_with(_palm(h), P.ss(0.0, 1.0, u) if s[0] == "down" and not (p.level == 3) else 1.0)
			g = 1.0 - P.ss(s[2] - 0.12, s[2], t) if s[0] == "down" else 0.0
			thumb = x.origin + _push(h, x)
		"drop":
			Moves.drop_pose(p, h, 0, s[1], t, h.h * _at(h, 2.0), Vector3(0.0, 0.1, 0.25))
			return
	if thumb != null:
		h.reach(0, h.out(thumb))
	p.chip_xf(0, h.h * x, g)

## Rolsnelheid: bij de klem tussen twee vingers even langzamer (een beginner zoekt, een meester niet).
static func _pace(u: float, level: int) -> float:
	return lerpf(u, smoothstep(0.0, 1.0, u), [0.0, 1.0, 0.7, 0.4][level])

static func _bump(x: float, w: float) -> float:
	return 0.5 + 0.5 * cos(clampf(x / w, -1.0, 1.0) * PI)

## Duim tegen de fiche: aan de duimkant, onder het midden.
static func _push(h, _x: Transform3D) -> Vector3:
	return h.v(0.004, -0.008, 0.0105)

## Doorsnede van vinger f op de rolplek: [midden, lengteas, naar de duim, omhoog, straal] in handruimte.
static func _ring(h, f: int) -> Array:
	var c: Vector3 = h.joint(f, 0, AT)
	var ax: Vector3 = (h.rot[f][0] * h.seg[f][0]).normalized()
	var k: Vector3 = h.v(0, 0, 1)
	k = (k - ax * k.dot(ax)).normalized()
	var d: Vector3 = h.v(0, 1, 0)
	d = (d - ax * d.dot(ax) - k * d.dot(k)).normalized()
	return [c, ax, k, d, ([0.0, 0.0094, 0.0096, 0.009, 0.0082][f] as float) * h.size * h.thick + (h.thick - 1.0) * 0.012 + P.H * 0.5]

## Fiche tijdens de rol om vinger f, phi 0..PI. `turn`: hoeveel halve slagen hij al gemaakt heeft.
static func _around(h, f: int, phi: float, turn: int) -> Transform3D:
	var r := _ring(h, f)
	var n: Vector3 = r[2] * cos(phi) + r[3] * sin(phi)
	var t: Vector3 = r[3] * cos(phi) - r[2] * sin(phi)
	var rho: float = r[4]
	var c: Vector3 = r[0] + n * rho + t * rho * (PI * 0.5 - phi)
	var b := Basis(r[1], n, (r[1] as Vector3).cross(n))
	return Transform3D(b * Basis(Vector3.RIGHT, PI * turn), c)

## Plek bij `pos` gepasseerde vingers; rond een klem gemengd tussen de twee vingers die hem vasthouden.
static func _at(h, pos: float) -> Transform3D:
	var i := clampi(int(floor(pos)), 0, 2)
	var u := pos - i
	var x := _around(h, i + 1, u * PI, i)
	if u > 0.78 and i < 2:
		x = x.interpolate_with(_around(h, i + 2, 0.0, i + 1), (u - 0.78) / 0.44)
	elif u < 0.22 and i > 0:
		x = _around(h, i, PI, i - 1).interpolate_with(x, 0.5 + u / 0.44)
	return x

## Plat tegen de handpalm onder de vingers (verborgen in de vuist).
static func _palm(h) -> Transform3D:
	var r := _ring(h, 2)
	var b := Basis(r[1], r[3], (r[1] as Vector3).cross(r[3]))
	return Transform3D(b, h.joint(2, 0) + h.v(0.004, -0.021, 0.004))

## Terug onder de hand door: tussen ring en pink omlaag, plat op de duim naar de wijsvinger, en daar weer rechtop.
static func _under(h, u: float) -> Transform3D:
	var a := _at(h, 3.0)
	var z := _at(h, 0.0)
	var flat := _palm(h).basis
	var m1 := Transform3D(flat, h.joint(3, 0) + h.v(0.012, -0.026, -0.004))
	var m2 := Transform3D(flat, h.joint(1, 0) + h.v(0.014, -0.028, 0.006))
	if u < 0.35:
		return a.interpolate_with(m1, smoothstep(0.0, 1.0, u / 0.35))
	if u < 0.65:
		return m1.interpolate_with(m2, (u - 0.35) / 0.3)
	return m2.interpolate_with(z, smoothstep(0.0, 1.0, (u - 0.65) / 0.35))
