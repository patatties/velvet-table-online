extends RefCounted
## Wat meerdere trucs delen: de plek waar een truc getoond wordt, vallen en oprapen, gooien en vangen, en vingers om een
## stapeltje. Alles zijn pure functies van de tijd.

const P = preload("trick_player.gd")
const Dims = preload("res://game/table_dims.gd")
const G := 9.81
const DROP_SECS := 2.3

static func _hump(x: float) -> float:
	return 0.5 + 0.5 * cos(clampf(x, -1.0, 1.0) * PI)

## Pols van de hand die iets laat zien: boven de rand, voor de borst.
static func show_spot(p, side := "R") -> Vector3:
	var sg := -1.0 if side == "L" else 1.0
	if not p.a.seated:
		return Vector3(sg * 0.16, 1.12, -0.28)
	return Vector3(sg * 0.15, p.a.table_y + 0.13, -(p.a.rim_at(sg * 0.15) + 0.02))

# ------------------------------------------------------------------ een gevallen fiche (beginner)

## Hier landt een gevallen fiche: boven op de leren rand.
static func land_spot(p) -> Vector3:
	var x := 0.07
	var z: float = -p.a.rim_at(x)
	return Vector3(x, p.floor_at(Vector3(x, 0, z)) + P.H * 0.5, z)

## Rechterhand bij een val: hij schrikt even, komt van opzij, pakt de fiche tussen duim en vingers en neemt hem mee.
## home, f0, palm0: waar de hand was (pols, vingers, handpalm).
static func drop_hand(p, t0: float, t: float, home: Vector3, f0: Vector3, palm0: Vector3) -> void:
	var s := land_spot(p)
	var u := t - t0
	var go := P.ss(0.5, 1.05, u)
	var k := go * (1.0 - P.ss(1.45, 1.95, u))
	var f := f0.normalized().slerp(Vector3(-0.92, -0.45, -0.25).normalized(), k)
	# terug gaat de hand met de palm omlaag: de fiche zit erin
	var rest := palm0.normalized().slerp(Vector3(-0.3, -1.0, 0.0).normalized(), P.ss(0.4, 1.0, u))
	var palm := rest.slerp(Vector3(-0.35, -1.0, 0.1).normalized(), k)
	var w := home.lerp(s + Vector3(0.135, 0.075, 0.035), k) + Vector3.UP * 0.03 * sin(k * PI)
	w.y += 0.012 * sin(P.part(0.0, 0.3, u) * PI)
	p.aim("R", w, f, palm)

static func drop_pose(p, h, i: int, t0: float, t: float, from: Transform3D, v0: Vector3) -> void:
	var u := t - t0
	if not p.mem.has("drop"):
		p.mem["drop"] = from
	var a: Transform3D = p.mem["drop"]
	var s := land_spot(p)
	var land := settle(s, 0.5, 0.0, 0.55)           # hij komt schuin neer, op zijn rand
	var fall := (v0.y + sqrt(v0.y * v0.y + 2.0 * G * maxf(a.origin.y - land.origin.y, 0.01))) / G
	# vingers: open van schrik, dan een pincet, dan dicht
	var go := P.ss(0.55, 1.1, u)
	var grab := P.ss(1.12, 1.36, u)
	var shut := P.ss(1.5, 1.95, u)
	var o := sin(P.part(0.0, 0.7, u) * PI)
	for f in 4:
		h.curl(f + 1, 0.5 - 0.3 * o + 0.35 * go * float(f > 1), 0.95 - 0.6 * o, 0.45 - 0.2 * o)
	h.thumb(0.4 + 0.2 * go, 0.3)
	var lie := settle(s, 0.0, 1.0, 1.0)
	var x := lie
	if u < fall:
		var q := u / fall
		x.origin = Vector3(lerpf(a.origin.x, s.x, q), a.origin.y + v0.y * u - 0.5 * G * u * u, lerpf(a.origin.z, s.z, q))
		x.basis = Basis(a.basis.get_rotation_quaternion().slerp(land.basis.get_rotation_quaternion(), q))
	elif u < fall + 0.55:
		x = settle(s, 0.5, u - fall, 0.55)
	var g := 1.0
	if go > 0.0:
		var near: Vector3 = s + Vector3(0.012, 0.002, P.R + h.PAD * h.thick)
		var far: Vector3 = s + Vector3(-0.012, 0.002, -P.R - h.PAD * h.thick)
		var wide := (1.0 - grab) * 0.016
		if u > 1.36:
			# vast tussen duim en vingers: de fiche gaat mee met de hand
			if not p.mem.has("pick"):
				p.mem["pick"] = [h.into(near), h.into(far), h.h.affine_inverse() * lie]
			var m: Array = p.mem["pick"]
			near = h.out(m[0])
			far = h.out(m[1])
			x = h.h * (m[2] as Transform3D)
		var out := (near - far).normalized() * wide
		var keep: Array = h.copy()
		h.reach(0, near + out + Vector3.UP * wide)
		h.reach(1, far - out + Vector3.UP * wide)
		h.reach(2, far - out + Vector3.UP * wide + h.h.basis * h.v(0.0, 0.0, -0.016))
		h.blend(keep, go)
		if shut > 0.0:
			var pinch: Array = h.copy()
			h.curls([[1.0, 1.3, 0.7], [1.0, 1.35, 0.7], [1.05, 1.35, 0.7], [1.1, 1.35, 0.7]])
			h.thumb(0.9, 0.5)
			h.blend(pinch, shut)
			g = 1.0 - P.ss(0.55, 0.95, shut)
	p.chip_xf(i, x, g)
	p.sound("fall", t0 + fall, s, "chip_call", -17.0)
	p.sound("pick", t0 + 1.36, s, "chip_click", -24.0)

## Uitrollen van een gevallen fiche: hij ligt scheef, rolt rond op zijn rand en komt plat (hoek neemt af, tempo loopt op).
static func settle(at: Vector3, tilt: float, u: float, secs: float) -> Transform3D:
	var q := clampf(u / secs, 0.0, 1.0)
	u = q * secs
	var al := tilt * pow(1.0 - q, 1.5)
	var psi := 16.0 * u + 30.0 * u * q
	return lean(at, al, psi, -psi * cos(al))

## Fiche die met een hoek `al` op zijn rand staat (0 = plat, PI/2 = rechtop), naar kant psi; `at` = midden als hij plat ligt.
static func lean(at: Vector3, al: float, psi: float, spin := 0.0) -> Transform3D:
	var up := Vector3(sin(al) * cos(psi), cos(al), sin(al) * sin(psi))
	var b := Basis(Quaternion(Vector3.UP, up)) if al > 0.0001 else Basis.IDENTITY
	var lift := Dims.CHIP_R * sin(al) + P.H * 0.5 * (cos(al) - 1.0)
	return Transform3D(b * Basis(Vector3.UP, spin), at + Vector3.UP * lift)

# ------------------------------------------------------------------ open hand (opgooien, doorgeven, duimflip)

## Handpalm omhoog, klaar om te gooien of te vangen.
static func palm_up(p, side: String, wrist: Vector3) -> void:
	var sg := -1.0 if side == "L" else 1.0
	p.aim(side, wrist, Vector3(-0.28 * sg, 0.1, -1.0), Vector3(-0.1 * sg, 1.0, 0.06))

## Fiche j (0 = onderste) op de handpalm, vlak voor de wortel van de vingers.
static func palm_spot(h, j := 0) -> Transform3D:
	var n: Vector3 = h.h.basis * h.v(0, -1, 0)
	var x: Vector3 = h.h.basis * h.v(1, 0, 0)
	var at: Vector3 = h.out(h.base[2] * 0.55 + h.base[3] * 0.45 + h.v(-0.015, -0.0165 * h.thick - P.H * (j + 0.5), 0.002))
	return Transform3D(Basis(x, n, x.cross(n)), at)

## Losse open hand met een kuiltje; `shut` 1 = dicht om de fiche, `open` = vingers strekken.
static func palm_fingers(h, shut: float, open := 0.0) -> void:
	for f in 4:
		h.curl(f + 1, lerpf(0.3 + 0.03 * f - 0.2 * open, 1.15, shut), lerpf(0.42 + 0.04 * f - 0.28 * open, 1.35, shut),
			lerpf(0.22 - 0.1 * open, 0.75, shut), 0.05 * (1.5 - f) * (1.0 - shut))
	h.thumb(lerpf(0.12, 0.85, shut), lerpf(0.15, 0.5, shut))

## Deinen van een gooiende hand: kort inveren en omhoog bij elke worp, meegeven bij elke vangst.
static func give(throws: Array, catches: Array, t: float, k := 1.0) -> float:
	var y := 0.0
	for r in throws:
		y += -0.036 * k * _hump((t - r + 0.15) / 0.14) + 0.03 * k * _hump((t - r - 0.02) / 0.11)
	for c in catches:
		y += 0.008 * _hump((t - c + 0.02) / 0.08) - 0.026 * _hump((t - c - 0.07) / 0.1)
	return y

## Vlucht: van `from` (waar hij losgelaten werd) naar `to` (waar de hand nu is), vrije val over `secs`, met hele slagen om `axis`.
static func fly(from: Transform3D, to: Transform3D, u: float, secs: float, turns: float, axis := Vector3.RIGHT) -> Transform3D:
	var at := from.origin.lerp(to.origin, u) + Vector3.UP * 0.5 * G * secs * secs * u * (1.0 - u)
	var q := from.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), smoothstep(0.6, 1.0, u))
	return Transform3D(Basis(axis.normalized(), turns * TAU * u) * Basis(q), at)

# ------------------------------------------------------------------ op het vilt (linkerhand, naast de eigen kaarten)

const E := Vector3(1, 0, 0)      # naar de duim van de linkerhand
const FWD := Vector3(0, 0, -1)

## Vrij stukje vilt links van de eigen kaarten (rechts ligt de eigen stapel, schuin links voor de dealerknop).
static func felt_spot(p) -> Vector3:
	var x := -0.128
	var z: float = -(p.a.rim_at(x) + 0.125)
	return Vector3(x, p.floor_at(Vector3(x, 0, z)), z)

## Linkerhand boven een punt op het vilt: pols boven de rand, vingers schuin omlaag.
static func felt_hand(p, q: Vector3, back := 0.0) -> void:
	back += 0.09 * (p.hand["L"].size - 1.0)      # langere vingers: hand iets verder weg
	p.aim("L", q + Vector3(-0.008, 0.084 + back * 0.5, 0.112 + back), Vector3(0.1, -0.38, -1.0), Vector3(0.05, -1.0, 0.38))

## Vingers om een stapeltje (midden `c` op gripshoogte); `open` = zoveel ruimte ertussen.
static func grip(h, c: Vector3, open := 0.0) -> void:
	var r: float = P.R + h.PAD * h.thick + open
	h.reach(0, c + (E * 0.6 - FWD * 0.8) * r)
	h.reach(1, c + (E * 0.5 + FWD * 0.85).normalized() * r)
	h.reach(2, c + (E * -0.2 + FWD).normalized() * r)
	h.reach(3, c + (E * -0.85 + FWD * 0.65).normalized() * r)
	h.reach(4, c + (E * -1.0 + FWD * 0.05).normalized() * (r + 0.002) + Vector3.UP * 0.002)

## Fiches tevoorschijn halen uit de dichte hand boven het vilt: [hoogte boven het vilt, grootte].
static func enter(t: float, t0: float, t1: float) -> Array:
	var u := P.part(t0, t1, t)
	return [0.05 * (1.0 - smoothstep(0.2, 1.0, u)), smoothstep(0.0, 0.3, u)]

## En weer mee terug: [hoogte, grootte, naar het lichaam].
static func leave(t: float, t0: float, t1: float) -> Array:
	var u := P.part(t0, t1, t)
	return [0.03 * smoothstep(0.0, 0.6, u), 1.0 - smoothstep(0.55, 0.9, u), 0.05 * smoothstep(0.2, 1.0, u)]

## Plek waar een fiche die van het stapeltje glipt terechtkomt, net voor de stapel.
static func side_spot(p) -> Vector3:
	return felt_spot(p) + Vector3(0.016, P.H * 0.5, -0.047)

const FETCH := 1.5
## Fiche die van een stapeltje glipt (u = seconden sinds het glippen): val, uitrollen; na `wait` haalt de hand hem op en legt
## hem op `top`. Geeft [stand, waar de hand heen gaat (of null), opening van de vingers].
static func slip(p, from: Vector3, top: Vector3, u: float, wait: float) -> Array:
	var s := side_spot(p)
	var fall := 0.17
	if u < fall:
		var q := u / fall
		var land := settle(s, 0.45, 0.0, 0.5)       # hij komt schuin neer, op zijn rand
		var b := land.basis.get_rotation_quaternion()
		return [Transform3D(Basis(Quaternion.IDENTITY.slerp(b, q)), from.lerp(land.origin, q) + Vector3.UP * 0.088 * q * (1.0 - q)), null, 0.0]
	var lie := settle(s, 0.45, u - fall, 0.5)
	var v := u - wait
	if v < 0.5:
		return [lie, s if v > 0.0 else null, 0.014]
	var k := smoothstep(0.58, 1.1, v)
	var c := s.lerp(top, k) + Vector3.UP * 0.03 * sin(k * PI)
	return [Transform3D(lie.basis, c), c, 0.014 * (1.0 - smoothstep(0.42, 0.55, v)) + 0.012 * smoothstep(1.12, 1.25, v)]
