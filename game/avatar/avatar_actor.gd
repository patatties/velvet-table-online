extends Node3D
## AvatarActor: geeft een gebouwd personage (Node3D + AvatarRig) leven. Alles procedureel, geen animatiebestanden:
## ademen, kleine bewegingen, knipperen, kijken (met limieten), armen via two-bone IK naar handdoelen,
## gebaren (kaarten bekijken, fold, inzetten, all-in, check), stemmingen en emotes.
## Werkt met elke rig die de AvatarRig-methoden heeft (procedureel nu, later glTF).

const Social = preload("avatar_social.gd")
const ChipStack = preload("res://game/chip_stack.gd")

signal gesture_event(kind: String)      # "chips_grab", "chips_release", "peek_lift", "peek_drop", "fold_push", ...

# stemmingsparameters: lean (romp voorover), hp (kop-pitch), hr (kop-roll), smile, asym, press, lid, bi (brauw binnen),
# br (brauw omhoog), sh (schouder), br_amp/br_rate (ademhaling), fid (friemelen), blink (seconden), ped (kop-yaw)
const MOODS := [
	{"lean": 0.0, "hp": 0.0, "hr": 0.0, "smile": 0.28, "asym": 0.0, "press": 0.0, "lid": 0.82, "bi": 0.0, "br": 0.0, "sh": 0.0, "amp": 1.0, "rate": 0.21, "fid": 0.0, "blink": 4.2},
	{"lean": 0.09, "hp": -0.05, "hr": 0.0, "smile": 0.0, "asym": 0.0, "press": 0.45, "lid": 0.72, "bi": -0.3, "br": -0.15, "sh": 0.0, "amp": 0.7, "rate": 0.19, "fid": 0.0, "blink": 6.0},
	{"lean": -0.09, "hp": 0.07, "hr": 0.05, "smile": 0.5, "asym": 1.0, "press": 0.0, "lid": 0.72, "bi": 0.0, "br": 0.25, "sh": 0.0, "amp": 1.0, "rate": 0.18, "fid": 0.0, "blink": 4.8},
	{"lean": 0.05, "hp": -0.03, "hr": -0.03, "smile": -0.4, "asym": 0.0, "press": 0.85, "lid": 0.62, "bi": -0.85, "br": -0.3, "sh": 0.016, "amp": 1.5, "rate": 0.36, "fid": 1.0, "blink": 2.8},
	{"lean": 0.08, "hp": -0.17, "hr": -0.05, "smile": -0.6, "asym": 0.0, "press": 0.1, "lid": 0.6, "bi": 0.75, "br": -0.1, "sh": -0.018, "amp": 0.6, "rate": 0.16, "fid": 0.0, "blink": 3.6},
]

const SEAT_BASE_LEAN := 0.13

var rig
var avatar: Node3D
var seated := true
var mood := 0
var reach := 0.5                 # afstand van de stoel tot de tafelrand (voor de rustpositie van de handen)
var table_y := 1.018             # hoogte van de handpols op de rand van de tafel
var felt_y := 0.94               # idem boven het vilt
var rng := RandomNumberGenerator.new()

# armdoelen in avatar-lokale ruimte (de handpols), gebaren verplaatsen deze met tweens
var hand_r := Vector3.ZERO
var hand_l := Vector3.ZERO
var pron_r := 0.9
var pron_l := 0.9
var flex_r := 0.0
var flex_l := 0.0
var arm_w_r := 1.0
var arm_w_l := 1.0
# extra bewegingen van gebaren
var head_nod := 0.0
var head_shake := 0.0
var lean_add := 0.0
var smile_add := 0.0
var spine_yaw_add := 0.0

var _t := 0.0
var _p := {}                      # huidige (gladgestreken) stemmingsparameters
var _blink_t := 0.0
var _blink_next := 3.0
var _gaze_target := Vector3.ZERO
var _gaze_on := false
var _gaze_until := 0.0
var _rest_gaze := Vector3.ZERO
var _rest_gaze_on := false
var _head_yaw := 0.0
var _head_pitch := 0.0
var _eye_yaw := 0.0
var _eye_pitch := 0.0
var _sacc_next := 1.0
var _sacc := Vector2.ZERO
var _g_tween: Tween
var _glow := 0.0
var _glow_target := 0.0
var _mood_until := -1.0
var _mood_base := 0
var _phase := 0.0
var _chip: MeshInstance3D = null
var _chip_t := -1.0
var _shoulder_base := {}
var _last_mouth_q := Vector3(99, 99, 99)

func setup(p_avatar: Node3D, p_seated := true, seed_value := 0) -> void:
	avatar = p_avatar
	add_child(avatar)
	rig = avatar.get_meta("rig")
	rng.seed = seed_value if seed_value != 0 else randi()
	_phase = rng.randf() * 10.0
	seated = p_seated
	rig.set_stance(seated)
	for s in ["Left", "Right"]:
		var b: Node3D = rig.bone(s + "UpperArm")
		_shoulder_base[s] = b.position
	for k in MOODS[0]:
		_p[k] = MOODS[0][k]
	_blink_next = rng.randf_range(1.5, 4.5)
	_apply_rest()
	if seated:
		rig.set_hips(rig.dims["hips_seated"], 0.075)
	_update(0.0)

func set_stance(sit: bool) -> void:
	seated = sit
	rig.set_stance(sit)
	if sit:
		rig.set_hips(rig.dims["hips_seated"], 0.075)
	_apply_rest()

## Stoelpositie: afstand tot de tafelrand bepaalt waar de handen rusten.
func set_reach(dist: float) -> void:
	reach = dist
	_apply_rest()

func rest_target(side: String) -> Vector3:
	var sg := -1.0 if side == "L" else 1.0
	if seated:
		return Vector3(sg * 0.215, table_y, -clampf(reach - 0.115, 0.3, 0.62))
	# staand: armen langs het lichaam
	var sy: float = rig.dims["hips_standing"] + rig.dims["shoulder_y"]
	return Vector3(sg * (rig.dims["shoulder"] + rig.dims.get("stand_out", 0.035)), sy - rig.dims.get("stand_drop", 0.5), rig.dims.get("stand_z", 0.025))

func _apply_rest() -> void:
	if _g_tween != null:
		_g_tween.kill()
	hand_r = rest_target("R")
	hand_l = rest_target("L")
	var pr := 0.92 if seated else 0.1
	pron_r = pr
	pron_l = pr
	flex_r = 0.0
	flex_l = 0.0
	arm_w_r = 1.0
	arm_w_l = 1.0
	lean_add = 0.0
	head_nod = 0.0
	head_shake = 0.0
	smile_add = 0.0
	rig.set_hand_pose("R", "relaxed")
	rig.set_hand_pose("L", "relaxed")
	_remove_chip()

# ------------------------------------------------------------------ stemming, blik, glow

func set_mood(m: int, hold_seconds := -1.0) -> void:
	if not Social.mood_ok(m):
		return
	mood = m
	_mood_until = _t + hold_seconds if hold_seconds > 0.0 else -1.0

## Stemming die na `secs` terugvalt op de basisstemming.
func set_temp_mood(m: int, secs: float) -> void:
	set_mood(m, secs)

func set_base_mood(m: int) -> void:
	_mood_base = m
	if _mood_until < 0.0:
		mood = m

func look_at_point(world_pos: Vector3, secs := 1.6) -> void:
	_gaze_target = world_pos
	_gaze_on = true
	_gaze_until = _t + secs

func look_free() -> void:
	_gaze_on = false

func set_rest_gaze(world_pos: Vector3) -> void:
	_rest_gaze = world_pos
	_rest_gaze_on = true

func set_active(on: bool) -> void:
	_glow_target = 0.5 if on else 0.0

# ------------------------------------------------------------------ gebaren (tweens op de handdoelen)

func _new_gesture() -> Tween:
	if _g_tween != null and _g_tween.is_valid():
		_g_tween.kill()
	_g_tween = create_tween()
	_g_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return _g_tween

func _ev(kind: String) -> void:
	gesture_event.emit(kind)

func _finish_to_rest(tw: Tween, dur := 0.4) -> void:
	tw.tween_callback(func(): rig.set_hand_pose("R", "relaxed"); rig.set_hand_pose("L", "relaxed"); _remove_chip())
	tw.tween_property(self, "hand_r", rest_target("R"), dur)
	tw.parallel().tween_property(self, "hand_l", rest_target("L"), dur)
	tw.parallel().tween_property(self, "pron_r", 0.92 if seated else 0.1, dur)
	tw.parallel().tween_property(self, "pron_l", 0.92 if seated else 0.1, dur)
	tw.parallel().tween_property(self, "lean_add", 0.0, dur)
	tw.parallel().tween_property(self, "head_nod", 0.0, dur)
	tw.parallel().tween_property(self, "head_shake", 0.0, dur)
	tw.parallel().tween_property(self, "smile_add", 0.0, dur)
	tw.parallel().tween_property(self, "flex_r", 0.0, dur)

## Kaarten bekijken: hoek optillen. card_local = positie van de kaarten in avatar-ruimte.
func gesture_peek(card_local: Vector3) -> void:
	var c := Vector3(card_local.x, felt_y, card_local.z)
	var tw := _new_gesture()
	tw.tween_property(self, "hand_r", c + Vector3(0.05, 0.02, 0.07), 0.45)
	tw.parallel().tween_property(self, "lean_add", 0.1, 0.5)
	tw.parallel().tween_property(self, "pron_r", 0.55, 0.45)
	tw.tween_callback(func(): _ev("peek_lift"))
	tw.tween_property(self, "hand_r", c + Vector3(0.04, 0.085, 0.1), 0.35)
	tw.parallel().tween_property(self, "pron_r", 0.2, 0.35)
	tw.tween_interval(0.9)
	tw.tween_callback(func(): _ev("peek_drop"))
	tw.tween_property(self, "hand_r", c + Vector3(0.05, 0.02, 0.07), 0.3)
	_finish_to_rest(tw, 0.45)

## Fold: kaarten naar voren wegschuiven.
func gesture_fold(card_local: Vector3) -> void:
	var c := Vector3(card_local.x, felt_y, card_local.z)
	var tw := _new_gesture()
	tw.tween_property(self, "hand_r", c + Vector3(0.0, 0.02, 0.09), 0.35)
	tw.parallel().tween_property(self, "lean_add", 0.08, 0.35)
	tw.tween_callback(func(): rig.set_hand_pose("R", "open"); _ev("fold_push"))
	tw.tween_property(self, "hand_r", c + Vector3(0.0, 0.0, -0.22), 0.4).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.1)
	_finish_to_rest(tw, 0.45)

## Inzetten: hand naar de stapel, fiches naar voren schuiven.
func gesture_bet(stack_local: Vector3, bet_local: Vector3) -> void:
	var s := Vector3(stack_local.x, felt_y, stack_local.z + 0.07)
	var b := Vector3(bet_local.x, felt_y, bet_local.z + 0.05)
	var tw := _new_gesture()
	tw.tween_property(self, "hand_r", s + Vector3(0.0, 0.03, 0.0), 0.3)
	tw.parallel().tween_property(self, "lean_add", 0.07, 0.3)
	tw.tween_callback(func(): rig.set_hand_pose("R", "open"); _ev("chips_grab"))
	tw.tween_property(self, "hand_r", s, 0.12)
	tw.tween_property(self, "hand_r", b, 0.38).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func(): _ev("chips_release"))
	tw.tween_interval(0.08)
	_finish_to_rest(tw, 0.4)

## All-in: de hele stapel met twee handen naar voren duwen.
func gesture_allin(stack_local: Vector3, bet_local: Vector3) -> void:
	var s := Vector3(stack_local.x, felt_y, stack_local.z + 0.08)
	var b := Vector3(bet_local.x, felt_y, bet_local.z + 0.05)
	var tw := _new_gesture()
	tw.tween_property(self, "hand_r", s + Vector3(0.07, 0.035, 0.0), 0.35)
	tw.parallel().tween_property(self, "hand_l", s + Vector3(-0.07, 0.035, 0.0), 0.35)
	tw.parallel().tween_property(self, "lean_add", 0.12, 0.35)
	tw.tween_callback(func(): rig.set_hand_pose("R", "open"); rig.set_hand_pose("L", "open"); _ev("chips_grab"))
	tw.tween_interval(0.12)
	tw.tween_property(self, "hand_r", b + Vector3(0.07, 0.0, 0.0), 0.55).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(self, "hand_l", b + Vector3(-0.07, 0.0, 0.0), 0.55)
	tw.parallel().tween_property(self, "lean_add", 0.2, 0.55)
	tw.tween_callback(func(): _ev("chips_release"))
	tw.tween_interval(0.5)
	_finish_to_rest(tw, 0.55)

## Check: twee keer met de knokkels op tafel kloppen.
func gesture_check() -> void:
	var r := rest_target("R")
	var tw := _new_gesture()
	tw.tween_property(self, "hand_r", r + Vector3(-0.03, 0.055, -0.03), 0.18)
	tw.parallel().tween_property(self, "pron_r", 0.6, 0.18)
	tw.tween_property(self, "hand_r", r + Vector3(-0.03, 0.0, -0.03), 0.09).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): _ev("knock"))
	tw.tween_property(self, "hand_r", r + Vector3(-0.03, 0.05, -0.03), 0.12)
	tw.tween_property(self, "hand_r", r + Vector3(-0.03, 0.0, -0.03), 0.09).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): _ev("knock"))
	_finish_to_rest(tw, 0.3)

## Twijfelen: met een paar fiches van de eigen stapel spelen (optillen en laten vallen).
func gesture_fiddle(stack_local: Vector3) -> void:
	var s := Vector3(stack_local.x, felt_y, stack_local.z + 0.06)
	var tw := _new_gesture()
	tw.tween_property(self, "hand_r", s + Vector3(0.0, 0.05, 0.0), 0.4)
	tw.parallel().tween_property(self, "lean_add", 0.05, 0.4)
	tw.parallel().tween_property(self, "pron_r", 0.75, 0.4)
	for k in 2:
		tw.tween_property(self, "hand_r", s + Vector3(0.0, 0.012, 0.0), 0.14).set_ease(Tween.EASE_IN)
		tw.tween_callback(func(): _ev("chip_fiddle"))
		tw.tween_property(self, "hand_r", s + Vector3(0.0, 0.045, 0.0), 0.18)
	tw.tween_interval(0.15)
	_finish_to_rest(tw, 0.45)

## Fiches binnenhalen (winnaar).
func gesture_collect(stack_local: Vector3) -> void:
	var s := Vector3(stack_local.x, felt_y, stack_local.z - 0.12)
	var tw := _new_gesture()
	tw.tween_property(self, "hand_r", s, 0.4)
	tw.tween_callback(func(): rig.set_hand_pose("R", "open"))
	tw.tween_property(self, "hand_r", Vector3(s.x, felt_y, s.z + 0.2), 0.45)
	tw.parallel().tween_property(self, "smile_add", 0.3, 0.45)
	_finish_to_rest(tw, 0.4)

# ------------------------------------------------------------------ emotes

func play_emote(e: int) -> void:
	if not Social.emote_ok(e):
		return
	var tw := _new_gesture()
	match e:
		Social.NOD:
			tw.tween_property(self, "smile_add", 0.25, 0.2)
			for k in 2:
				tw.tween_property(self, "head_nod", -0.2, 0.2)
				tw.tween_property(self, "head_nod", 0.04, 0.2)
			tw.tween_property(self, "head_nod", 0.0, 0.15)
			tw.tween_interval(0.2)
		Social.THUMB:
			var tgt := Vector3(0.24, table_y + 0.2, -0.34) if seated else Vector3(0.26, 1.15, -0.28)
			tw.tween_callback(func(): rig.set_hand_pose("R", "fist_thumb"))
			tw.tween_property(self, "hand_r", tgt, 0.45)
			tw.parallel().tween_property(self, "pron_r", 0.0, 0.45)
			tw.parallel().tween_property(self, "smile_add", 0.45, 0.45)
			tw.tween_property(self, "hand_r", tgt + Vector3(0, 0.03, 0), 0.18)
			tw.tween_property(self, "hand_r", tgt, 0.18)
			tw.tween_interval(0.9)
		Social.APPLAUD:
			var cy := table_y + 0.17 if seated else 1.12
			var cz := -0.30
			tw.tween_callback(func(): rig.set_hand_pose("R", "open"); rig.set_hand_pose("L", "open"))
			tw.tween_property(self, "hand_r", Vector3(0.11, cy, cz), 0.35)
			tw.parallel().tween_property(self, "hand_l", Vector3(-0.11, cy, cz), 0.35)
			tw.parallel().tween_property(self, "pron_r", 0.0, 0.35)
			tw.parallel().tween_property(self, "pron_l", 0.0, 0.35)
			tw.parallel().tween_property(self, "smile_add", 0.55, 0.35)
			for k in 6:
				tw.tween_property(self, "hand_r", Vector3(0.018, cy, cz), 0.1)
				tw.parallel().tween_property(self, "hand_l", Vector3(-0.018, cy, cz), 0.1)
				tw.tween_property(self, "hand_r", Vector3(0.11, cy, cz), 0.14)
				tw.parallel().tween_property(self, "hand_l", Vector3(-0.11, cy, cz), 0.14)
		Social.SHAKE:
			tw.tween_property(self, "smile_add", -0.4, 0.2)
			for k in 3:
				tw.tween_property(self, "head_shake", 0.34, 0.16)
				tw.tween_property(self, "head_shake", -0.34, 0.2)
			tw.tween_property(self, "head_shake", 0.0, 0.14)
			tw.tween_interval(0.2)
		Social.CHIP_TRICK:
			var tgt2 := Vector3(0.12, table_y + 0.15, -0.31) if seated else Vector3(0.15, 1.08, -0.3)
			tw.tween_property(self, "hand_r", tgt2, 0.5)
			tw.parallel().tween_property(self, "pron_r", 1.0, 0.5)
			tw.parallel().tween_property(self, "lean_add", 0.04, 0.5)
			tw.tween_callback(_start_chip)
			tw.tween_interval(3.4)
			tw.tween_callback(_remove_chip)
	_finish_to_rest(tw, 0.4)

func _start_chip() -> void:
	_remove_chip()
	ChipStack._ensure()
	_chip = MeshInstance3D.new()
	_chip.mesh = ChipStack._mesh
	_chip.material_override = ChipStack._mats[1000]
	_chip.scale = Vector3.ONE * 0.62
	_chip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.bone("RightHand").add_child(_chip)
	_chip_t = 0.0

func _remove_chip() -> void:
	if _chip != null and is_instance_valid(_chip):
		_chip.queue_free()
	_chip = null
	_chip_t = -1.0

func _update_chip(dt: float) -> void:
	if _chip == null:
		return
	_chip_t += dt
	# knokkels van wijsvinger naar pink en terug, per pas een sprongetje (de chip rolt op zijn kant)
	var period := 0.85
	var u := fposmod(_chip_t / period, 2.0)
	var dirn := u if u <= 1.0 else 2.0 - u
	var zk := lerpf(-0.034, 0.034, smoothstep(0.0, 1.0, dirn))
	var hop := 0.006 * absf(sin(dirn * PI * 3.0))
	var r := 0.03 * 0.62
	_chip.position = Vector3(0.011 + r + hop, -0.083, zk)
	_chip.rotation = Vector3.ZERO
	_chip.rotate_object_local(Vector3.UP, -zk / r)

# ------------------------------------------------------------------ frame

func _process(delta: float) -> void:
	if avatar == null or not avatar.is_visible_in_tree():
		return
	_update(minf(delta, 0.1))

## Transform van een node t.o.v. de avatar-wortel (zonder SceneTree nodig te hebben).
func local_xf(n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != rig.root:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

func _to_root(world: Vector3) -> Vector3:
	return rig.root.to_local(world) if rig.root.is_inside_tree() else world

static func _limb_basis(dir: Vector3, xhint: Vector3) -> Basis:
	var y := -dir.normalized()
	var x := xhint - y * xhint.dot(y)
	if x.length() < 0.01:
		x = Vector3.FORWARD - y * Vector3.FORWARD.dot(y)
	x = x.normalized()
	return Basis(x, y, x.cross(y))

func _solve_arm(side: String, target_local: Vector3, pron: float, flex: float, weight: float) -> void:
	var pre := "Left" if side == "L" else "Right"
	var upper: Node3D = rig.bone(pre + "UpperArm")
	var lower: Node3D = rig.bone(pre + "LowerArm")
	var hand: Node3D = rig.bone(pre + "Hand")
	var sg := -1.0 if side == "L" else 1.0
	var l1: float = rig.dims["upper_len"]
	var l2: float = rig.dims["fore_len"]
	var s: Vector3 = local_xf(upper).origin
	var t: Vector3 = target_local
	var v := t - s
	var dist := clampf(v.length(), 0.14, l1 + l2 - 0.004)
	var dir := v.normalized() if v.length() > 0.001 else Vector3.DOWN
	var a := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var xb := Basis.IDENTITY
	var pole := xb * Vector3(sg * 0.6, -0.8, 0.4)
	var perp := (pole - dir * pole.dot(dir)).normalized()
	var e := s + dir * a + perp * h
	var b_up := _limb_basis(e - s, xb.x)
	var pb: Basis = local_xf(upper.get_parent()).basis.orthonormalized()
	var te := e + (t - e).normalized() * l2
	var b_fore := _limb_basis(te - e, xb.x)
	var up_local := pb.inverse() * b_up
	var low_local := b_up.inverse() * b_fore
	var hand_rel := Basis(Vector3.UP, sg * pron * PI * 0.5) * Basis(Vector3.RIGHT, flex)
	if weight < 1.0:
		pass
	rig.set_arm(side, up_local, low_local, hand_rel)

func _update(dt: float) -> void:
	_t += dt
	var m: Dictionary = MOODS[mood]
	if _mood_until > 0.0 and _t >= _mood_until:
		_mood_until = -1.0
		mood = _mood_base
		m = MOODS[mood]
	var k := 1.0 - exp(-2.5 * dt)
	for key in m:
		_p[key] = lerpf(_p[key], m[key], k)
	var tt := _t + _phase
	# ademhaling
	var br := sin(tt * TAU * _p["rate"])
	var breath: float = _p["amp"] * br
	rig.set_chest_scale(0.0048 * breath)
	# romp
	var lean_base := SEAT_BASE_LEAN if seated else 0.02
	var sway := sin(tt * 0.37) * 0.012 + sin(tt * 0.91) * 0.005
	var gaze_yaw_body := 0.0
	# kijken
	if _gaze_on and _t > _gaze_until:
		_gaze_on = false
	var have_target := _gaze_on or _rest_gaze_on
	if have_target:
		var tgt := _gaze_target if _gaze_on else _rest_gaze
		var eye_pos: Vector3 = local_xf(rig.head_holder).origin
		var sp: Basis = local_xf(rig.bone("Neck").get_parent()).basis.orthonormalized()
		var dl: Vector3 = sp.inverse() * (_to_root(tgt) - eye_pos)
		var yaw := atan2(-dl.x, -dl.z)
		var pitch := atan2(dl.y, Vector2(dl.x, dl.z).length())
		yaw = clampf(yaw, -1.05, 1.05)
		pitch = clampf(pitch, -0.6, 0.42)
		var wgt := 1.0 if _gaze_on else 0.55
		var kh := 1.0 - exp(-6.0 * dt)
		_head_yaw = lerpf(_head_yaw, yaw * 0.78 * wgt, kh)
		_head_pitch = lerpf(_head_pitch, pitch * 0.75 * wgt, kh)
		var ke := 1.0 - exp(-22.0 * dt)
		_eye_yaw = lerpf(_eye_yaw, clampf(yaw * wgt - _head_yaw, -0.5, 0.5), ke)
		_eye_pitch = lerpf(_eye_pitch, clampf(pitch * wgt - _head_pitch, -0.35, 0.3), ke)
		gaze_yaw_body = _head_yaw * 0.28
	else:
		var kh2 := 1.0 - exp(-3.0 * dt)
		_head_yaw = lerpf(_head_yaw, sin(tt * 0.31) * 0.05, kh2)
		_head_pitch = lerpf(_head_pitch, 0.0, kh2)
		_eye_yaw = lerpf(_eye_yaw, 0.0, kh2)
		_eye_pitch = lerpf(_eye_pitch, 0.0, kh2)
	# oogbewegingen (saccades)
	if _t >= _sacc_next:
		_sacc_next = _t + rng.randf_range(0.7, 2.6)
		_sacc = Vector2(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.03, 0.03))
	var spine_pitch: float = lean_base + _p["lean"] + lean_add + 0.0075 * br * _p["amp"]
	rig.set_spine(-spine_pitch, sin(tt * 0.5) * 0.006, gaze_yaw_body + spine_yaw_add + sway * 0.4)
	# schouders
	for s in ["Left", "Right"]:
		var b: Node3D = rig.bone(s + "UpperArm")
		b.position = _shoulder_base[s] + Vector3(0, _p["sh"] + 0.0016 * br * _p["amp"], 0)
	# nek en hoofd
	var head_pitch_total: float = _head_pitch + _p["hp"] + head_nod + spine_pitch * 0.55
	var head_yaw_total: float = _head_yaw + head_shake + sin(tt * 0.23) * 0.02
	var head_roll: float = _p["hr"] + sin(tt * 0.29 + 1.0) * 0.012
	var neck_basis := Basis.from_euler(Vector3(head_pitch_total * 0.35, head_yaw_total * 0.35, head_roll * 0.4))
	var head_basis := Basis.from_euler(Vector3(head_pitch_total * 0.65, head_yaw_total * 0.65, head_roll * 0.6))
	rig.set_neck_head(neck_basis, head_basis)
	rig.set_eye_dir(_eye_yaw + _sacc.x, _eye_pitch + _sacc.y)
	# knipperen
	_blink_next -= dt
	var blink := 0.0
	if _blink_next <= 0.0:
		_blink_t += dt
		var dur := 0.17
		blink = sin(clampf(_blink_t / dur, 0.0, 1.0) * PI)
		if _blink_t >= dur:
			_blink_t = 0.0
			_blink_next = _p["blink"] * rng.randf_range(0.55, 1.5)
			if rng.randf() < 0.12:
				_blink_next = 0.22
	rig.set_lids(clampf(_p["lid"] - blink * 1.1 + (smile_add * 0.15), 0.0, 1.0))
	rig.set_brows(clampf(_p["bi"], -1.0, 1.0), clampf(_p["br"] + smile_add * 0.3, -1.0, 1.0))
	var sm := clampf(_p["smile"] + smile_add, -1.0, 1.0)
	var q := Vector3(snappedf(sm, 0.06), snappedf(_p["asym"], 0.25), snappedf(_p["press"], 0.2))
	if q != _last_mouth_q:
		_last_mouth_q = q
		rig.set_mouth(q.x, q.y, q.z)
	# glow
	_glow = lerpf(_glow, _glow_target, 1.0 - exp(-5.0 * dt))
	rig.set_glow(_glow)
	# handen: doel + friemelen/ademhaling
	var fid: float = _p["fid"]
	var tap := 0.0
	if fid > 0.05:
		tap = fid * 0.007 * maxf(0.0, sin(tt * 9.0)) * (1.0 if sin(tt * 0.9) > -0.2 else 0.0)
	var off_r := Vector3(sin(tt * 0.8) * 0.002, tap + 0.002 * br, sin(tt * 0.6) * 0.002)
	var off_l := Vector3(sin(tt * 0.7 + 2.0) * 0.002, 0.002 * br, sin(tt * 0.5) * 0.002)
	_solve_arm("R", hand_r + off_r, pron_r, flex_r, arm_w_r)
	_solve_arm("L", hand_l + off_l, pron_l, flex_l, arm_w_l)
	_update_chip(dt)
