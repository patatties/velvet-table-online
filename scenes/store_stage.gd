extends Control
## Het eigen personage groot in beeld voor de store: staand op het draaiplateau, of zittend aan een tafelblad als je het
## aan tafel moet zien (handen, trucs, emotes, winstmomenten). Slepen draait en kantelt, het wiel zoomt.
## Het beeld vult het hele scherm; `free_area` zegt waar geen panelen staan, daar komt het onderwerp in het midden.

const Studio = preload("res://game/avatar/avatar_studio.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const Builder = preload("res://game/avatar/creator_avatar_builder.gd")
const Social = preload("res://game/avatar/avatar_social.gd")
const SocialEmotes = preload("res://game/avatar/emotes/social.gd")
const Dims = preload("res://game/table_dims.gd")
const Mats = preload("res://game/materials.gd")
const MeshUtil = preload("res://game/mesh_util.gd")
const CardArt = preload("res://game/card_art.gd")
const CardNode = preload("res://game/card_node.gd")
const Graphics = preload("res://game/graphics.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")
const Wear = preload("res://game/avatar/wear/wear.gd")
const CardGuards = preload("res://game/avatar/wear/card_guards.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const Later = preload("res://game/later.gd")

## Een gebaar is helemaal uitgevoerd (niet afgebroken door iets anders).
signal move_done

## seat: aan tafel. at: waar de camera naar kijkt, een punt of een lichaamsdeel (+ off). yaw en pitch in radialen.
## light: deel van het studiolicht. calm: handen stil op de rand, zodat pols en vingers goed te zien blijven.
const VIEWS := {
	"figure": {"at": Vector3(0, 0.93, 0), "dist": 4.7, "yaw": -0.35, "pitch": 0.03},
	# R2-108: zittende passtand — aan de rail, met kaartpaar en fiches, zoals aan tafel
	"fit": {"seat": true, "at": Vector3(0, 1.0, -0.32), "dist": 2.15, "yaw": -0.38, "pitch": 0.15},
	"face": {"at": "eyes", "off": Vector3(0, -0.03, 0), "dist": 0.95, "yaw": -0.5, "pitch": 0.04},
	"head": {"at": "eyes", "off": Vector3(0, 0.05, 0), "dist": 1.35, "yaw": -0.55, "pitch": 0.12},
	"ear": {"at": "eyes", "off": Vector3(0.05, -0.06, 0.11), "dist": 0.65, "yaw": 1.15, "pitch": 0.0},
	"neck": {"at": "eyes", "off": Vector3(0, -0.2, 0.04), "dist": 0.95, "yaw": 0.0, "pitch": 0.1},
	"chest": {"at": "eyes", "off": Vector3(-0.06, -0.28, 0), "dist": 0.95, "yaw": -0.45, "pitch": 0.07},
	"wrist_l": {"light": 0.75, "hands": "L", "at": "LeftHand", "off": Vector3(0, 0, -0.01), "dist": 0.7, "yaw": 0.35, "pitch": 0.75},
	"wrist_r": {"light": 0.75, "hands": "R", "at": "RightHand", "off": Vector3(0, 0, -0.01), "dist": 0.7, "yaw": -0.35, "pitch": 0.65},
	"finger": {"light": 0.75, "hands": "R", "at": "RightHand", "off": Vector3(-0.01, 0, -0.07), "dist": 0.55, "yaw": -0.35, "pitch": 0.8},
	"hands": {"light": 0.55, "hands": "LR", "at": "hands", "off": Vector3(0, 0, -0.05), "dist": 1.3, "yaw": 0.0, "pitch": 0.65},
	"guard": {"seat": true, "calm": true, "at": Vector3(0.03, 0.77, -(Dims.SEAT_RIM + 0.14)), "dist": 0.65, "yaw": 0.0, "pitch": 0.95},
	"trick": {"seat": true, "at": Vector3(0.05, 1.0, -0.28), "dist": 1.95, "yaw": 0.2, "pitch": 0.16},
	"felt": {"seat": true, "at": Vector3(-0.12, 0.93, -0.34), "dist": 1.6, "yaw": -0.1, "pitch": 0.34},
	"emote": {"seat": true, "at": Vector3(0, 1.04, -0.2), "dist": 2.35, "yaw": 0.12, "pitch": 0.1},
	"win": {"seat": true, "at": Vector3(0, 1.1, -0.2), "dist": 2.8, "yaw": 0.2, "pitch": 0.1},
	# zelfde standen van dichterbij, voor de plaatjes op de kaarten (store_thumbs.gd)
	"card_head": {"seat": true, "calm": true, "at": "eyes", "off": Vector3(0, -0.05, 0), "dist": 0.95, "yaw": -0.3, "pitch": 0.05},
	"card_emote": {"seat": true, "at": Vector3(0, 1.15, -0.2), "dist": 1.35, "yaw": 0.12, "pitch": 0.08},
	"card_win": {"seat": true, "at": Vector3(0, 1.2, -0.2), "dist": 1.7, "yaw": 0.2, "pitch": 0.08},
	"card_trick": {"seat": true, "at": Vector3(0.06, 0.97, -0.32), "dist": 0.8, "yaw": 0.2, "pitch": 0.16},
	"card_felt": {"seat": true, "at": Vector3(-0.16, 0.82, -0.42), "dist": 0.65, "yaw": -0.1, "pitch": 0.42},
}
const CALM_BASES := ["breathe", "neutral1"]
const FOV := 28.0
const ZOOM := Vector2(0.4, 1.5)
const SETTLE := 0.55               # zo lang na het (op)bouwen begint een gebaar
const TABLE_DROP := -0.061         # aan tafel staat alles op de studiovloer, zonder plateau

var free_area := Rect2()           # in de eigen maat; leeg = alles
var view := "figure"
var yaw := 0.0
var zoom := 1.0
var tilt := 0.0                    # eigen kanteling van de speler, bovenop die van de camerastand
var actor: Node3D
var seated := false
var fit_seated := false            # R2-108: zittende passtand in plaats van staan
var fit_posture := "social"        # recline | social | attentive
var last_action := ""              # test/laatste actie: "peek" of "bet"

var _vp: SubViewport
var _tex: TextureRect
var _studio: Node3D
var _builder
var _table: Node3D
var _fit_stack: Node3D             # fiches op tafel bij de zittende passtand
var _fit_bet: Node3D
var _lamps := {}                   # lamp -> sterkte zoals de studio hem zet
var _key := ""
var _age := 0.0
var _queue := []                   # [emote, niveau] wacht tot het personage zit
var _left := -1.0                  # resterende tijd van het lopende gebaar
var _drag := false
var _cam := [Vector3(0, 0.93, 0), 4.7, 0.0]      # doel, afstand, kanteling zoals nu getoond
var _yaw_goal = null
var _snap := true

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_builder = Builder.new()
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.handle_input_locally = false
	_vp.size = Vector2i(1280, 720)
	add_child(_vp)
	_studio = Studio.new()
	_vp.add_child(_studio)
	_studio.build(true)
	_studio.camera.fov = FOV
	for l in [_studio.key, _studio.fill, _studio.rim_l, _studio.rim_r]:
		_lamps[l] = l.light_energy
	_tex = TextureRect.new()
	_tex.texture = _vp.get_texture()
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_tex)
	set_running(false)

## Alleen rekenen en tekenen als de store open is; dicht = personage weg.
func set_running(on: bool) -> void:
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	set_process(on)
	if not on:
		stop()
		_key = ""
		_drag = false
		if actor != null:
			actor.queue_free()
			actor = null

# ------------------------------------------------------------------ personage en tafel

## Toont dit personage in camerastand `p_view`. Bouwt alleen opnieuw als het uiterlijk of de houding anders is.
func show_look(app, p_view: String) -> void:
	if not VIEWS.has(p_view):
		p_view = "figure"
	# R2-108: in de zittende passtand worden kleding en handschoenen aan tafel getoond; sieraden houden hun close-up
	if fit_seated and p_view in ["figure", "hands"]:
		p_view = "fit"
	var sit: bool = VIEWS[p_view].get("seat", false)
	var key: String = app.key()
	if actor == null or key != _key or sit != seated:
		stop()
		_key = key
		_snap = _snap or sit != seated or actor == null
		_set_seated(sit)
		if actor != null:
			actor.queue_free()
		actor = Actor.new()
		_studio.turntable.add_child(actor)
		actor.setup(_builder.build(app), sit, 77)
		if sit:
			if actor.mocap != null and not fit_seated:          # rechtop, niet over de tafel geleund: anders zit het hoofd voor de handen
				actor.mocap.restrict(CALM_BASES, [])
			if fit_seated:
				actor.set_posture(fit_posture, true)
			actor.set_reach(Dims.SEAT_RIM)
			actor.set_rim(_rim())
			actor.set_cards(Vector3(0, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.135)))
		_lay_guard(app if sit else null)
		_age = 0.0
	elif sit and actor != null:
		# zelfde personage, andere zittende stand: houding bijwerken (bv. van fit naar truc of andersom)
		if fit_seated and p_view == "fit":
			if actor.posture != fit_posture:
				actor.set_posture(fit_posture, true)
		elif actor.posture != "":
			actor.set_posture("", true)
	if p_view != view or _snap:
		view = p_view
		zoom = 1.0
		tilt = 0.0
		_yaw_goal = VIEWS[view]["yaw"]
		if _snap:
			yaw = _yaw_goal
	var light: float = VIEWS[view].get("light", 1.0)          # dicht op een witte handschoen is de volle studiolamp te veel
	# rec-ui (B56): iets meer studio-licht, zodat het personage naast de donkere panelen niet wegvalt
	var boost := 1.18 if light >= 1.0 else light
	for l in _lamps:
		l.light_energy = _lamps[l] * boost
	_calm(VIEWS[view].get("calm", false))
	_show_hands(VIEWS[view].get("hands", ""))

## Is iets op deze plek bij het personage in beeld te zien? (haar over de oren, dichte boord)
func visible_on(slot: String) -> bool:
	if actor == null or not slot in ["earrings", "necklace"]:
		return true
	if not _seen.has(_key + slot):
		_seen[_key + slot] = Wear.fits(actor.avatar, slot)
	return _seen[_key + slot]

var _seen := {}
var _guard: Node3D

## Kaartbeschermer op de rechterkaart, zoals aan tafel (card_guards.gd).
func _lay_guard(app) -> void:
	if _guard != null:
		_guard.queue_free()
		_guard = null
	var look: String = Wear.look_of(app, "card_guard") if app != null else ""
	if look == "":
		return
	_guard = CardGuards.make(look)
	_guard.position = Vector3(CardGuards.ON.x, Dims.TOP_Y + 0.004, -(Dims.SEAT_RIM + CardGuards.ON.y))
	_table.add_child(_guard)

## Staand de hand(en) voor de borst, rug naar boven: zo zijn pols, vingers en handschoenen goed te zien (als in de creator).
const HAND_SHOW := Vector3(0.15, 1.12, -0.36)

func _show_hands(which: String) -> void:
	if seated or actor == null:
		return
	for side: String in ["L", "R"]:
		var up := which.contains(side)
		actor.rig.set_hand_pose(side, "open" if up else "relaxed")
		actor.set("hand_" + side.to_lower(), HAND_SHOW * Vector3(-1 if side == "L" else 1, 1, 1) if up else actor.rest_target(side))
		actor.set("pron_" + side.to_lower(), 0.95 if up else 0.1)

## R2-108: zittende passtand bedienen: houding wisselen (recline/social/attentive), kaarten bekijken, korte inzet.
func set_fit_posture(pid: String) -> void:
	if not pid in ["recline", "social", "attentive"]:
		return
	fit_posture = pid
	if actor != null and seated and view == "fit":
		actor.set_posture(pid, false)

func peek_cards() -> bool:
	if actor == null or not seated or not fit_seated:
		return false
	actor.set_posture(fit_posture, false)
	actor.gesture_peek(Vector3(0, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.135)))
	last_action = "peek"
	return true

func bet_once() -> bool:
	if actor == null or not seated or not fit_seated:
		return false
	actor.set_posture(fit_posture, false)
	actor.gesture_bet(Vector3(0.34, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.05)), Vector3(-0.04, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.42)))
	last_action = "bet"
	if _fit_bet != null:
		_fit_bet.set_amount(0)
		Later.run(self, 0.95, func(): if _fit_bet != null: _fit_bet.set_amount(30))
	return true

func _calm(on: bool) -> void:
	if not seated:
		return
	if on:
		actor._switch_rest("rail")
		actor._rest_next = 1.0e9
	elif actor._rest_next > 1.0e8:
		actor._rest_next = actor._t + 8.0
	if actor.mocap != null:
		actor.mocap.suspended = on
		if on:
			actor.mocap.stop_fidget()

func _set_seated(on: bool) -> void:
	seated = on
	if on and _table == null:
		_build_table()
	if _table != null:
		_table.visible = on
	_studio.turntable.position.y = TABLE_DROP if on else 0.0
	var plat := _studio.get_node_or_null("Platform")
	if plat != null:
		plat.visible = not on

## Afstand van de stoel tot de middellijn van de rand, voor x = -0,6 .. 0,6 (zoals TableView._rim_samples).
static func _rim() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for k in 13:
		var x := -0.6 + 0.1 * k
		out.append(Dims.SEAT_RIM + Dims.B - Dims.B * sqrt(1.0 - pow(x / Dims.A, 2.0)))
	return out

## Stoel en tafel zoals in het spel, met de speler aan de lange kant.
func _build_table() -> void:
	_table = Node3D.new()
	_table.name = "Table"
	_studio.turntable.add_child(_table)
	var chair := Mats.leather(Color(0.17, 0.045, 0.06), true, false)
	var lift := Dims.SEAT_TOP - 0.5
	_part(MeshUtil.rounded_box(Vector3(0.54, 0.11, 0.52), 0.04, 5), chair, Vector3(0, 0.445 + lift, 0.1))
	_part(MeshUtil.rounded_box(Vector3(0.52, 0.6, 0.1), 0.05, 5), chair, Vector3(0, 0.8 + lift, 0.36)).rotation_degrees.x = 8.0
	for sx in [-1.0, 1.0]:
		_part(MeshUtil.rounded_box(Vector3(0.06, 0.045, 0.4), 0.02, 3), chair, Vector3(sx * 0.29, 0.64 + lift, 0.15))
	_part(_cyl(0.035, 0.4 + lift), Mats.std(Color(0.05, 0.04, 0.04), 0.35, 0.7), Vector3(0, 0.2 + lift * 0.5, 0.1))
	_part(_cyl(0.26, 0.016), Mats.brass(), Vector3(0, 0.008, 0.1))
	var c := Vector3(0, 0, -(Dims.SEAT_RIM + Dims.B))
	var r := Dims.RAIL_R
	var under := Dims.RAIL_Y - Dims.RAIL_FLAT * r
	var wood := Mats.wood(Color(0.06, 0.025, 0.015), Color(0.20, 0.09, 0.045), 0, 50.0, 2.5)
	_part(_cyl(1.0, 0.075), wood, c + Vector3(0, under - 0.03, 0)).scale = Vector3(Dims.A + r * 0.55, 1, Dims.B + r * 0.55)
	_part(_cyl(0.16, under - 0.03), wood, c + Vector3(0, (under - 0.03) * 0.5, 0))
	_part(_cyl(0.38, 0.03), wood, c + Vector3(0, 0.015, 0))
	_part(_cyl(1.0, 0.03), Mats.felt(), c + Vector3(0, Dims.TOP_Y - 0.015, 0)).scale = Vector3(Dims.A - r * 0.6, 1, Dims.B - r * 0.6)
	_part(MeshUtil.oval_tube(Dims.A, Dims.B, r, Dims.RAIL_Y, 200, 20, 4.2, Dims.RAIL_FLAT), Mats.leather(Color(0.085, 0.04, 0.032), true), c)
	_part(MeshUtil.oval_tube(Dims.A - r, Dims.B - r, 0.006, Dims.TOP_Y + 0.002, 200, 8), Mats.brass(), c)
	CardArt.ensure(self)
	for sx in [-1.0, 1.0]:
		var card := CardNode.new()
		card.set_card(-1)
		card.position = Vector3(sx * 0.026, Dims.TOP_Y + 0.0015 + (0.001 if sx > 0 else 0.0), -(Dims.SEAT_RIM + 0.135))
		card.rotation.y = -sx * 0.06
		_table.add_child(card)
		card.set_open(false)
	# R2-108: fiches bij de zittende passtand (eigen stapel en een korte inzet), zoals aan tafel
	_fit_stack = ChipStack.new(false)
	_fit_stack.position = Vector3(0.34, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.05))
	_table.add_child(_fit_stack)
	_fit_stack.set_amount(970)
	_fit_bet = ChipStack.new(true)
	_fit_bet.position = Vector3(-0.04, Dims.TOP_Y, -(Dims.SEAT_RIM + 0.42))
	_table.add_child(_fit_bet)
	_fit_bet.set_amount(0)

func _part(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	_table.add_child(mi)
	return mi

static func _cyl(radius: float, height: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	return c

# ------------------------------------------------------------------ gebaren

## Speelt emote `e` (wire-nummer). false = die bestaat niet.
func play(e: int, level := 1) -> bool:
	if actor == null or not Social.emote_ok(e):
		return false
	_drop_chip()
	_queue = [e, level]
	_left = -1.0
	return true

func playing() -> bool:
	return _left >= 0.0 or not _queue.is_empty()

func stop() -> void:
	if actor != null and _left >= 0.0:
		actor._finish_to_rest(actor._new_gesture(""), 0.25)      # ook voor de oude gebaren, die Social.stop niet kent
		_drop_chip()
	_queue = []
	_left = -1.0
	if _fit_bet != null:
		_fit_bet.set_amount(0)

## Een afgebroken vingerrol laat anders zijn fiche in de hand achter.
func _drop_chip() -> void:
	if actor != null and actor._chip != null:
		actor._remove_chip()

func _moves(dt: float) -> void:
	_age += dt
	if not _queue.is_empty() and _age >= SETTLE:
		var q := _queue
		_queue = []
		actor.set_meta(SocialEmotes.AT, _studio.camera.global_position)      # wijzen en proosten naar de kijker
		actor.play_emote(q[0], q[1])
		var trick: Node = actor.get_node_or_null("TrickPlayer")       # een truc duurt per niveau anders, en langer als hij misgaat
		_left = (trick.dur if trick != null and trick.running() else float(Social.emote(q[0]).get("secs", 2.0))) + 0.3
	elif _left >= 0.0:
		_left -= dt
		if _left < 0.0:
			move_done.emit()

# ------------------------------------------------------------------ camera

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		if ev.button_index == MOUSE_BUTTON_LEFT:
			_drag = ev.pressed
		elif ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(0.88)
		elif ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(1.0 / 0.88)
	elif ev is InputEventMouseMotion and _drag:
		turn(ev.relative.x * 0.011)
		tilt = clampf(tilt + ev.relative.y * 0.004, -0.5, 0.9)

func turn(a: float) -> void:
	_yaw_goal = null
	yaw = wrapf(yaw + a, -PI, PI)

func zoom_by(f: float) -> void:
	zoom = clampf(zoom * f, 0.26 if view == "figure" else ZOOM.x, ZOOM.y)

## Plek van een lichaamsdeel in de ruimte van het draaiplateau.
func _spot(part: String) -> Vector3:
	var fallback := {"eyes": Vector3(0, 1.22 if seated else 1.56, -0.1), "LeftHand": Vector3(-0.16, 0.83, -0.3), "RightHand": Vector3(0.16, 0.83, -0.3)}
	if part == "hands":
		return (_spot("LeftHand") + _spot("RightHand")) * 0.5
	var rig = actor.rig if actor != null else null
	if rig == null or not is_instance_valid(actor):
		return fallback[part]
	if part == "eyes":
		return _studio.turntable.to_local(rig.eye_center_world()) if rig.eyes.size() >= 2 else fallback[part]
	var b: Node3D = rig.bone(part)
	return _studio.turntable.to_local(b.global_position) if b != null else fallback[part]

func _aim(v: Dictionary) -> Vector3:
	var at: Vector3 = v["at"] if v["at"] is Vector3 else _spot(v["at"])
	at += v.get("off", Vector3.ZERO)
	if view == "figure" and zoom < 1.0:      # inzoomen gaat naar het gezicht, niet naar de buik
		at = at.lerp(_spot("eyes") - Vector3(0, 0.06, 0), smoothstep(0.95, 0.5, zoom))
	return at

func _process(dt: float) -> void:
	if actor == null:
		return
	_fit_size()
	_moves(dt)
	if actor == null:                        # move_done kan de store sluiten
		return
	var v: Dictionary = VIEWS[view]
	var k := 1.0 if _snap else 1.0 - exp(-dt * 7.0)
	if _yaw_goal != null:
		yaw = lerp_angle(yaw, _yaw_goal, k)
		if absf(angle_difference(yaw, _yaw_goal)) < 0.002:
			_yaw_goal = null
	_studio.turntable.rotation.y = yaw
	_cam[0] = (_cam[0] as Vector3).lerp(_aim(v), k)
	_cam[1] = lerpf(_cam[1], float(v["dist"]) * zoom, k)
	_cam[2] = lerpf(_cam[2], clampf(float(v["pitch"]) + tilt, -0.15, 1.25), k)
	_snap = false
	var cam: Camera3D = _studio.camera
	var target: Vector3 = _studio.turntable.to_global(_cam[0])
	var d: float = _cam[1]
	var pos := target + Vector3(0, sin(_cam[2]), -cos(_cam[2])) * d
	pos.y = maxf(pos.y, 0.08)
	cam.look_at_from_position(pos, target, Vector3.UP)
	var area := free_area if free_area.has_area() else Rect2(Vector2.ZERO, size)
	var per_px := 2.0 * d * tan(deg_to_rad(FOV * 0.5)) / maxf(size.y, 1.0)
	cam.h_offset = -(area.get_center().x - size.x * 0.5) * per_px
	cam.v_offset = (area.get_center().y - size.y * 0.5) * per_px
	var gaze := pos + Vector3(sin(Time.get_ticks_msec() * 0.0007) * 0.2, 0.05, 0)
	if view in ["trick", "felt", "guard", "card_trick", "card_felt"]:
		gaze = _studio.turntable.to_global(Vector3(0.05, Dims.TOP_Y, -0.75))
	actor.set_rest_gaze(gaze)

## Scherp op elk scherm: de 3D-weergave volgt de echte pixels, met de kwaliteitsinstelling van de speler.
func _fit_size() -> void:
	var px := Vector2i((size * get_viewport().get_stretch_transform().get_scale()).round()).max(Vector2i(64, 64))
	if _vp.size == px:
		return
	_vp.size = px
	var q := clampi(Settings.quality_index, 0, 3)
	var r := Graphics.resolve_scale(q, px)
	_vp.scaling_3d_scale = r[0]
	_vp.scaling_3d_mode = r[1]
	_vp.msaa_3d = Viewport.MSAA_2X if q < 2 else Viewport.MSAA_4X
