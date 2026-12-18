extends Node3D
## Het actieve personage in 3D op het dek van het hoofdmenu (MenuBackdrop), met een eigen rustige camerabaan eromheen.
## Het personage wordt op een werkdraad gebouwd (figure_build.gd), zodat camera en knoppen blijven lopen; het vorige blijft staan
## tot het nieuwe klaar is. main.gd wacht per beeld op een lopende bouw voor het naar iets anders gaat.

signal shown                     # het gevraagde personage staat er

const Build = preload("res://game/figure_build.gd")
const Builder = preload("res://game/avatar/creator_avatar_builder.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const Social = preload("res://game/avatar/avatar_social.gd")

const SPOT := Vector3(1.28, 0.0, 1.62)      # naast de tafel, tussen twee stoelen
const SIDE := 0.62                           # zoveel staat hij rechts van het midden van het beeld (m)
const DIST := 2.05
const FOV := 44.0                            # verticale kijkhoek van MenuBackdrop
const CROWN_MARGIN := 0.10                   # veilige bovenmarge boven haar/hoed (deel van de beeldhoogte)

var _eye := 1.58                             # ooghoogte van het personage (lokaal), na het bouwen gemeten
var _crown := 1.80                           # bovenkant hoofd inclusief haar/hoed (lokaal)

var actor: Node3D
var build_ms := 0.0
var elsewhere := Callable()       # () -> bool: bouwt de hoofddraad nu zelf personages (portretten)? Dan ook hier op de hoofddraad
var _backdrop
var _key := ""                    # wat er staat
var _want = null                  # AvatarAppearance die er moet komen
var _want_key := ""
var _job = null                   # Build
var hold := false                 # niets nieuws beginnen
var _light: SpotLight3D

func setup(backdrop) -> void:
	_backdrop = backdrop
	backdrop.view.ship.add_child(self)
	backdrop.path = _camera_at
	position = SPOT
	rotation.y = PI + 0.12         # personages kijken naar -Z; de camera staat aan de +Z-kant
	# zacht warm licht van voren: de zon staat achter hem
	_light = SpotLight3D.new()
	_light.light_color = Color(1.0, 0.87, 0.72)
	_light.light_energy = 5.5
	_light.spot_range = 5.0
	_light.spot_angle = 26.0
	_light.spot_angle_attenuation = 1.6
	_light.shadow_enabled = false
	add_child(_light)
	_light.look_at_from_position(global_transform * Vector3(0.9, 2.3, -2.2), global_transform * Vector3(0, 1.2, 0), Vector3.UP)

## Camera voor MenuBackdrop (R2-096): trage boog van een paar graden, op ooghoogte van het personage.
## De kijkrichting wordt zo gekozen dat de bovenkant van haar/hoed altijd op CROWN_MARGIN onder de bovenrand staat,
## ongeacht het model of de vensterverhouding. De verticale kijkhoek blijft gelijk; bij een smal venster schuift het
## personage dichter naar het midden zodat er ook zijwaarts veilige marge is.
func _camera_at(t: float) -> Array:
	var side := SIDE
	var aspect := 16.0 / 9.0
	if _backdrop != null and _backdrop.view != null and _backdrop.view.get_viewport() != null:
		var sz: Vector2 = _backdrop.view.get_viewport().get_visible_rect().size
		if sz.y > 1.0:
			aspect = sz.x / sz.y
	var fov: float = FOV
	if _backdrop != null and _backdrop.view != null and _backdrop.view.camera != null:
		fov = _backdrop.view.camera.fov
	return frame_camera(_eye, _crown, aspect, fov, t)

## Zuivere camerabaan (testbaar zonder 3D): ooghoogte en kijkrichting zo, dat de bovenkant van haar/hoed altijd op
## CROWN_MARGIN onder de bovenrand staat. Geeft [positie, kijkpunt] in scheepsruimte.
static func frame_camera(eye: float, crown: float, aspect: float, fov: float, t: float) -> Array:
	var w := TAU * t / 90.0
	var a := deg_to_rad(5.0) * sin(w) + deg_to_rad(1.6) * sin(w * 2.3 + 1.0)
	var b := Basis(Vector3.UP, a)
	var side := SIDE * clampf(aspect / (16.0 / 9.0), 0.35, 1.0)
	var cam_y: float = SPOT.y + eye + 0.012 * sin(w * 0.9 + 2.0)
	var pos := SPOT - b.x * side + b.z * (DIST + 0.05 * sin(w * 1.3 + 0.4))
	pos.y = cam_y
	# bovenrand van het beeld in de verte: hoek waarbij het hoofd met marge in beeld blijft
	var half := tan(deg_to_rad(fov * 0.5))
	var y_ndc: float = 1.0 - 2.0 * CROWN_MARGIN
	var crown_angle: float = atan(y_ndc * half)
	var ray: float = sqrt(DIST * DIST + SIDE * SIDE)
	var rel: float = maxf(0.0, crown - eye)
	var pitch: float = clampf(crown_angle - atan(rel / ray), deg_to_rad(-4.0), deg_to_rad(35.0))
	var drop: float = 3.0 * tan(pitch)
	return [pos, pos - b.z * 3.0 + Vector3(0, -drop, 0)]

## Afmetingen van het geplaatste personage: ooghoogte en de bovenkant van hoofd, haar en hoed (lokaal t.o.v. de figuur).
## Skinned meshes (Rocketbox: hoofd en lichaam) staan in de bindruimte met +Z als omhoog; die worden via de hoofdbot
## omgerekend. Losse stukken (hoed aan de BoneAttachment, haar, accessoires) hebben gewoon hun eigen transform.
func _measure() -> void:
	if actor == null or not is_instance_valid(actor):
		return
	var top := 0.0
	var eye := 0.0
	var inv := actor.global_transform.affine_inverse()
	var rig = actor.get("rig")
	var head_bone: Node3D = null
	if rig != null and rig.has_method("bone"):
		head_bone = rig.bone("Head")
	for n in actor.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		if mi.mesh == null:
			continue
		var bb: AABB = mi.get_aabb()
		var rel: Transform3D = inv * mi.global_transform
		var bind := bb.position.z > 1.0 and bb.size.z > bb.size.y and head_bone != null
		if bind:
			rel = inv * head_bone.global_transform * mi.transform
		for k in 8:
			var p: Vector3 = rel * bb.get_endpoint(k)
			if p.y > top and p.y < 2.5:
				top = p.y
	if rig != null and rig.has_method("eye_center_world") and rig.get("eyes") != null and rig.eyes.size() >= 2:
		eye = (inv * rig.eye_center_world()).y
	if top > 1.2:
		_crown = top
	if eye > 1.2 and eye < _crown:
		_eye = eye
	elif top > 1.2:
		_eye = _crown - 0.21

func show_look(app) -> void:
	_want = app
	_want_key = app.key()
	_next()

## Wat er gevraagd is bouwen, als dat nog niet loopt of staat. Niet zolang `hold` (het menu gaat net weg).
func _next() -> void:
	if hold or _want == null or _want_key == _key or _job != null or Build.busy():
		return
	if elsewhere.is_valid() and elsewhere.call():
		_place(Builder.new().build(_want), _want_key)
	else:
		_job = Build.start(_want)

func is_busy() -> bool:
	return _job != null

func _process(_dt: float) -> void:
	if _job != null and _job.done():
		var made: Node3D = _job.take()
		build_ms = _job.ms
		var key: String = _job.key
		_job = null
		if key == _want_key:
			_place(made, key)
		elif made != null:
			made.free()             # achterhaald: niet nog even laten zien
	_next()
	if actor != null and _backdrop != null:
		actor.set_rest_gaze(_backdrop.view.camera.global_position)

func _place(made: Node3D, key: String) -> void:
	_key = key
	if made == null:
		return
	if actor != null:
		actor.queue_free()
	actor = Actor.new()
	add_child(actor)
	actor.setup(made, false, 77)
	actor.set_mood(1)
	actor.set_rest_gaze(_backdrop.view.camera.global_position)
	_measure()
	shown.emit()

func greet() -> void:
	if actor != null:
		actor.play_emote(Social.emote_index("nod"))

func _exit_tree() -> void:
	if _job != null:
		_job.drop(get_tree())       # niet wachten: hij loopt los af, zie figure_build.gd
		_job = null
