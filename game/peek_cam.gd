extends Node
## Peek-camera (PKR LOOK AT CARDS / klik op eigen kaarten): een eigen SubViewport met een tweede camera dicht op je
## kaarten, met 3D-hand en kaarten (eigen meshes/materials, geen PKR-assets). TableView.start_peek_cam()/
## stop_peek_cam() zetten hem aan/uit; de HUD toont get_peek_texture() als PiP linksonder (3,0 s).
## De SubViewport heeft een eigen wereld (own_world_3d), zodat hij niets van de echte tafel raakt of kost.

const CardNode = preload("res://game/card_node.gd")
const CardArt = preload("res://game/card_art.gd")
const Mats = preload("res://game/materials.gd")
const MeshUtil = preload("res://game/mesh_util.gd")

const SIZE := Vector2i(512, 256)        # 2:1, past linksonder naast de bordkaarten (PKR)
const DURATION := 3.0                   # seconden zichtbaar (HUD-timer)
const FELT_COL := Color(0.020, 0.255, 0.250)

var active := false
var seat := 0
var _viewport: SubViewport
var _scene: Node3D
var _cards: Array = []
var _cam: Camera3D

func setup(_view = null) -> void:
	name = "PeekCam"
	_viewport = SubViewport.new()
	_viewport.name = "PeekViewport"
	_viewport.size = SIZE
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_build_scene()

func _build_scene() -> void:
	_scene = Node3D.new()
	_scene.name = "PeekScene"
	_viewport.add_child(_scene)
	# sfeer: zacht warm licht + hemelomgeving, zodat het vilt en de kaarten goed leesbaar zijn
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = FELT_COL.darkened(0.35)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.70, 0.78, 0.80)
	env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	_scene.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "PeekLight"
	sun.rotation_degrees = Vector3(-58, 24, 0)
	sun.light_energy = 1.1
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = false
	_scene.add_child(sun)
	# teeal vilt als ondergrond
	var felt_mat := Mats.std(FELT_COL, 0.95, 0.0)
	var felt := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.5, 0.34)
	felt.mesh = plane
	felt.material_override = felt_mat
	felt.position = Vector3(0, 0.0, 0.0)
	_scene.add_child(felt)
	# twee kaarten (open, gezicht naar boven) op het vilt
	for k in 2:
		var c := CardNode.new()
		c.table_shadow = false
		c.set_card(-1)
		c.set_open(true)
		c.position = Vector3((k - 0.5) * 0.072, 0.008 + 0.0008 * k, -0.010 + (0.004 if k == 0 else -0.004))
		c.rotation = Vector3(0.0, (0.06 if k == 0 else -0.05), 0.0)
		c.scale = Vector3.ONE * 1.12
		_scene.add_child(c)
		_cards.append(c)
	# eenvoudige 3D-hand die de kaarten vasthoudt (palm + vingers + duim, eigen primitieven)
	_build_hand()
	_cam = Camera3D.new()
	_cam.name = "PeekCamera"
	_cam.fov = 40.0
	_cam.near = 0.01
	_cam.far = 20.0
	var p0 := Vector3(0.0, 0.185, 0.145)
	_cam.transform = Transform3D(Basis.looking_at(Vector3(0.0, 0.012, -0.012) - p0, Vector3.UP), p0)
	_cam.current = true
	_scene.add_child(_cam)

func _build_hand() -> void:
	var skin := Mats.std(Color(0.80, 0.61, 0.50), 0.62, 0.0)
	var nail := Mats.std(Color(0.90, 0.80, 0.74), 0.35, 0.0)
	var hand := Node3D.new()
	hand.name = "PeekHand"
	_scene.add_child(hand)
	# handpalm rechtsonder, vingers naar de kaarten toe
	var palm := MeshInstance3D.new()
	palm.mesh = MeshUtil.rounded_box(Vector3(0.095, 0.030, 0.090), 0.014, 4)
	palm.material_override = skin
	palm.position = Vector3(0.070, 0.026, 0.165)
	palm.rotation_degrees = Vector3(0, -18, 0)
	hand.add_child(palm)
	# vier vingers over de onderrand/kaart, duim links
	var finger_x := [-0.036, -0.011, 0.014, 0.039]
	for k in 4:
		var f := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.0085
		cap.height = 0.100
		cap.radial_segments = 12
		cap.rings = 4
		f.mesh = cap
		f.material_override = skin
		f.position = Vector3(finger_x[k] + 0.062, 0.024 + 0.001 * k, 0.092 - 0.004 * k)
		f.rotation_degrees = Vector3(84, 6.0 * (k - 1.5), 0)
		hand.add_child(f)
		# nagel
		var n := MeshInstance3D.new()
		var nb := BoxMesh.new()
		nb.size = Vector3(0.012, 0.004, 0.016)
		n.mesh = nb
		n.material_override = nail
		n.position = Vector3(finger_x[k] + 0.056, 0.030 + 0.001 * k, 0.130 - 0.004 * k)
		hand.add_child(n)
	var thumb := MeshInstance3D.new()
	var tc := CapsuleMesh.new()
	tc.radius = 0.010
	tc.height = 0.085
	tc.radial_segments = 12
	tc.rings = 4
	thumb.mesh = tc
	thumb.material_override = skin
	thumb.position = Vector3(-0.035, 0.028, 0.125)
	thumb.rotation_degrees = Vector3(86, -30, 0)
	hand.add_child(thumb)

## Start de peek-camera met de kaarten van de eigen hand (kaartcodes, hoogste links).
func start(cards: Array) -> void:
	seat = 0
	var ordered: Array = cards.duplicate()
	if ordered.size() > 1 and int(ordered[0]) >= 0 and int(ordered[1]) >= 0 and (int(ordered[0]) % 13) < (int(ordered[1]) % 13):
		ordered = [ordered[1], ordered[0]]
	for k in _cards.size():
		(_cards[k] as CardNode).set_card(int(ordered[k]) if k < ordered.size() else -1)
		(_cards[k] as CardNode).set_open(true)
	active = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	set_process(true)

func stop() -> void:
	active = false
	seat = 0
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	set_process(false)

func texture() -> Texture2D:
	return _viewport.get_texture() if _viewport != null else null
