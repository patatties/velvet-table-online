extends RefCounted
## Fiche van hand naar hand gooien, met een boogje. 1 beginner: hoog en bedachtzaam; soms grijpt de rechterhand mis.
## 2 geoefend: laag en vlot.  3 meester: twee fiches tegelijk die elkaar in de lucht kruisen.

const P = preload("trick_player.gd")
const M = preload("trick_moves.gd")
const COLORS := [5, 5000]
const FIRST := 1.05
const AIR := [0.0, 0.42, 0.32, 0.33]
const HOLD := [0.0, 0.5, 0.2, 0.14]
const TIMES := [0, 2, 4, 6]

static func secs(level: int, fail: bool) -> float:
	if fail:
		return FIRST + AIR[1] * 2.0 + HOLD[1] + M.DROP_SECS
	return FIRST + (TIMES[level] + (0.5 if level == 3 else 0.0)) * (AIR[level] + HOLD[level]) + 0.55

static func look(p) -> Vector3:
	return Vector3(0.0, M.show_spot(p).y + 0.05, -0.42)

## Worpen van fiche i: [loslaten, vangen, van, naar].
static func _flights(p, i: int) -> Array:
	var out := []
	var per: float = AIR[p.level] + HOLD[p.level]
	for k in TIMES[p.level]:
		var r: float = FIRST + per * (k + 0.5 * i)
		var a: bool = (int(k) + i) % 2 == 0
		out.append([r, r + AIR[p.level], "R" if a else "L", "L" if a else "R"])
	return out

static func _count(p) -> int:
	return 2 if p.level == 3 else 1

static func hands(p, t: float) -> void:
	var bad: float = p.dur - M.DROP_SECS
	for s in ["R", "L"]:
		var b := M.show_spot(p, s) + Vector3(0.0, -0.045, 0.0)
		if s == "R" and p.fail and t > bad:
			M.drop_hand(p, bad, t, b, Vector3(-0.28, 0.1, -1.0), Vector3(-0.1, 1.0, 0.06))
			continue
		var th := []
		var ca := []
		for i in _count(p):
			for f in _flights(p, i):
				if f[2] == s:
					th.append(f[0])
				if f[3] == s:
					ca.append(f[1])
		var y := M.give(th, ca, t, 0.75)
		var sg := 1.0 if s == "R" else -1.0
		M.palm_up(p, s, b + Vector3(-sg * 0.35 * maxf(y, 0.0), y, 0.0))

static func pose(p, t: float) -> void:
	var end: float = p.dur - 0.45
	var bad: float = p.dur - M.DROP_SECS
	var missed: bool = p.fail and t > bad
	for s in ["R", "L"]:
		if s == "R" and missed:
			continue
		var open := 0.0
		for i in _count(p):
			for f in _flights(p, i):
				if f[2] == s:
					open = maxf(open, M._hump((t - f[0] - 0.03) / 0.13))
		M.palm_fingers(p.hand[s], maxf(1.0 - P.ss(0.4, 0.75, t), P.ss(end, end + 0.2, t)), open)
	if missed:
		M.drop_pose(p, p.hand["R"], 0, bad, t, M.palm_spot(p.hand["R"]).translated(Vector3(-0.03, 0.012, -0.02)), Vector3(0.0, 0.7, 0.0))
		return
	var grow := P.ss(0.3, 0.45, t) * (1.0 - P.ss(end + 0.12, end + 0.24, t))
	for i in _count(p):
		var x: Transform3D = M.palm_spot(p.hand["R" if i == 0 else "L"])
		var key := "p%d" % i
		var air := false
		for f in _flights(p, i):
			if t < f[0]:
				break
			var to: Transform3D = M.palm_spot(p.hand[f[3]])
			var u: float = (t - f[0]) / AIR[p.level]
			var sg := 1.0 if f[2] == "R" else -1.0
			air = u < 1.0
			x = M.fly(p.mem.get(key, x), to, u, AIR[p.level], sg, Vector3.BACK) if air else to
			if air and p.level == 3:
				x.origin.z += 0.022 * sin(u * PI) * sg      # voor en achter elkaar langs
			p.sound("%s_%.2f" % [key, f[1]], f[1], to.origin, "chip_click", -22.0)
		if not air:
			p.mem[key] = x
		p.chip_xf(i, x, grow)
	if _count(p) < 2:
		p.hide(1)
