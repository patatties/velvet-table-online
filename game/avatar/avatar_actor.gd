extends Node3D
## AvatarActor: geeft een gebouwd personage (Node3D + AvatarRig) leven. Alles procedureel, geen animatiebestanden:
## ademen, kleine bewegingen, knipperen, kijken (met limieten), armen via two-bone IK naar handdoelen,
## gebaren (kaarten bekijken, fold, inzetten, all-in, check), stemmingen en emotes.
## Werkt met elke rig die de AvatarRig-methoden heeft (procedureel nu, later glTF).

const Social = preload("avatar_social.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const MocapLayer = preload("mocap_layer.gd")

## Tafelmaten (avatar-ruimte = stoelruimte, vloer op y=0): leren rand (buis rond de middellijn, zie table_view.gd)
const Dims = preload("res://game/table_dims.gd")
const RAIL_Y := Dims.RAIL_Y
const RAIL_R := Dims.RAIL_R
const RAIL_FLAT := Dims.RAIL_FLAT
const FELT_TOP := Dims.TOP_Y
const TABLE_UNDER := Dims.TABLE_UNDER
const WRIST_CLEAR := 0.032       # pols boven het oppervlak als de hand plat ligt
const REST_WRIST_H := 0.2         # polshoogte boven het bekken bij handen op tafel in de mocap-opname (gemeten)
const SETTLE_H := 0.11            # handen tot zo hoog boven de rand zakken er zacht op (contact)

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
## Mocap aan de pokertafel: polsen zoveel voorbij de middellijn van de rand, en de romp iets voorover (radialen,
## per geslacht: de vrouwelijke opnames houden de handen dichter bij het lichaam).
const TABLE_REACH := 0.05
const TABLE_LEAN := {"m": 0.04, "f": 0.1}
const SEAT_HIPS_Z := 0.075       # heupen t.o.v. het midden van de stoel (+ RocketboxRig.SEAT_FORWARD)
## Per stemming: tempo van de mocap-idles en hoeveel iemand achterover leunt (0..1, blend met een leun-idle).
const MOOD_TEMPO := [1.0, 0.85, 0.92, 1.3, 0.72]
const MOOD_BACK := [0.2, 0.0, 0.75, 0.0, 0.5]

var rig
var avatar: Node3D
var seated := true
var mood := 0
var reach := 0.5                 # afstand van de stoel tot de tafelrand (voor de rustpositie van de handen)
var table_y := Dims.RAIL_Y + Dims.RAIL_FLAT * Dims.RAIL_R + WRIST_CLEAR   # hoogte van de handpols op de rand van de tafel
var felt_y := Dims.TOP_Y + 0.038     # idem boven het vilt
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
var _brow_flick := 0.0          # kort brauwen optrekken bij een blikwissel
var _lip := 0.0                 # lipbeweging (0..1) van het huidige soort
var _lip_kind := 0              # 0 lippen persen, 1 onderlip op (MouthShrugLower), 2 mondhoek scheef
var _lip_next := 2.0
var _lip_until := 0.0
var _blink_dur := 0.17
var _blink_amp := 1.0
var jaw_add := 0.0              # mond open (zucht, uitademen)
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
# motion capture (alleen Rocketbox-personages met de animatiebibliotheek)
var mocap: MocapLayer = null
var use_mocap := true            # uit te zetten voor tests van de zuiver procedurele houding
var rim := PackedFloat32Array()  # afstand tot de middellijn van de tafelrand langs -Z, voor x = -0.6 .. 0.6 (stap 0.1)
var gw_r := 0.0                  # gewicht van het gebaar per arm (0 = mocap, 1 = gebaardoel hand_r/hand_l)
var gw_l := 0.0
var _pose := {}
var _tempo_bias := 1.0           # persoonlijk tempo (niet iedereen even snel)
var _back_bias := 0.0            # persoonlijke neiging om achterover te zitten
var _reach_lean := 0.0           # extra voorover buigen om een gebaardoel te bereiken
var _eff :={"R": Vector3.ZERO, "L": Vector3.ZERO}   # waar de polsen nu echt zijn (voor de start van een gebaar)
# rusthoudingen van de handen (zie _update_rest)
var cards_local = null            # midden van de eigen kaarten op het vilt (avatar-ruimte); null = geen kaarten
var rest_kind := "rail"
var _rest_w := 0.0                # 0 = armen van de mocap, 1 = rusthouding
var _rest_next := 0.0
var _rest_t := 1.0                # voortgang van een wissel (0..1)
var _rest_from := {}              # kant -> [pols, Basis] bij het begin van een wissel
var _rest_cur := {}               # kant -> [pols, Basis, vingerhouding]
var _rest_width := 0.0            # persoonlijk: handen iets breder of smaller
var _rest_turn := 0.0             # persoonlijk: handen meer of minder naar binnen gedraaid
var _guard_side := "L"            # met welke hand iemand zijn kaarten afdekt
var _auto_pose := {}              # kant -> vingerhouding die de rusthouding zelf zette (andere laten we staan)

func setup(p_avatar: Node3D, p_seated := true, seed_value := 0) -> void:
	avatar = p_avatar
	add_child(avatar)
	rig = avatar.get_meta("rig")
	rng.seed = seed_value if seed_value != 0 else randi()
	_phase = rng.randf() * 10.0
	_tempo_bias = rng.randf_range(0.88, 1.12)
	_back_bias = rng.randf_range(-0.1, 0.15)
	_rest_width = rng.randf_range(-0.03, 0.03)
	_rest_turn = rng.randf_range(-0.12, 0.15)
	_guard_side = "L" if rng.randf() < 0.7 else "R"
	rest_kind = REST_KINDS[rng.randi() % 3]
	_rest_next = rng.randf_range(4.0, 14.0)
	seated = p_seated
	rig.set_stance(seated)
	for s in ["Left", "Right"]:
		var b: Node3D = rig.bone(s + "UpperArm")
		_shoulder_base[s] = b.position
	for k in MOODS[0]:
		_p[k] = MOODS[0][k]
	_blink_next = rng.randf_range(1.5, 4.5)
	if seated and use_mocap and rig.has_method("has_mocap") and MocapLayer.available():
		mocap = MocapLayer.new()
		if mocap.setup(String(avatar.get_meta("frame", "m")), rng.randi()):
			add_child(mocap)
		else:
			mocap.free()
			mocap = null
	_apply_rest()
	if seated:
		rig.set_hips(rig.dims["hips_seated"], SEAT_HIPS_Z)
	_update(0.0)

## Zuiver procedureel (zonder mocap), bv. voor tests.
func disable_mocap() -> void:
	if mocap != null:
		mocap.queue_free()
		remove_child(mocap)
		mocap = null
	rig.mocap = {}
	_apply_rest()

## Tafelrand per stoel: afstanden langs -Z voor x = -0.6 .. 0.6 (13 waarden), zie table_view.gd.
func set_rim(samples: PackedFloat32Array) -> void:
	rim = samples
	if samples.size() > 6:
		reach = samples[6]
	_apply_rest()

func rim_at(x: float) -> float:
	if rim.size() < 2:
		return reach
	var f := clampf((x + 0.6) / 0.1, 0.0, rim.size() - 1.001)
	var i := int(f)
	return lerpf(rim[i], rim[i + 1], f - i)

## Hoogte van het tafeloppervlak (rand of vilt) op afstand d recht voor de stoel; -1 = buiten de tafel.
func table_surface(x: float, d: float) -> float:
	var u := d - rim_at(x)
	if u < -RAIL_R:
		return -1.0
	if u <= RAIL_R:
		return RAIL_Y + RAIL_FLAT * sqrt(maxf(RAIL_R * RAIL_R - u * u, 0.0))
	return FELT_TOP

## Verschuiving voor een mocap-arm ("tafelruimte"): de mocap is opgenomen met de onderarmen plat op een tafel die
## tegen het lichaam stond (polsen ~0,21 m boven het bekken en ~0,34 m ervoor, ellebogen ~0,13 m ervoor; vrouwen
## dichter bij het lichaam). Aan de pokertafel zit de speler ~20 cm van de rand; de bovenkant van de rand ligt
## ~0,22 m boven het bekken (dezelfde hoogte als in de opname) maar verder naar voren. Armen die in de opname op of
## boven het tafelblad bewogen (onderarmen op tafel, handen gevouwen, friemelen) schuiven daarom als geheel (pols en
## elleboog) naar voren tot de polsen net over de rand liggen: onderarmen op de rand, handen op het vilt.
## Handen op schoot, aan het gezicht of in het haar blijven zoals de mocap ze wil. Niet verder dan de arm
## reikt: dan schuift de arm minder ver (geen gestrekte "zombie-armen"); de romp leunt dan iets voorover (TABLE_LEAN).
func arm_offset(wrist: Vector3, elbow: Vector3, shoulder: Vector3) -> Vector3:
	var pel: Vector3 = rig.bone("Hips").position
	var hy := wrist.y - pel.y
	var w := smoothstep(0.05, 0.12, hy) * (1.0 - smoothstep(0.40, 0.52, hy)) * smoothstep(0.02, 0.12, pel.z - wrist.z)
	if w <= 0.001:
		return Vector3.ZERO
	var rail_top := RAIL_Y + RAIL_FLAT * RAIL_R
	var lift := maxf(rail_top + WRIST_CLEAR - pel.y - REST_WRIST_H, 0.0)
	var edge := rim_at(wrist.x) - RAIL_R
	var want_d := edge + RAIL_R + TABLE_REACH       # pols net over de bovenkant van de rand (stoelruimte, langs -Z)
	var fwd := maxf(want_d - (-wrist.z), 0.0) * (1.0 - smoothstep(0.3, 0.45, hy))
	lift *= 1.0 - smoothstep(0.3, 0.46, hy)
	var o := Vector3(0.0, lift, -fwd) * w
	# bereik: niet verder dan ~92% van de armlengte
	var arm: float = rig.dims["upper_len"] + rig.dims["fore_len"]
	var lim := arm * 0.92
	var d0 := shoulder.distance_to(wrist)
	var d1 := shoulder.distance_to(wrist + o)
	if d1 > lim and d1 > d0:
		o *= clampf((lim - d0) / maxf(d1 - d0, 0.001), 0.0, 1.0)
	return o

## Houdt een polsdoel uit de tafel: op de rand/het vilt leggen, of (hand op schoot) naar het lichaam halen.
## settle: een hand die net boven het oppervlak zweeft, komt erop te liggen (contact; voor rustende mocap-handen).
func table_safe(p: Vector3, settle := false) -> Vector3:
	var d := -p.z
	var u := d - rim_at(p.x)
	if u < -RAIL_R - 0.035:
		return p
	var surf := table_surface(p.x, maxf(d, rim_at(p.x) - RAIL_R))
	var need := surf + WRIST_CLEAR
	if p.y >= need:
		if settle and u > -RAIL_R + 0.01:
			var dy := p.y - need
			if dy < SETTLE_H:
				return Vector3(p.x, need + dy * dy / SETTLE_H, p.z)
		return p
	if p.y < TABLE_UNDER + 0.02:
		# hand onder tafelhoogte (schoot): niet onder de tafel door, maar voor de rand blijven
		return Vector3(p.x, p.y, -(rim_at(p.x) - RAIL_R - 0.04))
	# zacht optillen: tot de pols net boven het oppervlak ligt
	return Vector3(p.x, need, p.z)

func set_stance(sit: bool) -> void:
	seated = sit
	rig.set_stance(sit)
	if sit:
		rig.set_hips(rig.dims["hips_seated"], SEAT_HIPS_Z)
	_apply_rest()

## Stoelpositie: afstand tot de tafelrand bepaalt waar de handen rusten.
func set_reach(dist: float) -> void:
	reach = dist
	_apply_rest()

func rest_target(side: String) -> Vector3:
	var sg := -1.0 if side == "L" else 1.0
	if seated:
		var d := clampf(rim_at(sg * 0.19) + 0.03, 0.2, 0.6)
		return Vector3(sg * 0.19, table_surface(sg * 0.19, d) + WRIST_CLEAR, -d)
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

var _w_tween: Tween

## Nieuw gebaar. `arms`: welke armen het gebaar overneemt van de mocap ("R", "L" of "RL").
func _new_gesture(arms := "R") -> Tween:
	if _g_tween != null and _g_tween.is_valid():
		_g_tween.kill()
	if mocap != null:
		mocap.suspended = true
		mocap.stop_fidget()
		# het gebaar begint waar de hand nu echt is en neemt de arm zacht over
		if _w_tween != null and _w_tween.is_valid():
			_w_tween.kill()
		_w_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		if arms.contains("R"):
			if gw_r < 0.05:
				hand_r = _eff["R"]
			_w_tween.tween_property(self, "gw_r", 1.0, 0.28)
		if arms.contains("L"):
			if gw_l < 0.05:
				hand_l = _eff["L"]
			_w_tween.parallel().tween_property(self, "gw_l", 1.0, 0.28)
	_g_tween = create_tween()
	# stemming bepaalt het tempo: nerveus sneller, verveeld/teleurgesteld trager (half zo sterk als bij de idles)
	_g_tween.set_speed_scale(lerpf(1.0, MOOD_TEMPO[clampi(mood, 0, MOOD_TEMPO.size() - 1)], 0.5) * sqrt(_tempo_bias))
	_g_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return _g_tween

func _ev(kind: String) -> void:
	gesture_event.emit(kind)

func _finish_to_rest(tw: Tween, dur := 0.4) -> void:
	tw.tween_callback(func(): rig.set_hand_pose("R", "relaxed"); rig.set_hand_pose("L", "relaxed"); _remove_chip())
	if mocap != null:
		# terug naar de mocap-houding: het gebaargewicht zakt weg, de hand glijdt naar waar de mocap hem wil
		dur *= 1.5
		tw.tween_property(self, "gw_r", 0.0, dur)
		tw.parallel().tween_property(self, "gw_l", 0.0, dur)
	else:
		tw.tween_property(self, "hand_r", rest_target("R"), dur)
		tw.parallel().tween_property(self, "hand_l", rest_target("L"), dur)
	tw.parallel().tween_property(self, "pron_r", 0.92 if seated else 0.1, dur)
	tw.parallel().tween_property(self, "pron_l", 0.92 if seated else 0.1, dur)
	tw.parallel().tween_property(self, "lean_add", 0.0, dur)
	tw.parallel().tween_property(self, "head_nod", 0.0, dur)
	tw.parallel().tween_property(self, "head_shake", 0.0, dur)
	tw.parallel().tween_property(self, "smile_add", 0.0, dur)
	tw.parallel().tween_property(self, "jaw_add", 0.0, dur)
	tw.parallel().tween_property(self, "flex_r", 0.0, dur)
	tw.parallel().tween_property(self, "flex_l", 0.0, dur)
	if mocap != null:
		tw.tween_callback(func(): mocap.suspended = false)

## Kaarten bekijken: rechterhand tilt de hoeken op, linkerhand schermt ze af. card_local = kaarten in avatar-ruimte.
func gesture_peek(card_local: Vector3) -> void:
	var c := Vector3(card_local.x, felt_y, card_local.z)
	var tw := _new_gesture("RL")
	tw.tween_property(self, "hand_r", c + Vector3(0.05, 0.02, 0.07), 0.45)
	tw.parallel().tween_property(self, "hand_l", c + Vector3(-0.08, 0.05, 0.05), 0.5)
	tw.parallel().tween_property(self, "pron_l", 0.15, 0.5)
	tw.parallel().tween_property(self, "flex_l", -0.25, 0.5)
	tw.parallel().tween_property(self, "lean_add", 0.12, 0.5)
	tw.parallel().tween_property(self, "pron_r", 0.55, 0.45)
	tw.tween_callback(func(): rig.set_hand_pose("L", "open"); _ev("peek_lift"))
	tw.tween_property(self, "hand_r", c + Vector3(0.04, 0.085, 0.1), 0.35)
	tw.parallel().tween_property(self, "hand_l", c + Vector3(-0.045, 0.075, 0.035), 0.35)
	tw.parallel().tween_property(self, "pron_r", 0.2, 0.35)
	tw.parallel().tween_property(self, "head_nod", 0.12, 0.35)
	tw.tween_interval(0.9)
	tw.tween_callback(func(): _ev("peek_drop"))
	tw.tween_property(self, "hand_r", c + Vector3(0.05, 0.02, 0.07), 0.3)
	tw.parallel().tween_property(self, "hand_l", c + Vector3(-0.07, 0.03, 0.06), 0.3)
	_finish_to_rest(tw, 0.45)

## Fold: kaarten naar de dealer schuiven en daarna achterover leunen.
func gesture_fold(card_local: Vector3) -> void:
	var c := Vector3(card_local.x, felt_y, card_local.z)
	var tw := _new_gesture()
	tw.tween_property(self, "hand_r", c + Vector3(0.0, 0.02, 0.09), 0.35)
	tw.parallel().tween_property(self, "lean_add", 0.08, 0.35)
	tw.tween_callback(func(): rig.set_hand_pose("R", "open"); _ev("fold_push"))
	tw.tween_property(self, "hand_r", c + Vector3(0.0, 0.0, -0.22), 0.4).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.1)
	tw.tween_property(self, "lean_add", -0.1, 0.6)
	tw.parallel().tween_property(self, "hand_r", c + Vector3(0.02, 0.03, 0.14), 0.6)
	tw.parallel().tween_property(self, "smile_add", -0.1, 0.6)
	_finish_to_rest(tw, 0.5)

## Inzetten: hand naar de stapel, fiches aftellen (duim laat ze klikken), naar voren schuiven.
func gesture_bet(stack_local: Vector3, bet_local: Vector3) -> void:
	var s := Vector3(stack_local.x, felt_y, stack_local.z + 0.07)
	var b := Vector3(bet_local.x, felt_y, bet_local.z + 0.05)
	var tw := _new_gesture()
	tw.tween_property(self, "hand_r", s + Vector3(0.0, 0.05, 0.0), 0.3)
	tw.parallel().tween_property(self, "lean_add", 0.07, 0.3)
	tw.parallel().tween_property(self, "pron_r", 0.75, 0.3)
	tw.parallel().tween_property(self, "head_nod", 0.1, 0.3)
	for k in rng.randi_range(1, 2):
		tw.tween_property(self, "hand_r", s + Vector3(0.0, 0.018, 0.0), 0.1).set_ease(Tween.EASE_IN)
		tw.tween_callback(func(): _ev("chip_fiddle"))
		tw.tween_property(self, "hand_r", s + Vector3(0.0, 0.04, 0.0), 0.12)
	tw.tween_callback(func(): rig.set_hand_pose("R", "grip"); _ev("chips_grab"))
	tw.tween_property(self, "hand_r", s, 0.1)
	tw.parallel().tween_property(self, "pron_r", 0.92, 0.1)
	# fiches in de hand (zie TableView: ze volgen de hand), over het vilt naar voren en neerzetten
	tw.tween_property(self, "hand_r", s + Vector3(0.0, 0.022, -0.04), 0.13).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "hand_r", b + Vector3(0.0, 0.018, 0.0), 0.3).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(self, "head_nod", 0.0, 0.3)
	tw.tween_property(self, "hand_r", b, 0.08).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): rig.set_hand_pose("R", "open"); _ev("chips_release"))
	tw.tween_property(self, "hand_r", b + Vector3(0.0, 0.03, 0.05), 0.14).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.08)
	_finish_to_rest(tw, 0.4)

## All-in: de hele stapel met twee handen naar voren duwen en dan achterover leunen.
func gesture_allin(stack_local: Vector3, bet_local: Vector3) -> void:
	var s := Vector3(stack_local.x, felt_y, stack_local.z + 0.08)
	var b := Vector3(bet_local.x, felt_y, bet_local.z + 0.05)
	var tw := _new_gesture("RL")
	tw.tween_property(self, "hand_r", s + Vector3(0.07, 0.035, 0.0), 0.35)
	tw.parallel().tween_property(self, "hand_l", s + Vector3(-0.07, 0.035, 0.0), 0.35)
	tw.parallel().tween_property(self, "lean_add", 0.12, 0.35)
	tw.tween_callback(func(): rig.set_hand_pose("R", "cup"); rig.set_hand_pose("L", "cup"); _ev("chips_grab"))
	tw.tween_interval(0.12)
	tw.tween_property(self, "hand_r", b + Vector3(0.07, 0.0, 0.0), 0.55).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(self, "hand_l", b + Vector3(-0.07, 0.0, 0.0), 0.55)
	tw.parallel().tween_property(self, "lean_add", 0.2, 0.55)
	tw.tween_callback(func(): _ev("chips_release"))
	tw.tween_interval(0.25)
	# terug in de stoel: handen glijden terug, romp leunt achterover, kin omhoog
	tw.tween_property(self, "lean_add", -0.16, 0.8).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "hand_r", s + Vector3(0.1, 0.03, 0.16), 0.8)
	tw.parallel().tween_property(self, "hand_l", s + Vector3(-0.1, 0.03, 0.16), 0.8)
	tw.parallel().tween_property(self, "head_nod", -0.08, 0.8)
	tw.tween_interval(0.6)
	_finish_to_rest(tw, 0.6)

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

## Pot binnenhalen (winnaar): beide handen achter de pot (pile_local, avatar-ruimte), dan met gebogen vingers naar
## de eigen stapel harken; de fiches gaan mee (TableView volgt de handen tussen "rake_grab" en "rake_end").
func gesture_collect(pile_local: Vector3, stack_local := Vector3.INF) -> void:
	var p := Vector3(pile_local.x, felt_y, pile_local.z)
	var st: Vector3 = stack_local if stack_local != Vector3.INF else p + Vector3(0, 0, 0.18)
	var e := Vector3(st.x, felt_y, st.z + 0.02)
	var tw := _new_gesture("RL")
	tw.tween_callback(func(): rig.set_hand_pose("R", "rake"); rig.set_hand_pose("L", "rake"))
	tw.tween_property(self, "hand_r", p + Vector3(0.11, 0.04, -0.03), 0.45)
	tw.parallel().tween_property(self, "hand_l", p + Vector3(-0.11, 0.04, -0.03), 0.45)
	tw.parallel().tween_property(self, "pron_r", 0.55, 0.45)
	tw.parallel().tween_property(self, "pron_l", 0.55, 0.45)
	tw.parallel().tween_property(self, "lean_add", 0.16, 0.45)
	tw.parallel().tween_property(self, "smile_add", 0.35, 0.45)
	# handen om de pot heen leggen
	tw.tween_property(self, "hand_r", p + Vector3(0.08, 0.008, -0.05), 0.2).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, "hand_l", p + Vector3(-0.08, 0.008, -0.05), 0.2)
	tw.tween_callback(func(): rig.set_hand_pose("R", "cup"); rig.set_hand_pose("L", "cup"); _ev("rake_grab"))
	tw.tween_property(self, "hand_r", e + Vector3(0.08, 0.008, -0.05), 0.7).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(self, "hand_l", e + Vector3(-0.08, 0.008, -0.05), 0.7)
	tw.parallel().tween_property(self, "lean_add", 0.03, 0.7)
	tw.parallel().tween_property(self, "smile_add", 0.6, 0.7)
	tw.tween_callback(func(): rig.set_hand_pose("R", "open"); rig.set_hand_pose("L", "open"); _ev("rake_end"))
	tw.tween_property(self, "hand_r", e + Vector3(0.12, 0.03, 0.02), 0.2)
	tw.parallel().tween_property(self, "hand_l", e + Vector3(-0.12, 0.03, 0.02), 0.2)
	tw.tween_interval(0.3)
	_finish_to_rest(tw, 0.5)

## Waar fiches in de hand zitten (wereldruimte): onder de vingers, aan de handpalmkant.
func grip_point(side: String) -> Vector3:
	var hand: Node3D = rig.bone("RightHand" if side == "R" else "LeftHand")
	if hand == null or not hand.is_inside_tree():
		return global_position
	var sg := -1.0 if side == "L" else 1.0
	return hand.global_transform * Vector3(-sg * 0.03, -0.08, 0.0)

## Verloren: zucht (borst zakt, schouders omlaag, achterover), kort hoofdschudden, mondhoeken omlaag.
func gesture_lose() -> void:
	var tw := _new_gesture("")
	tw.tween_property(self, "lean_add", 0.06, 0.5).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "head_nod", 0.16, 0.5)
	tw.parallel().tween_property(self, "jaw_add", 0.12, 0.5)
	tw.parallel().tween_property(self, "smile_add", -0.35, 0.5)
	tw.tween_property(self, "lean_add", -0.12, 0.9)
	tw.parallel().tween_property(self, "jaw_add", 0.0, 0.9)
	tw.parallel().tween_property(self, "head_nod", -0.05, 0.9)
	for k in 2:
		tw.tween_property(self, "head_shake", 0.16, 0.22)
		tw.tween_property(self, "head_shake", -0.16, 0.26)
	tw.tween_property(self, "head_shake", 0.0, 0.2)
	tw.tween_interval(0.5)
	_finish_to_rest(tw, 0.7)

# ------------------------------------------------------------------ emotes

func play_emote(e: int) -> void:
	if not Social.emote_ok(e):
		return
	var tw := _new_gesture("RL" if e == Social.APPLAUD else ("" if e == Social.NOD or e == Social.SHAKE else "R"))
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

# ------------------------------------------------------------------ rusthoudingen van de handen

## Handen aan tafel tussen de gebaren door (bovenop de mocap, die romp, hoofd en de rest blijft sturen):
##   rail  - onderarmen op de leren rand, handpalmen op het vilt, vingertoppen raken het doek;
##   fold  - links een losse vuist op het vilt, rechts de hand eroverheen;
##   cards - een hand plat op de eigen kaarten (afdekken), de andere op de rand;
##   mocap - de armen van de motion capture zelf (handen ineen, wrijven), op het oppervlak gelegd.
## Om de paar tellen een andere, met een kleine boog van hand naar hand. Tijdens friemel-clips met de armen
## (gezicht, haar, schouders), achterover leunen en gebaren geeft de rusthouding de armen terug.
const REST_KINDS := ["rail", "fold", "cards", "mocap"]
const REST_WEIGHTS := [3.0, 2.0, 3.0, 1.2]
const ARM_FIDGETS := ["touchface", "scratch", "touchhair", "thoughtful", "shrug"]
const HAND_LEN := 0.17            # pols tot vingertoppen (Rocketbox, volwassen)

## Eigen kaarten liggen op het vilt (avatar-ruimte), of null als ze weg zijn (fold, einde hand).
func set_cards(local_center) -> void:
	cards_local = local_center
	if local_center == null and rest_kind == "cards":
		_switch_rest("rail")
	elif local_center != null and rng.randf() < 0.45 and maxf(gw_r, gw_l) < 0.01 and _rest_next < 1.0e8:
		_switch_rest("cards")

func _switch_rest(kind: String) -> void:
	if kind == rest_kind:
		return
	for s in _rest_cur:
		_rest_from[s] = [_rest_cur[s][0], _rest_cur[s][1]]
	rest_kind = kind
	_rest_t = 0.0 if not _rest_cur.is_empty() else 1.0

## Basis van de hand-proxy (lengteas -Y naar de vingers, handpalm naar `palm`) in avatar-ruimte.
static func hand_basis(side: String, fingers: Vector3, palm: Vector3) -> Basis:
	var sg := -1.0 if side == "L" else 1.0
	var y := -fingers.normalized()
	var x := -sg * palm
	x = (x - y * x.dot(y)).normalized()
	return Basis(x, y, x.cross(y))

## Pols en handstand voor een hand die op het oppervlak ligt: vingers in richting `dir` (horizontaal), handpalm
## omlaag; de hand helt zo dat de vingertoppen net het oppervlak raken (rand -> vilt). curl_drop: hoeveel lager de
## vingertoppen door het krommen al komen.
func _lay_hand(side: String, wrist_xz: Vector2, dir: Vector3, lift := 0.0, curl_drop := 0.025) -> Array:
	var d := -wrist_xz.y
	var surf := table_surface(wrist_xz.x, d)
	if surf < 0.0:
		surf = FELT_TOP
	var wrist := Vector3(wrist_xz.x, surf + WRIST_CLEAR + lift, wrist_xz.y)
	var tip := wrist + dir * HAND_LEN
	var ts := table_surface(tip.x, -tip.z)
	if ts < 0.0:
		ts = FELT_TOP
	var pitch := clampf(atan2(wrist.y - (ts + 0.014 + lift + curl_drop), HAND_LEN), -0.2, 0.4)
	var f := (dir * cos(pitch) + Vector3.DOWN * sin(pitch)).normalized()
	var palm := Vector3.DOWN - f * Vector3.DOWN.dot(f)
	return [wrist, hand_basis(side, f, palm)]

## Rustdoel van een hand: [pols, Basis, vingerhouding] in avatar-ruimte.
func _rest_target(side: String) -> Array:
	var sg := -1.0 if side == "L" else 1.0
	var kind := rest_kind
	if kind == "cards" and cards_local == null:
		kind = "rail"
	if kind == "cards" and side == _guard_side:
		var c: Vector3 = cards_local
		var a := 0.12 + _rest_turn * 0.5
		var dir := Vector3(-sg * sin(a), 0, -cos(a))
		var w2 := Vector2(c.x - dir.x * 0.085, c.z - dir.z * 0.085)
		var r: Array = _lay_hand(side, w2, dir, 0.002)
		r[0].y = maxf(r[0].y, felt_y - 0.004)
		r.append("flat")
		return r
	if kind == "lap":
		# handen op de bovenbenen (gasten zonder tafel): pols halverwege de dij, vingers naar de knie en iets naar binnen
		var hip: Vector3 = rig.bone_root_pos("Bip01 %s Thigh" % side)
		var knee: Vector3 = rig.bone_root_pos("Bip01 %s Calf" % side)
		if knee == Vector3.ZERO:
			knee = hip + Vector3(0, 0, -0.42)
		var along := (knee - hip).normalized()
		var wl2 := hip.lerp(knee, 0.42 + _rest_width * 0.3) + Vector3(-sg * 0.015, 0.085, 0.0)
		var fdir := (along + Vector3(-sg * (0.35 + _rest_turn * 0.5), 0, 0)).normalized()
		fdir = (fdir + Vector3.DOWN * 0.35).normalized()
		var palm2 := (Vector3.DOWN + Vector3(sg * 0.25, 0, 0)).normalized()
		palm2 = (palm2 - fdir * palm2.dot(fdir)).normalized()
		return [wl2, hand_basis(side, fdir, palm2), "rest"]
	if kind == "fold":
		# handen gevouwen op het vilt: links plat en naar binnen gedraaid, rechts er losjes overheen
		var rim0 := rim_at(0.0)
		var aL := 1.0 + _rest_turn * 0.5
		var dirL := Vector3(sin(aL), 0, -cos(aL))
		var wl := Vector3(-0.15 - _rest_width * 0.5, 0, -(rim0 + 0.045))
		var back_l := wl + dirL * 0.08
		if side == "L":
			var r2: Array = _lay_hand("L", Vector2(wl.x, wl.z), dirL, 0.0, 0.03)
			r2.append("rest")
			return r2
		var aR := 0.85 + _rest_turn * 0.5
		var dirR := Vector3(-sin(aR), 0, -cos(aR))
		var wr := back_l - dirR * 0.07
		var r3: Array = _lay_hand("R", Vector2(wr.x, wr.z), dirR, 0.032, 0.045)
		r3.append("cup")
		return r3
	# rail: onderarm op de rand, hand iets naar binnen gedraaid op het vilt
	var x := sg * (0.16 + _rest_width)
	var a2 := 0.72 + _rest_turn + (0.12 if side == "L" else 0.0)   # niet spiegelbeeldig: links iets meer gedraaid
	var dir2 := Vector3(-sg * sin(a2), 0, -cos(a2))
	var r4: Array = _lay_hand(side, Vector2(x, -(rim_at(x) + 0.012)), dir2)
	r4.append("rest")
	return r4

func _update_rest(dt: float) -> void:
	var busy := maxf(gw_r, gw_l) > 0.01
	if _t >= _rest_next and not busy:
		_rest_next = _t + rng.randf_range(9.0, 22.0)
		var total := 0.0
		for k in REST_KINDS.size():
			if REST_KINDS[k] != rest_kind and (REST_KINDS[k] != "cards" or cards_local != null):
				total += REST_WEIGHTS[k]
		var r := rng.randf() * total
		for k in REST_KINDS.size():
			if REST_KINDS[k] == rest_kind or (REST_KINDS[k] == "cards" and cards_local == null):
				continue
			r -= REST_WEIGHTS[k]
			if r <= 0.0:
				_switch_rest(REST_KINDS[k])
				break
	_rest_t = minf(_rest_t + dt / 0.95, 1.0)
	var want := 1.0
	if rest_kind == "mocap" or not seated:
		want = 0.0
	if mocap != null and ARM_FIDGETS.has(mocap.current()["fidget"]):
		want = 0.0
	want *= 1.0 - smoothstep(0.3, 0.46, _lean_back())
	_rest_w = move_toward(_rest_w, want, dt * 1.1)
	var e := smoothstep(0.0, 1.0, _rest_t)
	for side in ["R", "L"]:
		var tg := _rest_target(side)
		if _rest_t < 1.0 and _rest_from.has(side):
			var fr: Array = _rest_from[side]
			var p: Vector3 = (fr[0] as Vector3).lerp(tg[0], e) + Vector3.UP * sin(_rest_t * PI) * 0.035
			var q: Quaternion = (fr[1] as Basis).get_rotation_quaternion().slerp((tg[1] as Basis).get_rotation_quaternion(), e)
			var pose: String = tg[2] if e > 0.55 else (_rest_cur[side][2] if _rest_cur.has(side) else tg[2])
			_rest_cur[side] = [p, Basis(q), pose]
		else:
			_rest_cur[side] = tg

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

## Arm met mocap als basis: de mocap-pols (uit de tafel gehouden) en de mocap-elleboogrichting, overvloeiend naar
## het gebaardoel met gewicht `w`. De handstand komt uit de mocap, of (gebaar) uit pron/flex.
func _solve_arm_mocap(side: String, gesture_target: Vector3, pron: float, flex: float, w: float) -> void:
	var pre := "Left" if side == "L" else "Right"
	var up: Node3D = rig.bone(pre + "UpperArm")
	var low: Node3D = rig.bone(pre + "LowerArm")
	var hand: Node3D = rig.bone(pre + "Hand")
	var sg := -1.0 if side == "L" else 1.0
	up.basis = rig.mocap.get(pre + "UpperArm", Basis.IDENTITY)
	low.basis = rig.mocap.get(pre + "LowerArm", Basis.IDENTITY)
	hand.basis = rig.mocap.get(pre + "Hand", Basis.IDENTITY)
	var ux := local_xf(up)
	var lx := ux * low.transform
	var hx := lx * hand.transform
	var off := arm_offset(hx.origin, lx.origin, ux.origin)
	var wrist := table_safe(hx.origin + off, true)
	w = clampf(w, 0.0, 1.0)
	var ws := smoothstep(0.0, 1.0, w)
	# rusthouding (handen op de rand, gevouwen, op de kaarten) bovenop de mocap
	var rb := smoothstep(0.0, 1.0, _rest_w) if _rest_cur.has(side) else 0.0
	var hand_w: Basis = hx.basis.orthonormalized()
	if rb > 0.0:
		var rc: Array = _rest_cur[side]
		wrist = wrist.lerp(rc[0], rb)
		hand_w = Basis(hand_w.get_rotation_quaternion().slerp((rc[1] as Basis).get_rotation_quaternion(), rb))
	var tgt := wrist.lerp(gesture_target, ws)
	if ws > 0.0:
		tgt = table_safe(tgt) if tgt.y < gesture_target.y else tgt
	elif rb > 0.0:
		tgt = table_safe(tgt)    # overgang mocap <-> rust: nooit door de rand heen
	var pole_m: Vector3 = (lx.origin + off * 0.9) - (ux.origin + hx.origin + off) * 0.5
	var pole_r := Vector3(sg * 0.75, -0.55, 0.35)      # rust: ellebogen iets naar buiten en omlaag
	var pole_g := Vector3(sg * 0.6, -0.8, 0.4)
	var pole := pole_m.normalized().lerp(pole_r.normalized(), rb).lerp(pole_g.normalized(), ws)
	var bl: Basis = rig.solve_chain(up, low, hand, tgt, pole, ux.basis, lx.basis)
	var hm: Quaternion = (bl.inverse() * hand_w).orthonormalized().get_rotation_quaternion()
	var hg: Quaternion = (Basis(Vector3.UP, sg * pron * PI * 0.5) * Basis(Vector3.RIGHT, flex)).get_rotation_quaternion()
	hand.basis = Basis(hm.slerp(hg, ws))
	_eff[side] = tgt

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
	# motion capture: basishouding van romp, benen en armen (de procedurele lagen komen erbovenop)
	if mocap != null:
		mocap.set_style(MOOD_TEMPO[mood] * _tempo_bias, clampf(MOOD_BACK[mood] + _back_bias, 0.0, 0.45) * (1.0 - maxf(gw_r, gw_l)))
		mocap.advance(dt)
		mocap.pose(_pose)
		_temper_lean(_pose)
		rig.mocap = _pose
		rig.mocap_hips = _pose["_hips"]
		rig.set_hips(rig.dims["hips_seated"], SEAT_HIPS_Z)
	# ademhaling
	var br := sin(tt * TAU * _p["rate"])
	var breath: float = _p["amp"] * br
	rig.set_chest_scale(0.0048 * breath)
	# romp
	var lean_base: float = (TABLE_LEAN.get(mocap.sex, 0.05) * (1.0 - _lean_back()) if mocap != null else SEAT_BASE_LEAN) if seated else 0.02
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
	# oogbewegingen (saccades): meestal klein, soms een grotere sprong; daarbij vaak een knipper en een kort brauwtje
	if _t >= _sacc_next:
		_sacc_next = _t + rng.randf_range(0.4, 2.4)
		var big := rng.randf() < 0.25
		var ns := Vector2(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.05, 0.04)) if big else Vector2(rng.randf_range(-0.035, 0.035), rng.randf_range(-0.02, 0.02))
		if big and rng.randf() < 0.4 and _blink_next > 0.15:
			_blink_next = 0.02
		if big and rng.randf() < 0.3:
			_brow_flick = rng.randf_range(0.12, 0.25)
		_sacc = ns
	# lippen: af en toe even op elkaar persen of de onderlip optrekken (nadenken)
	if _t >= _lip_next:
		_lip_next = _t + rng.randf_range(3.0, 9.0)
		_lip_kind = rng.randi_range(0, 2)
		_lip_until = _t + rng.randf_range(0.6, 1.6)
	var lip_w := 1.0 if _t < _lip_until else 0.0
	_lip = lerpf(_lip, lip_w, 1.0 - exp(-6.0 * dt))
	_brow_flick = lerpf(_brow_flick, 0.0, 1.0 - exp(-2.5 * dt))
	# reiken: ligt een gebaardoel buiten bereik, dan buigt de romp naar voren (niet met gestrekte armen graaien)
	var need := -1.0
	if mocap != null:
		if seated:
			_update_rest(dt)
		var arm: float = rig.dims["upper_len"] + rig.dims["fore_len"]
		for sd in [["Right", hand_r, gw_r, "R"], ["Left", hand_l, gw_l, "L"]]:
			var sh: Vector3 = local_xf(rig.bone(sd[0] + "UpperArm")).origin
			if sd[2] > 0.01:
				need = maxf(need, (sh.distance_to(sd[1]) - arm * 0.9) * sd[2])
			if _rest_w > 0.01 and _rest_cur.has(sd[3]):
				need = maxf(need, (sh.distance_to(_rest_cur[sd[3]][0]) - arm * 0.84) * _rest_w * (1.0 - sd[2]))
	if maxf(gw_r, gw_l) > 0.01 or _rest_w > 0.01:
		_reach_lean = clampf(_reach_lean + clampf(need, -0.05, 0.2) * 6.0 * dt, 0.0, 0.6)
	else:
		_reach_lean = lerpf(_reach_lean, 0.0, 1.0 - exp(-3.0 * dt))
	var spine_pitch: float = lean_base + _p["lean"] + lean_add + _reach_lean + 0.0075 * br * _p["amp"]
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
	# knipperen: snel dicht, trager open; wisselende duur, soms half of dubbel
	_blink_next -= dt
	var blink := 0.0
	if _blink_next <= 0.0:
		_blink_t += dt
		var u := clampf(_blink_t / _blink_dur, 0.0, 1.0)
		blink = _blink_amp * (u / 0.35 if u < 0.35 else 1.0 - smoothstep(0.35, 1.0, u))
		if _blink_t >= _blink_dur:
			_blink_t = 0.0
			_blink_next = _p["blink"] * rng.randf_range(0.5, 1.6)
			_blink_dur = rng.randf_range(0.13, 0.24)
			_blink_amp = 0.6 if rng.randf() < 0.1 else 1.0
			if rng.randf() < 0.12:
				_blink_next = 0.22
	rig.set_lids(clampf(_p["lid"] - blink * 1.1 + (smile_add * 0.15) + _brow_flick * 0.2, 0.0, 1.0))
	rig.set_brows(clampf(_p["bi"] + _brow_flick * 0.5, -1.0, 1.0), clampf(_p["br"] + smile_add * 0.3 + _brow_flick, -1.0, 1.0))
	var sm := clampf(_p["smile"] + smile_add + (0.08 if _lip_kind == 2 else 0.0) * _lip, -1.0, 1.0)
	var asym: float = _p["asym"] + (0.6 if _lip_kind == 2 else 0.0) * _lip
	var press: float = _p["press"] + (0.45 if _lip_kind == 0 else 0.0) * _lip
	var q := Vector3(snappedf(sm, 0.04), snappedf(asym, 0.1), snappedf(press, 0.08))
	if q != _last_mouth_q:
		_last_mouth_q = q
		rig.set_mouth(q.x, q.y, q.z)
	# kaak en onderlip: lippen een fractie uit elkaar bij het uitademen, onderlip bij nadenken
	rig.set_jaw(snappedf(clampf(0.012 + 0.018 * maxf(0.0, -br) * (1.0 - press) + jaw_add, 0.0, 1.0), 0.006),
		snappedf((0.35 if _lip_kind == 1 else 0.0) * _lip, 0.05))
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
	if mocap != null:
		_solve_arm_mocap("R", hand_r + off_r, pron_r, flex_r, gw_r)
		_solve_arm_mocap("L", hand_l + off_l, pron_l, flex_l, gw_l)
		for sd2 in [["R", gw_r], ["L", gw_l]]:
			var cur_pose: String = rig.get_hand_pose(sd2[0])
			if sd2[1] < 0.04 and (cur_pose == "relaxed" or cur_pose == _auto_pose.get(sd2[0], "")):
				_auto_pose[sd2[0]] = _rest_cur[sd2[0]][2] if _rest_w > 0.5 and _rest_cur.has(sd2[0]) else "relaxed"
				rig.set_hand_pose(sd2[0], _auto_pose[sd2[0]])
	else:
		_solve_arm("R", hand_r + off_r, pron_r, flex_r, arm_w_r)
		_solve_arm("L", hand_l + off_l, pron_l, flex_l, arm_w_l)
	_update_chip(dt)

## Hoe ver iemand nu achterover zit (0..1), zoals de mocap-laag het mengt.
func _lean_back() -> float:
	if mocap == null:
		return 0.0
	return clampf(MOOD_BACK[mood] + _back_bias, 0.0, 0.45) * (1.0 - maxf(gw_r, gw_l))

## Sommige mocap-clips zijn opgenomen leunend op een gewone tafel (ellebogen erop): het hoofd komt dan tot 0,45 m naar
## voren of ver opzij. Aan de pokertafel (rand, buren dichtbij) oogt dat als over de tafel hangen. Daarom: hoe ver het
## hoofd door romp en nek uit het lood komt (benaderde segmentlengtes); boven LEAN_FREE wordt de rest zacht
## ingedrukt (LEAN_SLOPE) door de romp- en nekrotaties evenredig terug te schalen. Heupen en benen blijven ongemoeid.
const LEAN_FREE := 0.11
const LEAN_SLOPE := 0.3
const LEAN_CHAIN := [["SpineLow", 0.12], ["SpineMid", 0.12], ["Spine", 0.2], ["Neck", 0.1], ["Head", 0.1]]

func _temper_lean(pose: Dictionary) -> void:
	var hips: Basis = pose.get("Hips", Basis.IDENTITY)
	var q := Quaternion.IDENTITY
	var p := Vector3.ZERO
	for c in LEAN_CHAIN:
		if pose.has(c[0]):
			q = q * (pose[c[0]] as Basis).get_rotation_quaternion()
		p += Basis(q) * Vector3(0, c[1], 0)
	p = hips * p
	var d := Vector2(p.x, p.z).length()
	if d <= LEAN_FREE:
		return
	var want := LEAN_FREE + (d - LEAN_FREE) * LEAN_SLOPE
	var s := want / d
	for c in LEAN_CHAIN:
		if pose.has(c[0]):
			pose[c[0]] = Basis(Quaternion.IDENTITY.slerp((pose[c[0]] as Basis).get_rotation_quaternion(), s))
