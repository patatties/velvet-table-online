extends Node3D
## Achtergrond van het hoofdmenu: het jachtdek bij zonsondergang met een langzame, filmische camera
## (zachte dolly rond de tafel, lichte scherptediepte). Geen spel, geen personages.

const TableView = preload("table_view.gd")
const Settings = preload("settings.gd")
const Session = preload("session.gd")
const Graphics = preload("graphics.gd")

var view
var path := Callable()          # (t) -> [positie, kijkpunt]: andere camerabaan (menu_figure.gd)
var _t := 0.0
var _attr: CameraAttributesPractical

func _ready() -> void:
	view = TableView.new()
	view.name = "Backdrop"
	add_child(view)
	view.build_backdrop(Session.quality if Session.quality >= 0 else Settings.quality_index)
	view.yacht.set_time(Session.time_override if Session.time_override >= 0.0 else 0.32)
	view.camera.fov = 44.0
	# de vlag zou op dit camerapad telkens half door de beeldrand steken
	for part in ["Flag", "Flagpole"]:
		var node: Node3D = view.find_child(part, true, false)
		if node != null:
			node.visible = false
	_attr = CameraAttributesPractical.new()
	if Graphics.dof_allowed:
		_attr.dof_blur_far_enabled = true
		_attr.dof_blur_far_distance = 9.0
		_attr.dof_blur_far_transition = 14.0
		_attr.dof_blur_amount = 0.04
	view.camera.attributes = _attr
	_t = 9.0
	_apply()

func _process(delta: float) -> void:
	_t += delta
	_apply()

## Camerapad: een trage boog langs de tafel met de zon erachter, licht op en neer (periode ca. 80 s).
func _apply() -> void:
	var w := TAU * _t / 90.0
	# tussen twee lege stoelen door (stoelen staan om de 60 graden), langzaam heen en weer
	var a := deg_to_rad(30.0) + deg_to_rad(13.0) * sin(w) + deg_to_rad(4.0) * sin(w * 2.3 + 1.0)
	var r := 1.95 + 0.18 * sin(w * 1.3 + 0.4)
	var h := 1.2 + 0.12 * sin(w * 0.9 + 2.0)
	var pos := Vector3(sin(a) * r, h, cos(a) * r)
	# kijkt over de tafel heen naar de horizon (zon), iets meedraaiend
	var target := Vector3(-sin(a) * 0.8, 0.72, -2.2)
	if path.is_valid():
		var p: Array = path.call(_t)
		pos = p[0]
		target = p[1]
	view.rig.transform = Transform3D(Basis.looking_at(target - pos, Vector3.UP), pos)
	view.camera.transform = Transform3D(Basis.from_euler(Vector3(0, 0, sin(w * 1.7) * 0.006)), Vector3.ZERO)
