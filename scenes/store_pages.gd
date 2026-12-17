extends Control
## Een tabblad van de store naast het schap: links het paneel (dagdoelen of de wielbewerker), rechts blijft het personage staan.
## StorePages.attach(store) vult goals_slot() en wheel_slot().

const UiTheme = preload("res://game/ui_theme.gd")
const Profile = preload("res://game/store/profile.gd")
const GoalsPanel = preload("res://game/store/goals_panel.gd")
const EmoteWheelEditor = preload("res://scenes/emote_wheel_editor.gd")

var panel_w := 480.0              # breedte van het paneel; het storescherm zet het personage in de rest
var view := "figure"              # camerastand (StoreStage.VIEWS) zolang dit tabblad open is
var panel: Control
var _refresh := Callable()

static func attach(store) -> void:
	var goals := new()
	goals.name = "GoalsPage"
	var g := GoalsPanel.new()
	g.max_milestones = 6
	g.setup(Profile.current())
	goals._place(g, g.refresh)            # ook bij openen: na middernacht zijn er andere doelen
	store.goals_slot().add_child(goals)
	var wheel := new()
	wheel.name = "WheelPage"
	wheel.panel_w = 680.0
	wheel.view = "emote"
	var ed := EmoteWheelEditor.new(170.0)
	ed.previewed.connect(store.preview_move)
	var box := PanelContainer.new()
	var sb: StyleBoxFlat = store.panel_box()
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		sb.set_content_margin(side, 16)
	box.add_theme_stylebox_override("panel", sb)
	box.add_child(ed)
	wheel._place(box, ed.refresh)         # na een aankoop of een wissel via het schap
	store.wheel_slot().add_child(wheel)

func _place(p: Control, refresh: Callable) -> void:
	panel = p
	_refresh = refresh
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(p)
	p.custom_minimum_size.x = panel_w
	p.position = Vector2.ZERO

## Door het storescherm aangeroepen als de tab opengaat.
func open() -> void:
	if Profile.current() != null:
		_refresh.call()
