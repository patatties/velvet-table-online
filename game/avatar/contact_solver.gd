extends RefCounted
## ContactSolver: één contactlaag per beeld voor de avatar (WP3, PKR-manier).
## Harde capsules voor bovenlichaam, bovenarmen, onderarmen en handen tegen:
##   - de tafelrand en het vilt (tafelvolume),
##   - de buurman links/rechts (lateraal volume; eigen armen blijven aan de eigen kant),
##   - het glas op het bijzettafeltje (cilinder, behalve tijdens drinken),
##   - de fiches (eigen en die van de buren, behalve tijdens een chipgebaar),
##   - de eigen kaarten (kaartvlak op het vilt).
## De solver rekent één keer per beeld in AvatarActor._update (na het oplossen van de armen) en
## geeft per categorie de grootste penetraties terug (`last`), plus het maximum over de run (`peak`).
## Daarnaast levert hij de harde doelcorrecties (`clamp_hand`) die HandGuard elk beeld toepast
## voordat de arm naar zijn doel zoekt. Zo komen er geen per-gebaar offsets meer bij: elk doel
## (rail, kaarten, fiches, glas, mond) gaat door dezelfde volumes.

const Dims = preload("res://game/table_dims.gd")

## Harde capsulematen (m): het vaste deel van arm/hand/romp dat nooit door een ander volume mag.
## Mouw, manchet en schouderkussen (1-2 cm stof) vallen onder deze harde kern; de zachte tafelcontact-
## correctie (vingers/onderarm op het leer) zit in HandGuard.
const UPPER_R := 0.032        # bovenarm (harde kern)
const FORE_R := 0.018         # onderarm (harde kern)
const HAND_R := 0.022         # hand/palm (harde kern; vingers vallen binnen de hand-capsule)
const TORSO_R := 0.185        # romp/borst
## Laterale grens aan een buurkant (stoelmidden). Op de PKR-tafel (1,65 x 1,30 m, 8 stoelen) liggen de
## buurstoelen op ~0,74 m boogafstand (koorde 0,69-0,75 m; lateraal 0,62-0,71 m in de eigen stoelruimte).
## NEIGH_X = 0,42 m laat dus minstens 0,20 m tot het buurmidden over: de schouder + bovenarm van de buur
## (0,17 + 0,032 = 0,202 m) past er net niet in, en de eigen hand blijft via HAND_LIM/_reach_limit binnen
## 0,18-0,20 m aan de eigen kant. Zo geen valse positieven en geen arm door de buurman.
const NEIGH_X := 0.42
const HAND_LIM := 0.175       # polsdoel blijft binnen deze x-afstand bij een buur
const CARD_TOP := Dims.TOP_Y + 0.004
const CARD_HALF := Vector2(0.078, 0.052)

var a                            # AvatarActor
var last: Dictionary = {}        # grootste penetratie per categorie van dit beeld (m, 0 = vrij)
var peak: Dictionary = {}        # maximum over de hele run (voor tests/bewijs)
var frames := 0
var _g_ok := false
var _g_pos := Vector3.ZERO
var _g_h := 0.1
var _g_r := 0.033

func _init(actor) -> void:
	a = actor
	_reset()

func _reset() -> void:
	last = {"arm_table": 0.0, "arm_neighbor": 0.0, "hand_glass": 0.0, "hand_chips": 0.0,
		"hand_cards": 0.0, "hand_hands": 0.0, "torso_neighbor": 0.0, "torso_table": 0.0}
	peak = last.duplicate()
	frames = 0

## Leest het glas (cilinder) één keer per beeld; false als er geen glas is.
func _read_glass() -> void:
	_g_ok = false
	if not a._find_glass() or a._glass.is_empty():
		return
	var g = a._glass[0][0]
	if not is_instance_valid(g):
		return
	_g_pos = a._avatar_local((g as Node3D).global_position)
	var gh := 0.1
	var gr := 0.033
	if g is VisualInstance3D:
		var ab: AABB = (g as VisualInstance3D).get_aabb()
		gh = clampf(ab.size.y * (g as Node3D).scale.y, 0.05, 0.3)
		gr = clampf(ab.size.x * 0.5 * (g as Node3D).scale.x, 0.02, 0.055)
	_g_h = gh
	_g_r = gr
	_g_ok = true

## Harde doelcorrectie voor een polsdoel (aangeroepen door HandGuard.wrist, elk beeld).
## Het doel blijft binnen de eigen zone naast een buur en buiten het glas (behalve bij drinken).
func clamp_hand(side: String, p: Vector3, ws: float) -> Vector3:
	if not a.seated:
		return p
	if a.neighbor_side.get(side, false):
		# aan een buurkant blijft de hand (en daarmee de hele arm) binnen de eigen laterale zone
		p.x = clampf(p.x, -HAND_LIM, HAND_LIM)
	if _g_ok and not a._glass_hold and not a._drinking:
		# buiten het glas: de hand gaat er niet doorheen als hij langskomt (geldt ook tijdens andere gebaren)
		var reach := _g_r + HAND_R + 0.012
		var gy0 := _g_pos.y - 0.02
		var gy1 := _g_pos.y + _g_h + 0.02
		if p.y > gy0 and p.y < gy1:
			var d := Vector2(p.x - _g_pos.x, p.z - _g_pos.z)
			if d.length() < reach:
				var dir := d.normalized() if d.length() > 0.0005 else Vector2(1.0, 0.0)
				var q := dir * reach
				p.x = _g_pos.x + q.x
				p.z = _g_pos.z + q.y
	return p

## Capsules van één arm in avatar-ruimte: [[p0, p1, straal], ...]:
##   bovenarm, onderarm, handpalm (pols->knokkel) en vingers (knokkel->vingertop). De vingers zijn dun
##   (0,9 cm), zodat een vingertop op het vilt/de kaarten contact mag maken zonder als indringing te tellen.
func arm_capsules(side: String) -> Array:
	var pre := "Left" if side == "L" else "Right"
	var sh: Vector3 = a.local_xf(a.rig.bone(pre + "UpperArm")).origin
	var el: Vector3 = a.local_xf(a.rig.bone(pre + "LowerArm")).origin
	var hx: Transform3D = a.local_xf(a.rig.bone(pre + "Hand"))
	var wr: Vector3 = hx.origin
	var dir: Vector3 = -hx.basis.y.normalized()
	var kn: Vector3 = wr + dir * 0.075
	var tip: Vector3 = wr + dir * 0.145
	# echte vingertoppen (vorige sync) als ze beschikbaar zijn: dan klopt een gebogen hand ook
	var sum := Vector3.ZERO
	var n := 0
	if a.rig.has_method("bone_root_pos"):
		for f in range(1, 5):
			var tp: Vector3 = a.rig.bone_root_pos("Bip01 %s Finger%d2" % [pre, f])
			if tp != Vector3.ZERO:
				sum += tp
				n += 1
	if n >= 3:
		tip = sum / float(n)
		kn = wr.lerp(tip, 0.5)
	return [[sh, el, UPPER_R], [el, wr, FORE_R], [wr, kn, HAND_R], [kn, tip, HAND_R * 0.42]]

func torso_capsule() -> Array:
	var rig = a.rig
	var hips: Vector3 = a.local_xf(rig.bone("Hips")).origin
	var neck: Vector3 = a.local_xf(rig.bone("Neck")).origin
	return [hips + Vector3(0, 0.12, 0), neck, TORSO_R]

## Grootste indringing van een capsule in het tafelvolume (rand + vilt), 0 = vrij.
func _table_pen(cap: Array) -> float:
	var p0: Vector3 = cap[0]
	var p1: Vector3 = cap[1]
	var r: float = cap[2]
	var worst := 0.0
	for i in 5:
		var p: Vector3 = p0.lerp(p1, i * 0.25)
		if p.y < Dims.TABLE_UNDER - 0.03:
			continue
		var d: float = -p.z
		var u: float = d - float(a.rim_at(p.x))
		if u < -Dims.RAIL_R - r * 0.4:
			continue
		var surf: float = a.table_surface(p.x, maxf(d, a.rim_at(p.x) - Dims.RAIL_R))
		if surf < 0.0:
			surf = Dims.TOP_Y
		worst = maxf(worst, surf + r - p.y)
	return worst

## Grootste indringing van een capsule in het buurvolume aan `side` (x-vlak), 0 = vrij.
func _neighbor_pen(cap: Array, side: String) -> float:
	var sg := 1.0 if side == "R" else -1.0
	var p0: Vector3 = cap[0]
	var p1: Vector3 = cap[1]
	var r: float = cap[2]
	var worst := 0.0
	for i in 5:
		var pt: Vector3 = p0.lerp(p1, i * 0.25)
		worst = maxf(worst, sg * pt.x + r - NEIGH_X)
	return worst

func _glass_pen(cap: Array) -> float:
	if not _g_ok:
		return 0.0
	var p0: Vector3 = cap[0]
	var p1: Vector3 = cap[1]
	var r: float = cap[2]
	var worst := 0.0
	for i in 5:
		var p: Vector3 = p0.lerp(p1, i * 0.25)
		if p.y + r <= _g_pos.y or p.y - r >= _g_pos.y + _g_h:
			continue
		var d := Vector2(p.x - _g_pos.x, p.z - _g_pos.z).length()
		worst = maxf(worst, _g_r + r - d)
	return worst

func _chips_pen(cap: Array) -> float:
	var worst := 0.0
	var p0: Vector3 = cap[0]
	var p1: Vector3 = cap[1]
	var r: float = cap[2]
	if a.stack_cols.is_empty():
		return 0.0
	for i in 5:
		var p: Vector3 = p0.lerp(p1, i * 0.2)
		if p.y - r > 0.95 or p.y + r < Dims.TOP_Y - 0.02:
			continue
		for c in a.stack_cols:
			var cx: float = float(c[0])
			var cz: float = float(c[1])
			var top: float = float(c[2])
			if p.y - r >= top + 0.002:
				continue
			var d := Vector2(p.x - cx, p.z - cz).length()
			worst = maxf(worst, Dims.CHIP_R + r - d)
	return worst

func _cards_pen(cap: Array) -> float:
	if a.cards_local == null:
		return 0.0
	var c: Vector3 = a.cards_local
	var p0: Vector3 = cap[0]
	var p1: Vector3 = cap[1]
	var r: float = cap[2]
	var worst := 0.0
	for i in 5:
		var p: Vector3 = p0.lerp(p1, i * 0.25)
		if absf(p.x - c.x) > CARD_HALF.x + r or absf(p.z - c.z) > CARD_HALF.y + r:
			continue
		if p.y < Dims.TABLE_UNDER:
			continue
		# kaarten liggen plat op het vilt: door de kaarten heen = onder het kaartvlak (contact bovenop mag)
		worst = maxf(worst, CARD_TOP - p.y)
	return worst

## Hand-capsule tegen hand-capsule (links/rechts blijven gescheiden; handpalm en vingers).
func _hands_pen(cr: Array, cl: Array) -> float:
	var best := 9.0
	var rad := 0.0
	for i in range(2, cr.size()):
		for j in range(2, cl.size()):
			for k in [0, 1]:
				for l in [0, 1]:
					var p1: Vector3 = cr[i][k]
					var q1: Vector3 = cr[i][1]
					var p2: Vector3 = cl[j][l]
					var q2: Vector3 = cl[j][1]
					var d: float = _seg_seg(p1, q1, p2, q2)
					var r: float = float(cr[i][2]) + float(cl[j][2])
					if d - r < best - rad:
						best = d
						rad = r
	return maxf(0.0, rad - best)

static func _seg_seg(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> float:
	var d1 := q1 - p1
	var d2 := q2 - p2
	var r := p1 - p2
	var a := d1.dot(d1)
	var e := d2.dot(d2)
	var f := d2.dot(r)
	var s := 0.0
	var t := 0.0
	if a <= 0.000001 and e <= 0.000001:
		return p1.distance_to(p2)
	if a <= 0.000001:
		s = 0.0
		t = clampf(f / e, 0.0, 1.0)
	else:
		var c := d1.dot(r)
		if e <= 0.000001:
			t = 0.0
			s = clampf(-c / a, 0.0, 1.0)
		else:
			var b := d1.dot(d2)
			var denom := a * e - b * b
			s = clampf((b * f - c * e) / denom, 0.0, 1.0) if denom != 0.0 else 0.0
			t = (b * s + f) / e
			if t < 0.0:
				t = 0.0
				s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((b - c) / a, 0.0, 1.0)
	return ((p1 + d1 * s) - (p2 + d2 * t)).length()

## Meet alle capsules van dit beeld (één keer per frame) en houd het maximum bij.
func solve_frame(_dt: float) -> Dictionary:
	frames += 1
	_read_glass()
	var res := {"arm_table": 0.0, "arm_neighbor": 0.0, "hand_glass": 0.0, "hand_chips": 0.0,
		"hand_cards": 0.0, "hand_hands": 0.0, "torso_neighbor": 0.0, "torso_table": 0.0}
	if a.rig == null or a.avatar == null:
		last = res
		return last
	var cr := arm_capsules("R")
	var cl := arm_capsules("L")
	var caps := cr + cl
	for cap in caps:
		res["arm_table"] = maxf(res["arm_table"], _table_pen(cap))
		if _g_ok and not a._glass_hold and not a._drinking and a._t >= a._glass_back_until:
			res["hand_glass"] = maxf(res["hand_glass"], _glass_pen(cap))
		if not a.guard.chips_ok:
			res["hand_chips"] = maxf(res["hand_chips"], _chips_pen(cap))
		if a.rest_kind != "cards":
			res["hand_cards"] = maxf(res["hand_cards"], _cards_pen(cap))
	for sd in ["R", "L"]:
		if a.neighbor_side.get(sd, false):
			for cap in (cr if sd == "R" else cl):
				res["arm_neighbor"] = maxf(res["arm_neighbor"], _neighbor_pen(cap, sd))
	res["hand_hands"] = _hands_pen(cr, cl)
	var tc := torso_capsule()
	res["torso_table"] = maxf(0.0, _table_pen(tc))
	var tside := "R" if (tc[1] as Vector3).x > 0.0 else "L"
	if a.neighbor_side.get(tside, false):
		res["torso_neighbor"] = maxf(0.0, _neighbor_pen(tc, tside))
	last = res
	for k in res:
		peak[k] = maxf(float(peak.get(k, 0.0)), float(res[k]))
	return last

## Testhaak: wis het maximum (nieuwe meting).
func reset_peak() -> void:
	peak = last.duplicate()
	frames = 0
