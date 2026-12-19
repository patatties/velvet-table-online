extends Node3D
## 3D-presentatie van de tafel op het jachtdek: ovale pokertafel, 6 stoelen, kaarten, fiches, avatars, camera's en licht.
## Luistert naar de signalen van de TableController en animeert met Tweens.

const Later = preload("res://game/later.gd")
const CardNode = preload("card_node.gd")
const Showdown = preload("res://core/showdown.gd")
const Pacing = preload("res://core/pacing.gd")
const CardArt = preload("card_art.gd")
const ChipStack = preload("chip_stack.gd")
const Yacht = preload("yacht.gd")
const Stages = preload("stages.gd")
const Mats = preload("materials.gd")
const MeshUtil = preload("mesh_util.gd")
const Graphics = preload("graphics.gd")
const Settings = preload("settings.gd")
const Session = preload("session.gd")
const Cinematic = preload("cinematic.gd")
const SeatCam = preload("seat_cam.gd")
const RewardMoment = preload("reward_moment.gd")
const Tension = preload("tension.gd")
const AvatarActor = preload("res://game/avatar/avatar_actor.gd")
const AvatarBuilder = preload("res://game/avatar/creator_avatar_builder.gd")      # gemaakt gezicht, anders Rocketbox
const CreatorCatalog = preload("res://game/avatar/creator_catalog.gd")
const MetaHumanBuilder = preload("res://game/avatar/metahuman_avatar_builder.gd")
const MetaHumanCatalog = preload("res://game/avatar/metahuman_catalog.gd")
const AvatarDirector = preload("res://game/avatar/avatar_director.gd")
const AvatarSocial = preload("res://game/avatar/avatar_social.gd")
const Audio = preload("audio.gd")
const Ambience = preload("ambience.gd")
const TableVoices = preload("table_voices.gd")
const NamePlates = preload("name_plates.gd")
const HandNames = preload("res://core/hand_names.gd")
const LogText = preload("log_text.gd")

const Dims = preload("table_dims.gd")
const RocketboxCatalog = preload("res://game/avatar/rocketbox_catalog.gd")
const RbBuilder = preload("res://game/avatar/rocketbox_avatar_builder.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const YachtDressing = preload("res://game/env/yacht_dressing.gd")
const DealerScript = preload("dealer.gd")
const GameLog = preload("game_log.gd")
const WinChips = preload("win_chips.gd")
const RunoutView = preload("runout_view.gd")
const AllinMoment = preload("allin_moment.gd")
const BetRest = preload("bet_rest.gd")
const Stakes = preload("res://core/stakes.gd")
const Runout = preload("res://core/runout.gd")
const OwnBody = preload("own_body.gd")
const Winnings = preload("res://core/winnings.gd")
const CardGuards = preload("res://game/avatar/wear/card_guards.gd")
const CameraDirector = preload("res://game/camera_director.gd")
const PeekCam = preload("res://game/peek_cam.gd")
var A := Dims.A               # halve lengte van de tafel (x), tot de middellijn van de rand (PKR: vaste ovale tafel)
var B := Dims.B               # halve diepte (z)
const TOP_Y := Dims.TOP_Y     # bovenkant van het vilt
const FELT_PRINT := "res://assets/brand/felt_print.png"
const SLOT_COUNT := Dims.SEAT_SLOTS   # 8 fysieke stoelposities rond de tafel (2-6 bezet)
## De dealer zit midden op de lange zijde tegenover de speler (stoel 0 op theta = 0). Voor hem, vanaf de rand: de
## fichebak, het pak kaarten (links van hem, +x), de muck (rechts van hem, -x) en de pot; dan het bord.
## De plekken volgen de tafelmaat (zie _layout_dealer_area).
const DEALER_THETA := PI
var DECK_POS := Vector3(0.22, TOP_Y + 0.012, -0.34)
var POT_POS := Vector3(0.0, TOP_Y, -0.24)
var MUCK_POS := Vector3(-0.21, TOP_Y + 0.002, -0.33)
var TRAY_POS := Vector3(0.0, TOP_Y, -0.43)
const TRAY_SIZE := Vector2(0.37, 0.10)   # fichebak: breedte x diepte
const BOARD_FRONT := 0.115    # voorrand van de bordkaarten (naar de speler): vast, zodat het bord naar de dealer toe groeit
var BOARD_Z := 0.05           # middelpunt van de bordkaarten (volgt uit BOARD_FRONT en BOARD_SCALE, zie setup)
const BOARD_MARGIN := 0.024   # vrije viltstrook rond de bordkaarten (eigen rustige strook, review VT-029/036)
const LOGO_GAP := 0.034       # vrije strook tussen die bordstrook en het gouden logo (review VT-036)
var BOARD_SCALE := 1.85       # bordkaarten groter dan echt, naar het aantal spelers (SeatCam.board_scale), voor leesbaarheid vanuit de stoel (1080p tot ultrawide)
const BOARD_OV_SCALE := 1.66   # in het bovenaanzicht (PKR-look: schuiner/verder overzicht) extra groot; begrensd zodat 5 kaarten op het vilt passen
const BOARD_OV_TILT := 0.42
var BOARD_STEP: float:
	get: return 0.072 * BOARD_SCALE   # met een vingerbreedte ertussen
## Plekken per stoel in stoelruimte: [x (rechts van de speler), afstand voorbij de middellijn van de rand]
const CARD_SPOT := [0.026, 0.135]
const STACK_SPOT := [0.17, 0.095]
const OWN_STACK_SPOT := [0.23, 0.30]      # de eigen stapel iets verder op tafel: aan een kleine tafel staat hij anders achter het actiepaneel
const OWN_STACK_WIDE := [0.27, 0.315]    # vanaf vier spelers (ruime tafel) ook iets verder opzij, naast het kaartpaneel op een breed scherm
const BET_SPOT := [-0.03, 0.17]           # PKR: inzetten dicht voor de speler bij de rand (niet op de bordstrook, ook op de korte zijden)
const BUTTON_SPOT := [-0.2, 0.21]
## Stoelcamera (standaard): op ooghoogte van de speler aan tafel (zitting 0,48 m, ogen ~1,2 m), iets achter de rand,
## kijkt over het bord naar de overkant. De tafel vult de onderste helft, de tegenstanders staan groot in beeld.
## Positie volgt de tafelmaat (zie _setup_cameras). Overzicht blijft als optie (Camera-knop / Tab).
const SEAT_CAM_EYE_Y := 1.25
const SEAT_CAM_BACK := 0.10      # achter het midden van de eigen stoel (zitting), de speler leunt iets naar voren
const SEAT_CAM_LOOK_Y := 0.80
const SEAT_CAM_PITCH := 18.0     # graden omlaag: overbuur met hoofd bovenin, bord net onder het midden
const SEAT_CAM_FOV := 54.0       # verticaal bij 16:9 (horizontaal ~84 graden)
const CAM_MAX_HFOV := 96.0       # bredere schermen (21:9, 32:9): horizontaal nooit breder, verticaal wordt dan kleiner
var SEAT_CAM_POS := Vector3(0.0, SEAT_CAM_EYE_Y, 0.9)
var SEAT_CAM_TARGET := Vector3(0.0, SEAT_CAM_LOOK_Y, -0.45)
const OVERVIEW_FULL := Vector3(0.0, 3.0, 1.8)    # oude stand (fallback); PKR-stand komt uit SeatCam.overview_look
var OVERVIEW_POS := OVERVIEW_FULL      # hoog 2,9 m, 35 graden omlaag (zie SeatCam.overview_look)
var OVERVIEW_TARGET := Vector3(0.0, 0.70, -0.04)
const AVATAR_COLORS := [Color(0.16, 0.19, 0.30), Color(0.34, 0.14, 0.14), Color(0.13, 0.27, 0.22), Color(0.30, 0.24, 0.12), Color(0.24, 0.14, 0.30), Color(0.14, 0.22, 0.30)]
const SKIN_COLORS := [Color(0.78, 0.60, 0.50), Color(0.55, 0.38, 0.28), Color(0.86, 0.70, 0.60), Color(0.42, 0.28, 0.2), Color(0.72, 0.55, 0.42), Color(0.9, 0.75, 0.65)]

var ctrl
var camera: Camera3D
var rig: Node3D
var ship: Node3D
var yacht
var cinema
var reward                        # RewardMoment: het moment na een grote pot of uitschakeling
var tension                       # Tension: muziek, zee en hartslag volgen de spanning
var overview := false
var seats: Array = []          # per bezette stoel: Dictionary met nodes en posities
var empty_chairs: Array = []   # onbezette fysieke stoelposities: alleen stoelmesh (geen avatar/naamplaatje/fiches)
var board_cards: Array = []
var pot_stack
var dealer_button: Node3D
var dealer                     # Dealer (game/dealer.gd): het personage achter de tafel, puur weergave
var deck_node: Node3D          # het pak kaarten voor de dealer
var _cam_tween: Tween
var _turn_seat := -1
var _t := 0.0
var _look := Vector2.ZERO
var _look_target := Vector2.ZERO
var _looking := false
var builder
var director
var voices                     # TableVoices: personages spreken hun handelingen uit
var ambience
var _clock_token := 0           # verhoogt bij elke beurt/handeling: oude tijdwaarschuwingen vervallen
const CLOCK_WARN_LEAD := 5.0    # seconden voor het einde van jouw beurttijd: zachte waarschuwing
var plates
var own_body                   # OwnBody: je eigen personage, vanuit je ogen alleen de armen
var win_chips                  # WinChips: de pot naar de winnaar(s), stacks groeien zichtbaar
var runout                     # RunoutView: winstkansen bij een all-in-runout
var moment                     # AllinMoment: bedrag groot in beeld, blikken en stilte bij een all-in
var _shake := 0.0
var _shake_t := 0.0
var _win_cards: Array = []
var hand_texts := {}            # stoel -> Nederlandse handnaam bij de showdown
var lift_human_cards := true    # eigen kaarten in 3D optillen naar de camera; uit als de HUD ze groot toont (hud.gd)
var open_own_3d := false        # eigen kaarten op het vilt open (gezicht naar boven) voor de kaartcamera in de HUD
## PKR-stand (implementatieplan §0.4): eigen kaarten liggen dicht (gesloten) op het vilt; de faces zie je via de
## peek-camera (klik op je kaarten of LOOK AT CARDS / P). Uit te zetten voor de oude HUD-kaartstanden (tests).
var pkr_own_closed := true
## Geen dealer-personage in beeld in de PKR-stand: kaarten komen uit de schoen (deck) in het midden. De dealer-node
## blijft bestaan (stem/gebaar-API en tests), maar zijn stoel en personage zijn verborgen.
var show_dealer := false

# ---- PKR-cameramodi (implementatieplan §0.3 en §2.1)
signal camera_mode_changed(mode: String)
signal camera_beat(kind: String, seat: int)      # elke director-beat (ook voor HUD/inset)
signal peek_requested(seat: int)                 # klik op eigen holecards (of LOOK AT CARDS)
signal peek_started(seat: int)
signal peek_finished(seat: int)
const CAMERA_MODES := ["dynamic", "first_person", "overview", "orbit", "south", "west", "north", "east"]
var camera_mode := "dynamic"                     # standaard: automatische regie (PKR DYNAMIC)
var camera_director                              # CameraDirector (nieuw): actiegestuurde beats in dynamic
var peek_cam                                     # PeekCam (nieuw): SubViewport met close-up van de eigen kaarten
var orbit_yaw := SeatCam.ORBIT_REST_YAW          # rad, 0 = vanaf zuid
var orbit_pitch := SeatCam.ORBIT_REST_PITCH      # graden omlaag (8..65)
var orbit_dist := SeatCam.ORBIT_REST_DIST        # meter tot tafelcentrum (2,0..6,5)
var _orbit_drag := false
var _mode_from := Transform3D.IDENTITY           # camerastand bij het begin van een overgang
var _mode_t := 1.0                               # 0..1 overgangsvoortgang (cubic ease-in-out)
var _mode_secs := 0.6                            # duur van de huidige overgang (0,45-0,9 s)
var _mode_fov_from := 54.0
var _dyn_from := Transform3D.IDENTITY            # terugkeer uit een handmatige stand naar dynamic
var _dyn_t := 1.0
var _dyn_secs := 0.6
var pot_label: Label3D                           # bedraglabel bij de pot op tafel ($X ($X))

func spd() -> float:
	# ff_mult: na een eigen fold speelt de rest van de hand versneld af ("After I fold")
	return (ctrl.speed * ctrl.ff_mult if ctrl != null else 1.0) / Settings.anim_factor()

func _tween() -> Tween:
	var t := create_tween()
	t.set_speed_scale(spd())
	return t

## Tween die aan `node` vastzit: stopt vanzelf als het knooppunt verdwijnt (bv. kaarten bij een nieuwe hand).
func _tween_on(node: Node) -> Tween:
	var t := node.create_tween()
	t.set_speed_scale(spd())
	return t

# ------------------------------------------------------------------ opbouw

## Gekozen stage: in testmodus de CLI-stage (--stage), anders de onthouden keuze (Settings.last_stage).
## Een lege of onbekende id valt terug op het jacht.
static func chosen_stage() -> String:
	if Session.stage_from_cli:
		return Stages.resolve(Session.stage_id)
	if not Session.test_mode and Session.stage_id != "yacht":
		return Stages.resolve(Session.stage_id)
	return Stages.resolve(Settings.last_stage)

## De gekozen stage maken en aan de scene hangen (zelfde interface als yacht.gd).
func _make_stage() -> void:
	yacht = Stages.make(chosen_stage())
	yacht.name = "Stage"
	add_child(yacht)
	yacht.build()
	ship = yacht.ship
	if yacht.get("can_sway") == true:
		yacht.sway_on = Settings.ship_sway and not Session.no_sway

func setup(controller) -> void:
	ctrl = controller
	process_priority = 50     # na de personages: fiches in de hand volgen de hand van dit frame
	_make_stage()
	yacht.tod_rate = 0.0 if Session.freeze_time else Settings.time_rate()
	yacht.set_time(Session.time_override if Session.time_override >= 0.0 else Settings.start_time())
	CardArt.ensure(self)
	var tsz := Dims.table_size(ctrl.table.seats.size())
	A = tsz.x
	B = tsz.y
	BOARD_SCALE = SeatCam.board_scale(ctrl.table.seats.size())
	BOARD_Z = layout_values(A, B, BOARD_SCALE).board_z
	_build_table()
	_build_seats()
	_build_camera()
	Graphics.apply(Session.quality if Session.quality >= 0 else Settings.quality_index, yacht, get_viewport())
	camera_director = CameraDirector.new()
	camera_director.name = "CameraDirector"
	add_child(camera_director)
	camera_director.setup(self)
	peek_cam = PeekCam.new()
	peek_cam.name = "PeekCam"
	add_child(peek_cam)
	peek_cam.setup(self)
	cinema = Cinematic.new()
	cinema.name = "Cinematic"
	add_child(cinema)
	cinema.setup(self)
	cinema.state_changed.connect(func(on: bool):
		if not on:
			_landing(0.0, false))      # terug aan tafel: de inzetten liggen nu pas weer in beeld
	pot_stack = ChipStack.new(false)   # geen 3D-getal: de pot staat groot in de HUD
	pot_stack.pile = true
	pot_stack.position = POT_POS
	ship.add_child(pot_stack)
	ambience = Ambience.new()
	ambience.name = "Ambience"
	yacht.world.add_child(ambience)
	ambience.setup(yacht)
	plates = NamePlates.new()
	plates.name = "NamePlates"
	add_child(plates)
	plates.setup(self)
	own_body = OwnBody.new()
	own_body.name = "OwnBody"
	add_child(own_body)
	own_body.setup(self)
	win_chips = WinChips.new()
	add_child(win_chips)
	win_chips.setup(self)
	win_chips.first_payout.connect(_show_win_text)
	moment = AllinMoment.new()
	add_child(moment)
	moment.setup(self)
	reward = RewardMoment.new()
	add_child(reward)
	reward.setup(self)
	tension = Tension.new()
	add_child(tension)
	tension.setup(self)
	add_child(CardGuards.new(self))
	ctrl.hand_started.connect(_on_hand_started)
	ctrl.action_taken.connect(_on_action)
	voices = TableVoices.new()
	voices.name = "Voices"
	add_child(voices)
	voices.setup(self)
	ctrl.bets_swept.connect(_on_swept)
	ctrl.board_dealt.connect(_on_board)
	ctrl.turn_started.connect(_on_turn_started)
	ctrl.turn_ended.connect(_on_turn_ended)
	ctrl.showdown.connect(_on_showdown)
	ctrl.hand_finished.connect(_on_hand_finished)
	director = AvatarDirector.new()
	director.setup(self)
	for i in seats.size():
		var a = seats[i]["actor"]
		a.set_rest_gaze(ship.to_global(Vector3(0, TOP_Y + 0.05, 0.0)))
		var si := i
		a.gesture_event.connect(func(kind): _on_gesture_event(si, kind))
	ctrl.appearance_changed.connect(_on_appearance_changed)
	ctrl.mood_changed.connect(func(s, m): director.on_mood(s, m))
	ctrl.emote_played.connect(func(s, e, lv): director.on_emote(s, e, lv))
	runout = RunoutView.new()
	add_child(runout)
	runout.setup(self)
	for i in seats.size():
		_refresh_seat(i)
	_warm_up.call_deferred()

## Pipelines vooraf compileren tijdens de fade-in: wat anders pas midden in het spel voor het eerst getekend wordt
## (het eigen personage in het bovenaanzicht en de filmische shots, scherptediepte) kost dan geen hapering.
func _warm_up() -> void:
	if DisplayServer.get_name() == "headless" or not is_inside_tree() or seats.is_empty():
		return
	own_body.warm_up(true)
	cinema.warm_up(true)
	for i in 3:
		await get_tree().process_frame
	cinema.warm_up(false)
	own_body.warm_up(false)

## Decor voor het hoofdmenu: jacht, tafel, lege stoelen, een paar fiches en kaarten. Geen spel, geen personages.
func build_backdrop(quality: int) -> void:
	_make_stage()
	yacht.tod_rate = 0.0
	CardArt.ensure(self)
	_build_table()
	var cm := _chair_mats()
	var slot_thetas := seat_slot_thetas()
	for k in Dims.SEAT_SLOTS:
		var theta: float = slot_thetas[k]
		var place := _seat_place(theta)
		var root := Node3D.new()
		root.position = place[0] + Vector3(sin(place[1]), 0, cos(place[1])) * 0.12   # lege stoelen iets naar achteren
		root.rotation.y = place[1] + randf_range(-0.12, 0.12)
		ship.add_child(root)
		_build_chair(root, cm[0], cm[1])
		yacht.dressing.add_seat_side(root, k)
		if k < 6:      # fiches alleen op de eerste zes posities (menu-showcase)
			var st := ChipStack.new(false)
			st.position = _seat_spot(place[0], place[1], STACK_SPOT)
			st.rotation.y = place[1]
			ship.add_child(st)
			st.set_amount([1840, 965, 2310, 1200, 655, 3075][k])
	# lege dealerstoel achter de fichebak
	var dplace := _seat_place(DEALER_THETA)
	var droot := Node3D.new()
	droot.position = dplace[0]
	droot.rotation.y = dplace[1]
	ship.add_child(droot)
	DealerScript.build_chair(self, droot)
	# een pot en een open flop
	var pot := ChipStack.new(false)
	pot.pile = true
	pot.position = POT_POS
	ship.add_child(pot)
	pot.set_amount(1450)
	var flop := [51, 38, 25, 11]
	for k in flop.size():
		var c := CardNode.new()
		c.set_card(flop[k])
		c.position = Vector3((k - 2) * BOARD_STEP, TOP_Y + 0.002, BOARD_Z)
		c.scale = Vector3.ONE * BOARD_SCALE
		c.rotation.y = randf_range(-0.04, 0.04)
		ship.add_child(c)
	dealer_button = Node3D.new()
	_build_camera()
	ambience = Ambience.new()
	ambience.name = "Ambience"
	yacht.world.add_child(ambience)
	ambience.setup(yacht)
	Graphics.apply(quality, yacht, get_viewport())
	set_process(false)

func is_bot_seat(i: int) -> bool:
	if ctrl.get("is_network") == true:
		return i < ctrl.table.kinds.size() and ctrl.table.kinds[i] == "bot"
	return i != 0 or not ctrl.human_controlled

## Afstand van de stoel tot de middenlijn van de tafelrand, langs de kijkrichting van de stoel.
func _rim_distance(pos: Vector3, yaw: float) -> float:
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	var a := pow(f.x / A, 2.0) + pow(f.z / B, 2.0)
	var b := 2.0 * (pos.x * f.x / (A * A) + pos.z * f.z / (B * B))
	var c := pow(pos.x / A, 2.0) + pow(pos.z / B, 2.0) - 1.0
	var disc := b * b - 4.0 * a * c
	if disc < 0.0 or a <= 0.0:
		return 0.5
	return (-b - sqrt(disc)) / (2.0 * a)

## Afstanden tot de tafelrand langs -Z voor x = -0.6 .. 0.6 (stap 0.1) in de stoelruimte (voor de handen, per stoel).
func _rim_samples(pos: Vector3, yaw: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	for k in 13:
		out.append(_rim_distance(pos + right * (-0.6 + 0.1 * k), yaw))
	return out

const SEAT_RIM := Dims.SEAT_RIM   # afstand van het midden van de stoel tot de middellijn van de leren rand

## Plek op het vilt voor stoel (pos, yaw): `spot` = [x rechts van de speler, afstand voorbij de middellijn van de rand].
## Gemeten langs de kijkrichting van de stoel vanaf de echte rand, dus overal even ver van de rand.
func _seat_spot(pos: Vector3, yaw: float, spot: Array) -> Vector3:
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var p := pos + right * float(spot[0])
	p += fwd * (_rim_distance(p, yaw) + float(spot[1]))
	return Vector3(p.x, TOP_Y, p.z)

## Plaats en draaiing van stoel `theta`: iedereen even ver van de rand, gedraaid tussen het midden van de tafel en
## de loodlijn op de rand (zo zit niemand scheef voor de rand, en kijkt iedereen toch naar de pot).
## SEAT_TO_NORMAL: 0 = recht naar het midden, 1 = loodrecht op de rand. Op de smalle kanten scheelt dat ~33 graden;
## iets meer naar het midden gedraaid kijken de eindspelers naar de pot en de overkant, en zitten ze in de stoelcamera
## niet met de rug schuin naar de kijker toe.
const SEAT_TO_NORMAL := 0.6
func _seat_place(theta: float) -> Array:
	var out := _seat_pos(1.0, theta, 0.0).normalized()
	var edge := _seat_pos(1.0, theta, 0.0)
	var normal := Vector3(edge.x / (A * A), 0, edge.z / (B * B)).normalized()
	var yaw := lerp_angle(atan2(out.x, out.z), atan2(normal.x, normal.z), SEAT_TO_NORMAL)
	var pos := _seat_pos(1.30, theta, 0.0)
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	for k in 6:
		pos += fwd * (SEAT_RIM - _rim_distance(pos, yaw))
	return [pos, yaw]

func _on_appearance_changed(i: int) -> void:
	if i < 0 or i >= seats.size():
		return
	var d: Dictionary = seats[i]
	var look = ctrl.seat_appearance(i)
	if look.key() == d.get("look_key", ""):
		_refresh_staff()        # zelfde look, maar de stoel kan net bezet of leeg zijn geworden
		_refresh_seat(i)        # of de speler is weggevallen of terug ("(offline)" bij de naam)
		return
	var old: Node3D = d["actor"]
	var vis := old.visible
	var na := AvatarActor.new()
	na.name = "Actor"
	d["root"].add_child(na)
	na.setup(builder.build(look), true, 2000 + i * 17)
	na.set_reach(_rim_distance(d["root"].position, d["yaw"]))
	na.set_rim(_rim_samples(d["root"].position, d["yaw"]))
	na.set_rest_gaze(ship.to_global(Vector3(0, TOP_Y + 0.05, 0.0)))
	na.gesture_event.connect(func(kind): _on_gesture_event(i, kind))
	na.visible = vis
	d["avatar"] = na
	if "stack_cols" in old and "stack_cols" in na:
		na.stack_cols = old.stack_cols
	d["actor"] = na
	na.reach_max = SeatCam.reach_max(seats.size(), i)
	d["look_key"] = look.key()
	old.queue_free()
	if own_body != null:
		own_body.refresh()      # meteen: geen beeld met het hele lichaam voor de eigen ogen
	_refresh_staff()

## Dealer en loungegasten opnieuw kiezen als een van hen nu ook aan tafel zit.
func _refresh_staff() -> void:
	if dealer != null:
		dealer.rebuild(_seat_models())
	_refresh_guests()

func _mat(col: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	return Mats.std(col, rough, metal)

func _add_mesh(mesh: Mesh, mat: Material, pos := Vector3.ZERO, scl := Vector3.ONE, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	(parent if parent != null else ship).add_child(mi)
	return mi

func _cyl(radius: float, height: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = 64
	c.rings = 1
	return c

func _build_table() -> void:
	_layout_dealer_area()
	# PKR-stijl (eigen materialen, geen PKR-assets): donker gelakt hout met zilveren biezen, dikke donkere houten
	# rail (geen leer), teeal vilt #2F8080, groene kussens op warme houten tuinstoelframes. De kleuren zijn sRGB
	# (schader-uniforms zijn source_color); de vorige bijna-zwarte waarden werden onder het blauwe hemellicht blauw.
	var wood := Mats.wood(Color(0.20, 0.12, 0.07), Color(0.36, 0.22, 0.125), 0, 50.0, 2.5)
	(wood as ShaderMaterial).set_shader_parameter("clearcoat_amount", 0.05)
	(wood as ShaderMaterial).set_shader_parameter("roughness_base", 0.62)
	var wood_v := Mats.wood(Color(0.19, 0.115, 0.065), Color(0.34, 0.21, 0.12), 1, 45.0, 3.0)
	(wood_v as ShaderMaterial).set_shader_parameter("clearcoat_amount", 0.04)
	(wood_v as ShaderMaterial).set_shader_parameter("roughness_base", 0.64)
	var rail_wood := Mats.wood(Color(0.105, 0.065, 0.042), Color(0.21, 0.13, 0.08), 0, 55.0, 2.2)
	(rail_wood as ShaderMaterial).set_shader_parameter("clearcoat_amount", 0.0)
	(rail_wood as ShaderMaterial).set_shader_parameter("roughness_base", 0.74)
	var silver: Material = Mats.std(Color(0.72, 0.74, 0.76), 0.24, 0.92)         # zilveren biezen
	var brass: Material = silver
	var felt := Mats.felt(Color(0.065, 0.34, 0.335))                               # teeal vilt (~#2F8080, niet uitgebeten)
	var R := Dims.RAIL_R
	var rail_bottom := Dims.RAIL_Y - Dims.RAIL_FLAT * R
	# houten zijkant (gelakt) onder de rand: 7 cm hoog, iets binnen de rand (knieruimte eronder)
	var apron_y := rail_bottom - 0.03
	_add_mesh(_cyl(1.0, 0.075), wood, Vector3(0, apron_y, 0), Vector3(A + R * 0.55, 1, B + R * 0.55))
	# sierlijke voet (profiel voor 0,82 m hoog, geschaald naar de echte tafelhoogte)
	var ped := PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(0.62, 0.0), Vector2(0.62, 0.015), Vector2(0.58, 0.05), Vector2(0.58, 0.05), Vector2(0.30, 0.10),
		Vector2(0.30, 0.10), Vector2(0.22, 0.22), Vector2(0.22, 0.22), Vector2(0.19, 0.5), Vector2(0.19, 0.5), Vector2(0.25, 0.7),
		Vector2(0.25, 0.7), Vector2(0.45, 0.78), Vector2(0.45, 0.78), Vector2(0.45, 0.82), Vector2(0.0, 0.82)])
	var ph := apron_y / 0.82
	var pw := 0.62
	_add_mesh(MeshUtil.lathe(ped, 64), wood_v, Vector3(0, 0.0, 0), Vector3(pw, ph, pw))
	_add_mesh(MeshUtil.lathe(PackedVector2Array([Vector2(0.2, 0.0), Vector2(0.2, 0.0), Vector2(0.235, 0.0), Vector2(0.235, 0.04), Vector2(0.2, 0.04)]), 48), silver, Vector3(0, 0.34 * ph, 0), Vector3(pw, ph, pw))
	_add_mesh(_cyl(1.0, 0.012), silver, Vector3(0, 0.007, 0), Vector3(0.64 * pw, 1, 0.64 * pw))
	# vilt
	_add_mesh(_cyl(1.0, 0.03), felt, Vector3(0, TOP_Y - 0.015, 0), Vector3(A - R * 0.6, 1, B - R * 0.6))
	# dikke donkere rand met zilveren biezen (binnen en buiten) en een houten buitenband
	_add_mesh(MeshUtil.oval_tube(A, B, R, Dims.RAIL_Y, 200, 20, 4.2, Dims.RAIL_FLAT), rail_wood)
	_add_mesh(MeshUtil.oval_tube(A, B, R + 0.012, Dims.RAIL_Y - 0.004, 200, 12, 4.2, Dims.RAIL_FLAT * 0.72), wood)
	_add_mesh(MeshUtil.oval_tube(A - R, B - R, 0.006, TOP_Y + 0.002, 200, 8), silver)
	_add_mesh(MeshUtil.oval_tube(A + R * 0.95, B + R * 0.95, 0.006, rail_bottom + 0.012, 200, 8), silver)
	# gouden wedlijn op het vilt (~20 cm binnen de rand)
	var line := _mat(Color(0.78, 0.66, 0.34), 0.4, 0.8)
	line.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_mesh(MeshUtil.oval_tube(A - 0.23, B - 0.20, 0.002, TOP_Y + 0.001, 160, 5), line)
	# logo als ingeweven goudopdruk in het vilt (huisstijl, zie tools/brand), in de vrije strook tussen de bordkaarten
	# en de wedlijn. Het bord heeft een eigen rustige strook (BOARD_MARGIN): het logo raakt de flop nooit en is iets
	# kleiner en donkerder, zodat de kaartsymbolen voorrang houden (review VT-036).
	if ResourceLoader.exists(FELT_PRINT):
		var print_tex: Texture2D = load(FELT_PRINT)
		var lay := layout_values(A, B, BOARD_SCALE)
		var top_z: float = lay.logo_top
		var bot_z: float = lay.logo_bot
		var avail: float = lay.logo_avail
		var aspect := float(print_tex.get_height()) / float(print_tex.get_width())
		var half_d := minf(0.106 * aspect, avail * 0.5)
		var half_w := half_d / aspect
		var cz := (top_z + bot_z) * 0.5
		felt.set_shader_parameter("print_tex", print_tex)
		felt.set_shader_parameter("print_rect", Vector4(0.0, cz, half_w, half_d))
		felt.set_shader_parameter("print_strength", 0.72)
		felt.set_shader_parameter("has_print", true)
	# schoen/kaartenstapel in het midden (rechts van de pot), muck links; geen fichebak van een dealer meer
	var deck := _add_mesh(MeshUtil.rounded_box(Vector3(Dims.CARD_SIZE.x + 0.012, 0.024, Dims.CARD_SIZE.y + 0.012), 0.004, 2), _mat(Color(0.075, 0.075, 0.085), 0.35, 0.55), Vector3(DECK_POS.x, TOP_Y + 0.012, DECK_POS.z))
	deck.rotation.y = PI - 0.20
	deck.name = "Deck"
	var deck_inner := _add_mesh(MeshUtil.rounded_box(Vector3(Dims.CARD_SIZE.x - 0.001, 0.016, Dims.CARD_SIZE.y - 0.001), 0.003, 2), _mat(Color(0.86, 0.83, 0.76), 0.7), Vector3(0, 0.004, 0), Vector3.ONE, deck)
	deck_inner.name = "DeckCards"
	var top_card := CardNode.new()
	top_card.set_card(-1)
	top_card.set_open(false)
	top_card.table_shadow = false
	top_card.position = Vector3(0, 0.0135, 0)
	deck.add_child(top_card)
	deck_node = deck
	# PKR: geen donkere bord-/potplaten; het teeal vilt is één rustig vlak met het huisfeltlogo en de bordkaarten
	# bedraglabel bij de pot op tafel: $X ($Y) zoals PKR ($X = wat er nu in de pot ligt, $Y = totaal van de straat)
	pot_label = Label3D.new()
	pot_label.font = Mats.ui(600)
	pot_label.font_size = 44
	pot_label.pixel_size = 0.00070
	pot_label.outline_size = 16
	pot_label.outline_modulate = Color(0.01, 0.06, 0.06, 0.9)
	pot_label.modulate = Color(0.96, 0.96, 0.92)
	pot_label.position = POT_POS + Vector3(0.0, 0.13, 0.0)
	pot_label.rotation_degrees = Vector3(-58, 0, 0)
	pot_label.visible = false
	ship.add_child(pot_label)

## Vlakke, matte strook/onderlegger op het vilt met een dunne messing rand (bordstrook, potmat, fichebakmat).
func _flat_mat(name: String, w: float, d: float, at: Vector3, fill: Color, trim: Color) -> void:
	# review C78 + R2-046: vlakke pad met echte rechte normaal (MeshUtil.flat_pad) en een aparte ring-rand
	# (MeshUtil.flat_frame) die er exact naast ligt in plaats van eronder. Twee overlappende vlakken 0,2 mm uit elkaar
	# gaven op afstand z-fighting: hele fan-driehoeken van de vulling wonnen of verloren, dat waren de zwarte wiggen.
	# Beide liggen nu 0,9 mm boven het vilt (kaarten op 2 mm), zodat ook de bordkaarten er ruim boven liggen.
	var tm := _mat(trim, 0.42, 0.65)
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var fm := _mat(fill, 0.96, 0.0)
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var y := TOP_Y + 0.0003
	var a := _add_mesh(MeshUtil.flat_frame(Vector3(w + 0.014, 0.0012, d + 0.014), 0.007, 0.012, 3, 0.010), tm, Vector3(at.x, y, at.z))
	a.name = name + "Trim"
	a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var b := _add_mesh(MeshUtil.flat_pad(Vector3(w, 0.0012, d), 0.010, 3), fm, Vector3(at.x, y, at.z))
	b.name = name
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Plekken bij de dealer, naar de tafelmaat: fichebak net binnen de rand, pak kaarten links en muck rechts ervan
## (gezien vanuit de dealer), de pot op een eigen mat daarvoor en dan het bord. Pak en muck staan verder opzij, zodat
## de pot (en zijn mat) een eigen rustige plek houdt tussen bord en bak (review VT-034/035).
func _layout_dealer_area() -> void:
	var lay := layout_values(A, B, BOARD_SCALE)
	# PKR-stand: geen dealer achter de tafel. De pot staat in het midden op zijn mat; de schoen (deck) links
	# daarvan en de muck rechts, op dezelfde hoogte (de maten in layout_values blijven voor de tests bestaan).
	POT_POS = Vector3(0.0, TOP_Y, lay.pot_z)
	DECK_POS = Vector3(0.33, TOP_Y + 0.012, lay.pot_z - 0.01)
	MUCK_POS = Vector3(-0.33, TOP_Y + 0.002, lay.pot_z - 0.01)

## Maten van bord, bordstrook, potmat en de vrije logo-strook voor een tafel (A, B) en bordschaal. Eén bron voor
## _layout_dealer_area, _build_table en de tests (zodat de bordkaarten nooit het logo raken, review VT-029/036).
static func layout_values(a: float, b: float, scale: float) -> Dictionary:
	var half := Dims.CARD_SIZE.y * 0.5 * scale
	var bz := BOARD_FRONT - half
	var front := bz + half
	var back := bz - half
	var board_back := back - BOARD_MARGIN
	var edge := -b + Dims.RAIL_R
	var pz := maxf(edge + 0.255, board_back - 0.105)
	var pot_z := minf(pz, board_back - 0.115)
	var logo_top := front + BOARD_MARGIN + LOGO_GAP
	var logo_bot := b - 0.25 - 0.016
	return {"board_z": bz, "front": front, "back": back, "board_back": board_back, "pot_z": pot_z,
		"tray_z": edge + 0.012 + TRAY_SIZE.y * 0.5, "deck_z": edge + 0.20, "muck_z": edge + 0.19,
		"logo_top": logo_top, "logo_bot": logo_bot, "logo_avail": maxf(logo_bot - logo_top, 0.02)}

## Fichebak van de dealer: verzonken houten bak met messing rand vlak voor de dealer, met rijen liggende fiches per
## waarde (de bovenste helft steekt boven het vilt uit, de rest zit in de tafel).
func _build_tray(wood: Material, brass: Material) -> void:
	var w := TRAY_SIZE.x
	var d := TRAY_SIZE.y
	# rustige eigen onderlegger: de bak leest als één donker blok, los van de pot (review VT-034)
	_flat_mat("TrayMat", w + 0.036, d + 0.032, TRAY_POS, Color(0.022, 0.105, 0.070), Color(0.40, 0.30, 0.12))
	var tray := Node3D.new()
	tray.name = "ChipTray"
	tray.position = TRAY_POS
	ship.add_child(tray)
	var rim_h := 0.011
	# bodem (donker vilt in de vakken) en rand
	_add_mesh(MeshUtil.rounded_box(Vector3(w - 0.01, 0.003, d - 0.01), 0.002, 1), _mat(Color(0.02, 0.05, 0.035), 0.95), Vector3(0, 0.0015, 0), Vector3.ONE, tray)
	for sz in [-1.0, 1.0]:
		_add_mesh(MeshUtil.rounded_box(Vector3(w + 0.012, rim_h, 0.012), 0.004, 2), wood, Vector3(0, rim_h * 0.5, sz * (d * 0.5 + 0.003)), Vector3.ONE, tray)
	for sx in [-1.0, 1.0]:
		_add_mesh(MeshUtil.rounded_box(Vector3(0.012, rim_h, d + 0.012), 0.004, 2), wood, Vector3(sx * (w * 0.5 + 0.003), rim_h * 0.5, 0), Vector3.ONE, tray)
	for sz2 in [-1.0, 1.0]:      # messing strip op de lange randen
		_add_mesh(MeshUtil.rounded_box(Vector3(w + 0.014, 0.003, 0.006), 0.0012, 1), brass, Vector3(0, rim_h + 0.001, sz2 * (d * 0.5 + 0.003)), Vector3.ONE, tray)
	# rijen liggende fiches (as langs de diepte), per waarde een rij, van klein naar groot
	ChipStack._ensure()
	var denoms := [1, 5, 25, 100, 500, 1000, 5000, 25000]
	var cols := denoms.size()
	var pitch := (w - 0.016) / cols
	var count := int((d - 0.012) / ChipStack.CHIP_H)
	for k in cols:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = ChipStack._mesh
		var n := count - (k * 7) % 9          # niet elke rij even vol
		mm.instance_count = n
		var x := -w * 0.5 + 0.008 + pitch * (k + 0.5)
		for j in n:
			var b := Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.UP, randf() * TAU)
			mm.set_instance_transform(j, Transform3D(b, Vector3(x, 0.003, -d * 0.5 + 0.006 + ChipStack.CHIP_H * (j + 0.5))))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = ChipStack._mats[denoms[k]]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tray.add_child(mi)
		# coupure op de rand van de bak: een subtiele legende op tafel (review VT-041)
		var lab := Label3D.new()
		lab.text = _denom_text(denoms[k])
		lab.font = Mats.serif_bold()
		lab.font_size = 40
		lab.pixel_size = 0.00058
		lab.outline_size = 12
		lab.outline_modulate = Color(0.02, 0.02, 0.02, 0.9)
		lab.modulate = (ChipStack.COLORS[denoms[k]] as Color).lerp(Color(0.98, 0.95, 0.86), 0.72)
		lab.position = Vector3(x, rim_h + 0.003, d * 0.5 + 0.006)
		lab.rotation_degrees = Vector3(-42, 0, 0)
		lab.no_depth_test = false
		tray.add_child(lab)

## Korte coupuretekst voor de legende op de fichebak en het bedraglabel.
static func _denom_text(d: int) -> String:
	if d >= 1000:
		return "%dK" % (d / 1000)
	return str(d)

func _seat_pos(f: float, theta: float, y := TOP_Y) -> Vector3:
	return Vector3(A * f * sin(theta), y, B * f * cos(theta))

const CHAIR_LIFT := Dims.SEAT_TOP - 0.5    # zitting op 0,48 m (echte stoelhoogte bij een rand van 0,79 m)

## Stoel: gestoffeerde zitting en rug (leer met naden), messing voet. Armleuningen lager dan de onderkant van de
## tafelrand, zodat de stoel onder de rand kan staan (speler zit dicht aan tafel).
func _build_chair(root: Node3D, chair_mat: Material, post_mat: Material) -> void:
	var up := Vector3(0, CHAIR_LIFT, 0)
	# groen kussen op een houten frame (PKR): zitting, rugleuning en armsteunen groen gestoffeerd, poten en
	# rugframe donker hout
	_add_mesh(MeshUtil.rounded_box(Vector3(0.54, 0.11, 0.52), 0.04, 5), chair_mat, Vector3(0, 0.445, 0.1) + up, Vector3.ONE, root)
	var back := _add_mesh(MeshUtil.rounded_box(Vector3(0.52, 0.56, 0.10), 0.05, 5), chair_mat, Vector3(0, 0.80, 0.36) + up, Vector3.ONE, root)
	back.rotation_degrees.x = 8.0
	var frame_back := _add_mesh(MeshUtil.rounded_box(Vector3(0.56, 0.60, 0.035), 0.014, 3), post_mat, Vector3(0, 0.80, 0.405) + up, Vector3.ONE, root)
	frame_back.rotation_degrees.x = 8.0
	for sx in [-1.0, 1.0]:
		_add_mesh(_cyl(0.022, 0.42 + CHAIR_LIFT), post_mat, Vector3(sx * 0.24, 0.21 + CHAIR_LIFT * 0.5, 0.36), Vector3.ONE, root)
		_add_mesh(_cyl(0.022, 0.42 + CHAIR_LIFT), post_mat, Vector3(sx * 0.24, 0.21 + CHAIR_LIFT * 0.5, -0.10), Vector3.ONE, root)
		_add_mesh(MeshUtil.rounded_box(Vector3(0.06, 0.045, 0.40), 0.02, 3), chair_mat, Vector3(sx * 0.29, 0.64, 0.15) + up, Vector3.ONE, root)
		_add_mesh(MeshUtil.rounded_box(Vector3(0.035, 0.035, 0.40), 0.012, 2), post_mat, Vector3(sx * 0.30, 0.60, 0.15) + up, Vector3.ONE, root)
	_add_mesh(MeshUtil.rounded_box(Vector3(0.52, 0.035, 0.035), 0.012, 2), post_mat, Vector3(0, 0.36 + CHAIR_LIFT, 0.36), Vector3.ONE, root)
	_add_mesh(MeshUtil.rounded_box(Vector3(0.52, 0.035, 0.035), 0.012, 2), post_mat, Vector3(0, 0.36 + CHAIR_LIFT, -0.12), Vector3.ONE, root)

func _chair_mats() -> Array:
	# groene kussens (PKR) op een warm houten tuinstoelframe. Mattige stof/leer-StandardMaterial i.p.v. de glanzende
	# leather-shader: diens clearcoat/specular reflecteerde het felle blauwe hemelbeeld op de horizontale kussen-
	# vlakken, waardoor de groene kussens blauw weglazen. De kleuren zijn sRGB en blijven zo onder de terraszon groen.
	var chair_mat := Mats.std(Color(0.085, 0.36, 0.20), 0.78, 0.0)
	chair_mat.metallic_specular = 0.18
	chair_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var frame_mat := Mats.wood(Color(0.36, 0.23, 0.13), Color(0.60, 0.40, 0.23), 0, 50.0, 2.5)
	(frame_mat as ShaderMaterial).set_shader_parameter("clearcoat_amount", 0.0)
	(frame_mat as ShaderMaterial).set_shader_parameter("roughness_base", 0.70)
	return [chair_mat, frame_mat]

## Personage voor stoel i: Rocketbox, een gezicht uit de character creator, of (proef, --metahuman-seat) een MetaHuman als die assets er zijn.
func _build_avatar(i: int, look) -> Node3D:
	if i == Session.metahuman_seat:
		var id: String = Session.metahuman_id if Session.metahuman_id != "" else MetaHumanCatalog.first_available()
		if id != "" and MetaHumanCatalog.available(id):
			var mh: Node3D = MetaHumanBuilder.new().build_for_table(look, id, Session.metahuman_body)
			if mh != null:
				return mh
		push_warning("MetaHuman voor stoel %d niet beschikbaar (assets ontbreken), Rocketbox gebruikt" % i)
	if i >= 1 and i <= Session.creator_bots and look.model >= 0:
		look = look.duplicate_app()
		var rng := RandomNumberGenerator.new()
		rng.seed = 100 + i
		while look.face.is_empty() or CreatorCatalog.frame_of(look.face) != look.frame:
			look.face = CreatorCatalog.random_face(rng)
	return builder.build(look)

func _build_seats() -> void:
	builder = AvatarBuilder.new()
	var n: int = ctrl.table.seats.size()
	# review R2-045: kapsels en huid van alle stoelen vooraf laden, vóór de eerste camerarit (aankomst)
	var pre: Array = []
	for pi in n:
		pre.append(ctrl.seat_appearance(pi).model)
	RbBuilder.prewarm(pre)
	var thetas := seat_thetas(n)
	var cm := _chair_mats()
	var chair_mat: Material = cm[0]
	var post_mat: Material = cm[1]
	for i in n:
		var theta: float = thetas[i]
		var out := _seat_pos(1.0, theta, 0.0).normalized()
		var place := _seat_place(theta)
		var yaw: float = place[1]
		var right := Vector3(out.z, 0, -out.x)
		var d := {}
		d["theta"] = theta
		d["yaw"] = yaw
		d["right"] = right
		var p0: Vector3 = place[0]
		d["card_pos"] = [_seat_spot(p0, yaw, [-CARD_SPOT[0], CARD_SPOT[1]]), _seat_spot(p0, yaw, CARD_SPOT)]
		d["stack_pos"] = _seat_spot(p0, yaw, (OWN_STACK_SPOT if n <= 3 else OWN_STACK_WIDE) if i == 0 else STACK_SPOT)
		d["bet_pos"] = _seat_spot(p0, yaw, BET_SPOT)
		d["button_pos"] = _seat_spot(p0, yaw, BUTTON_SPOT)
		var root := Node3D.new()
		root.position = place[0]
		root.rotation.y = yaw
		ship.add_child(root)
		d["root"] = root
		_build_chair(root, chair_mat, post_mat)
		yacht.dressing.add_seat_side(root, i)
		# speler: personage (AvatarBuilder) met eigen leven (AvatarActor)
		var actor := AvatarActor.new()
		actor.name = "Actor"
		root.add_child(actor)
		var look = ctrl.seat_appearance(i)
		actor.setup(_build_avatar(i, look), true, 1000 + i * 17)
		actor.hold_arrival_rest(true)      # review C81: bij aankomst rusten de handen op de rand, niet in kaarthouding boven een lege tafel
		actor.set_reach(_rim_distance(root.position, yaw))
		actor.set_rim(_rim_samples(root.position, yaw))
		d["avatar"] = actor
		d["actor"] = actor
		actor.reach_max = SeatCam.reach_max(ctrl.table.seats.size(), i)
		d["look_key"] = look.key()
		# fiches
		var st := ChipStack.new(false)
		st.position = d["stack_pos"]
		st.rotation.y = yaw
		ship.add_child(st)
		st.flip = i != 0          # hoge fiches vooraan, zichtbaar voor de andere spelers
		d["stack"] = st
		var bt := ChipStack.new(true)
		bt.position = d["bet_pos"]
		bt.rotation.y = yaw
		ship.add_child(bt)
		d["bet"] = bt
		d["cards"] = []
		d["action"] = ""
		d["folded"] = false
		seats.append(d)
	# Altijd 8 fysieke stoelen rond de tafel (PKR): de onbezette posities van de 8 krijgen dezelfde stoelmesh en
	# materialen, maar geen personage, naamplaatje of fiches. De bezette stoelen staan exact op Dims.slot_indices;
	# de overige posities komen uit dezelfde 8 slotthetas (geen verschuiving van bestaande stoelen).
	var slot_thetas := seat_slot_thetas()
	var used_slots: Array = Dims.slot_indices(n)
	for k in Dims.SEAT_SLOTS:
		if used_slots.has(k):
			continue
		var theta: float = slot_thetas[k]
		var place := _seat_place(theta)
		var eroot := Node3D.new()
		eroot.name = "EmptySeat%d" % k
		eroot.position = place[0]
		eroot.rotation.y = place[1]
		ship.add_child(eroot)
		_build_chair(eroot, chair_mat, post_mat)
		empty_chairs.append({"slot": k, "theta": theta, "root": eroot, "yaw": place[1]})
	# review R2-043: welke kanten hebben een buur? Daar blijft het reikgebied van de hand binnen de eigen zone.
	for i in seats.size():
		var l_nb := false
		var r_nb := false
		for j in seats.size():
			if i == j:
				continue
			var rel: Vector3 = (seats[i]["root"] as Node3D).transform.affine_inverse() * (seats[j]["root"] as Node3D).position
			if absf(rel.x) < 0.12:
				continue
			if rel.x < 0.0:
				l_nb = true
			else:
				r_nb = true
		(seats[i]["actor"] as Node).call("set_neighbor_sides", l_nb, r_nb)
	_spread_bet_spots()
	# dealer button
	dealer_button = Node3D.new()
	var puck := MeshInstance3D.new()
	puck.mesh = MeshUtil.lathe(PackedVector2Array([Vector2(0.0, -0.004), Vector2(0.025, -0.004), Vector2(0.025, 0.002), Vector2(0.022, 0.004), Vector2(0, 0.004)]), 32)
	puck.material_override = _mat(Color(0.95, 0.93, 0.85), 0.3)
	dealer_button.add_child(puck)
	var dl := Label3D.new()
	dl.text = "D"
	dl.font = Mats.serif_bold()
	dl.font_size = 64
	dl.pixel_size = 0.00055
	dl.modulate = Color(0.1, 0.05, 0.05)
	dl.outline_size = 0
	dl.rotation_degrees = Vector3(-90, 0, 0)
	dl.position = Vector3(0, 0.0052, 0)
	dealer_button.add_child(dl)
	dealer_button.position = seats[0]["button_pos"] + Vector3(0, 0.004, 0)
	dealer_button.visible = false
	ship.add_child(dealer_button)
	# de dealer: bestaat in code en tests, maar in de PKR-stand is er geen dealer-personage aan tafel:
	# zijn stoel en personage zijn verborgen (kaarten komen uit de schoen in het midden).
	var dplace := _seat_place(DEALER_THETA)
	dealer = DealerScript.new()
	add_child(dealer)
	dealer.setup(self, dplace[0], dplace[1], _seat_models())
	if dealer.root != null:
		dealer.root.visible = show_dealer
	_place_side_tables()
	_build_guests()

## In de smalle bocht ligt de inzet van de een bijna tegen de stapel van de buur: daar schuift de inzetplek er vandaan,
## zodat de hand bij het inzetten niet door andermans fiches gaat.
const BET_CLEAR := 0.27
const BET_APART := 0.17           # twee inzetten van buren liggen minstens zo ver (m) van elkaar
## De eigen inzet ligt altijd rechts naast het bord (schip-ruimte, x en z): recht voor de eigen stoel stond een hoge
## stapel in de stoelcamera voor de bordkaarten en achter het kaartpaneel.
const OWN_BET_SPOT := Vector2(0.47, 0.30)
const OWN_BET_OUT := 0.25         # bij meer spelers zijn de bordkaarten groter (SeatCam.board_scale): dan zoveel (m) verder naar rechts per hele schaal
func _spread_bet_spots() -> void:
	if not seats.is_empty():
		# review C70: in het bovenaanzicht groeien de bordkaarten (BOARD_OV_SCALE); de eigen inzet schuift even ver
		# mee naar rechts, zodat hij ook bij 5 bordkaarten en een zo groot mogelijke inzet niet voor het bord valt.
		var ov_shift := 0.1755 * BOARD_SCALE * (BOARD_OV_SCALE - 1.3) if overview else 0.0
		seats[0]["bet_pos"] = Vector3(OWN_BET_SPOT.x + OWN_BET_OUT * maxf(0.0, BOARD_SCALE - 1.45) + ov_shift, TOP_Y, OWN_BET_SPOT.y)
	for d in seats:
		for o in seats:
			if o == d:
				continue
			for near in [o["stack_pos"], o["button_pos"]]:
				var away: Vector3 = d["bet_pos"] - (near as Vector3)
				away.y = 0.0
				var need: float = BET_CLEAR if near == o["stack_pos"] else 0.17
				if away.length() < need and away.length() > 0.01:
					d["bet_pos"] += away.normalized() * (need - away.length())
	# daarna de inzetten onderling: buren schuiven elk de helft op, de eigen plek ligt vast
	for k in 6:
		for i in range(1, seats.size()):
			for j in i:
				var gap: Vector3 = seats[i]["bet_pos"] - seats[j]["bet_pos"]
				var short := BET_APART - gap.length()
				if short > 0.0 and gap.length() > 0.01:
					seats[i]["bet_pos"] += gap.normalized() * short * (0.5 if j > 0 else 1.0)
					if j > 0:
						seats[j]["bet_pos"] -= gap.normalized() * short * 0.5
	for d in seats:
		d["bet"].position = d["bet_pos"]

## Bijzettafeltjes (yacht_dressing.add_seat_side, rechts van elke stoel) tussen de stoelen en iets naar achteren, zodat
## ze ook bij dicht op elkaar zittende spelers niet tegen de buurstoel staan. Het tafeltje van de speler naast de
## dealer (rechts van hem ligt de dealer, stoel i-1) gaat schuin achter zijn eigen stoel: geen drankje naast de dealer.
func _place_side_tables() -> void:
	var n := seats.size()
	if n < 2:
		return
	var slots: Array = Dims.slot_indices(n)
	for i in n:
		var root: Node3D = seats[i]["root"]
		var side := root.get_node_or_null("SeatSide") as Node3D
		if side == null:
			continue
		# Lege fysieke stoel rechts van deze speler: het tafeltje tussen de bezette stoelen zou dan in de lege
		# stoel staan. Zet het schuin achter de eigen stoel (zoals naast de dealer), buiten de lege stoel.
		var rslot: int = (int(slots[i]) - 1 + Dims.SEAT_SLOTS) % Dims.SEAT_SLOTS
		if not slots.has(rslot):
			side.position = Vector3(0.42, 0.0, 0.44)
			continue
		var th: float = seats[i]["theta"]
		var j := (i - 1 + n) % n          # rechterbuur: stoel i-1 (de stoelindex loopt naar links)
		var th_j: float = seats[j]["theta"] + (TAU if j == 0 else 0.0)
		if th < DEALER_THETA and th_j > DEALER_THETA:
			side.position = Vector3(0.42, 0.0, 0.44)
			continue
		var pa: Vector3 = root.position
		var pb: Vector3 = seats[j]["root"].position
		var mid := (pa + pb) * 0.5
		# review C64: het bijzettafeltje hoort buiten de leren rand (het tussenpunt van twee stoelen ligt anders
		# binnen de tafel, waardoor het glas op de rail/onder de arm terechtkwam). Zet het in de ellipsmaat op
		# 1,20 x de buitenrand: net buiten de tafel en tussen de stoelen, buiten het armbereik over de rand.
		var q := Vector2(mid.x / (A + Dims.RAIL_R), mid.z / (B + Dims.RAIL_R))
		var ql := maxf(q.length(), 0.001)
		if ql < 1.20:
			var k := 1.20 / ql
			mid = Vector3(mid.x * k, 0.0, mid.z * k)
		else:
			mid = Vector3(mid.x, 0.0, mid.z)
		side.position = root.transform.affine_inverse() * Vector3(mid.x, 0.0, mid.z)

## Modellen (Rocketbox-index) die nu aan tafel zitten. Lege stoelen (LAN) tellen niet: hun invulpersonage hangt af van de
## weergave-index en verschilt dus per speler, en de dealer moet bij iedereen dezelfde zijn.
func _seat_models() -> Dictionary:
	return models_at(ctrl, seats.size())

static func models_at(controller, count: int) -> Dictionary:
	var used := {}
	var kinds: Array = controller.table.kinds if controller.get("is_network") == true else []
	for i in count:
		if i < kinds.size() and kinds[i] == "empty":
			continue
		used[int(controller.seat_appearance(i).model)] = true
	return used

# ------------------------------------------------------------------ sfeer: gasten in de lounge

var guests: Array = []

## Twee gasten op de loungebank aan stuurboord die naar het spel kijken (personages die niet aan tafel zitten,
## met hun eigen zit-idles en de handen op schoot). Alleen bij kwaliteit Middel en hoger.
func _build_guests() -> void:
	if Session.no_guests or Graphics.current < 1:
		return
	# plekken op de bank (scheepsruimte): naar de tafel gedraaid, iets naar elkaar toe
	var spots := [[Vector3(YachtDressing.DECK_X - 0.55, 0.0, -2.66), 78.0, "f"], [Vector3(YachtDressing.DECK_X - 0.55, 0.0, -1.98), 98.0, "m"]]
	for k in spots.size():
		var root := Node3D.new()
		root.name = "Guest%d" % k
		root.position = spots[k][0]
		root.rotation_degrees.y = spots[k][1]
		ship.add_child(root)
		guests.append({"root": root, "frame": spots[k][2], "model": -1, "actor": null})
	_refresh_guests()

## Kiest voor elke gast een personage dat niet aan tafel zit (opnieuw na elke wissel van uiterlijk aan tafel).
func _refresh_guests() -> void:
	if guests.is_empty():
		return
	var used := _seat_models()
	if dealer != null:
		used[dealer.model] = true
	for g in guests:
		if g["model"] >= 0 and not used.has(g["model"]):
			used[g["model"]] = true
	for k in guests.size():
		var g: Dictionary = guests[k]
		if g["model"] >= 0 and g["actor"] != null and not _guest_clash(k):
			continue
		var pick := -1
		for m in RocketboxCatalog.count():
			if not used.has(m) and not RocketboxCatalog.is_dealer_only(m) and RocketboxCatalog.entry(m)["frame"] == g["frame"] and AvatarAppearance.preset_for_model(m) != null:
				pick = m
				break
		if pick < 0:
			if g["actor"] != null:
				g["actor"].queue_free()
				g["actor"] = null
			g["model"] = -1
			continue
		used[pick] = true
		if g["actor"] != null:
			g["actor"].queue_free()
		var a := AvatarActor.new()
		a.name = "Actor"
		g["root"].add_child(a)
		a.setup(builder.build(AvatarAppearance.preset_for_model(pick)), true, 3000 + k * 31)
		a.rest_kind = "lap"
		a._rest_next = 1.0e9
		g["actor"] = a
		g["model"] = pick

func _guest_clash(k: int) -> bool:
	return (dealer != null and dealer.model == guests[k]["model"]) or _seat_models().has(guests[k]["model"])

func _sphere(r: float, yscale: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0 * yscale
	s.radial_segments = 32
	s.rings = 16
	return s

func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 16
	c.rings = 6
	return c

# ------------------------------------------------------------------ camera's

func _build_camera() -> void:
	# stoelcamera volgt de tafelmaat: ogen boven de eigen stoel, blik over het bord naar de overkant
	var seat_z := B + SEAT_RIM
	SEAT_CAM_POS = Vector3(0.0, SEAT_CAM_EYE_Y, seat_z + SEAT_CAM_BACK)
	# Bij een oneven aantal tegenstanders zit er één meer aan de ene kant van de dealer: schuif de camera eenmalig
	# iets die kant op, zodat de groep gebalanceerd in beeld staat en de buitenste speler niet tegen de rand hangt.
	var cx := 0.0
	if seats.size() > 2:
		for i in range(1, seats.size()):
			cx += (seats[i]["root"] as Node3D).position.x
		cx /= float(seats.size() - 1)
	cx = clampf(cx * 0.38, -0.17, 0.17)
	SEAT_CAM_POS.x = cx
	# overzicht: PKR-stand hoog 2,9 m, 35 graden omlaag op het tafelcentrum (SeatCam.overview_look; zie pkr_look.md)
	var ovl: Array = SeatCam.overview_look(A, B, seats.size())
	OVERVIEW_POS = ovl[0]
	OVERVIEW_TARGET = ovl[1]
	SEAT_CAM_TARGET = SEAT_CAM_POS + Vector3(0.0, SEAT_CAM_LOOK_Y - SEAT_CAM_EYE_Y, -(SEAT_CAM_EYE_Y - SEAT_CAM_LOOK_Y) / tan(deg_to_rad(SEAT_CAM_PITCH)))
	rig = Node3D.new()
	rig.name = "CameraRig"
	ship.add_child(rig)
	camera = Camera3D.new()
	camera.fov = fov_for_aspect(SeatCam.lens(seats.size()))
	camera.near = 0.05
	camera.far = 9000.0
	rig.add_child(camera)
	rig.transform = _cam_transform(SEAT_CAM_POS, SEAT_CAM_TARGET)
	camera.current = true

func _cam_transform(pos: Vector3, target: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(target - pos, Vector3.UP), pos)

var debug_pose = null   # Transform3D voor testmodus (--view low)
var _focus_seat := -1     # wie de camera (heel licht) aankijkt: wie aan de beurt is of net iets deed
var _attn := Vector3.ZERO   # meekijken met _focus_seat: [draai (rad, + = naar links), opzij (m), extra naar achteren (m)]
var _attn_v := Vector3.ZERO
var _fov := -1.0         # huidige beeldhoek: loopt rustig mee tussen stoelcamera, overzicht en shots
var _dolly := -1.0       # huidige terugschuif van de stoelcamera (zie cam_dolly)

func base_transform() -> Transform3D:
	if debug_pose != null:
		return debug_pose
	return _cam_transform(OVERVIEW_POS, OVERVIEW_TARGET) if overview else _cam_transform(SEAT_CAM_POS, SEAT_CAM_TARGET)

## Het bovenaanzicht dat het spel zelf aanzet; terug bij de volgende hand.
var _auto_overview := false
var _hand_allin := false          # deze hand is er een all-in geweest (runout-herkenning)
signal auto_overview_started(reason: String)

func toggle_camera(auto := false) -> void:
	if cinema != null and cinema.active:
		cinema.abort(true)
	overview = not overview
	_auto_overview = auto and overview      # zelf wisselen (C / knop) heft de automatische stand op
	_spread_bet_spots()
	_look_target = Vector2.ZERO
	var target := base_transform()
	if _cam_tween:
		_cam_tween.kill()
	var cur := rig.transform
	_cam_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_cam_tween.tween_method(func(w: float): rig.transform = Cinematic.blend(cur, target, w), 0.0, 1.0, 0.7)
	if overview:
		_cam_flags(true)
	else:
		_cam_tween.tween_callback(func(): _cam_flags(false))
	_board_pose()

## Showdown en all-in-runout: de camera schuift naar het bovenaanzicht, zodat alle handen, het bord en de pot
## (ook als die naar de winnaar gaat) in beeld zijn. Geen draaiende camera. Het showdown-bovenaanzicht staat altijd aan;
## alleen de runout volgt de instelling "Cinematic camera shots".
func auto_overview(reason: String) -> void:
	# het bovenaanzicht bij een showdown hoort er altijd bij (ook met "Cinematic camera shots" uit); alleen de
	# all-in-runout volgt die instelling
	if overview or debug_pose != null or cinema == null or camera_mode != "dynamic":
		return    # in een handmatige stand (first_person/orbit/compass/overview) geen gedwongen camerawissel
	if reason != "showdown" and not cinema.enabled():
		return
	while cinema.holding():      # eerst het gezicht van wie all-in ging uitspelen
		await get_tree().process_frame
		if not is_inside_tree():
			return
	if overview:
		return
	toggle_camera(true)
	auto_overview_started.emit(reason)

## Een shot neemt het over van het automatische bovenaanzicht: de camera zelf beweegt niet, maar keert straks terug naar
## de stoel.
func leave_auto_overview() -> void:
	if not (_auto_overview and overview):
		return
	if _cam_tween:
		_cam_tween.kill()
	overview = false
	_auto_overview = false
	_spread_bet_spots()
	# de camera staat in het overzicht iets terug (cam_dolly) of dicht op het bord (runout); het shot begint op precies
	# die plek, zonder sprong
	rig.transform = rig.transform * camera.transform
	camera.transform = Transform3D.IDENTITY
	_dolly = 0.0
	_close_to = false
	_close = 0.0
	_cam_flags(false)
	_board_pose()

func end_auto_overview() -> void:
	if _auto_overview and overview:
		toggle_camera()
	_auto_overview = false

func set_camera(is_overview: bool, instant := false) -> void:
	if overview == is_overview:
		return
	if instant:
		overview = is_overview
		_spread_bet_spots()
		rig.transform = base_transform()
		_cam_flags(overview)
	else:
		toggle_camera()

# ---- PKR-cameramodi (implementatieplan §0.3): dynamic, first_person, overview, orbit, west/south/north/east.

const CAM_TRANSITION_SECS := 0.60       # vloeiende wissel (orbit): cubic ease-in-out
const CAM_TRANSITION_MIN := 0.45
const CAM_TRANSITION_MAX := 0.90
## C-01/CLD-001: handmatige vaste standen (overview, first_person, compass) wisselen direct met een korte
## cross-fade van ≤0,15 s. ORBIT blijft vloeiend (0,60 s); DYNAMIC krijgt korte pushes van 0,3-0,9 s.
const CAM_HARD_SECS := 0.12
const CAM_HARD_MODES := ["overview", "first_person", "west", "east", "north", "south"]
const CAM_DYNAMIC_SECS := 0.45          # terug naar (of vanuit) dynamic: korte push binnen 0,3-0,9 s

static func _cubic_ease(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return 4.0 * x * x * x if x < 0.5 else 1.0 - pow(-2.0 * x + 2.0, 3.0) * 0.5

## Wisselt van camerastand. `instant` zet de stand meteen (tests/opnames); anders een overgang: handmatige vaste
## standen (overview/first_person/compass) direct met een korte cross-fade ≤0,15 s (C-01/CLD-001), orbit vloeiend
## (0,60 s). In `dynamic` blijft de bestaande stoelcamera + aandacht werken; de director-beats (0,3-0,9 s) komen eroverheen.
func set_camera_mode(mode: String, instant := false) -> void:
	var m := mode.to_lower()
	if not CAMERA_MODES.has(m):
		push_warning("onbekende camerastand: %s" % mode)
		return
	if m == camera_mode and not instant:
		return
	if cinema != null and cinema.active:
		cinema.abort(true)
	var cur_pose: Transform3D = rig.transform * camera.transform if rig != null and camera != null else Transform3D.IDENTITY
	var cur_fov: float = camera.fov if camera != null else fov_for_aspect()
	camera_mode = m
	overview = (m == "overview")
	_auto_overview = false
	_spread_bet_spots()
	_look_target = Vector2.ZERO
	if m != "dynamic":
		_mode_from = cur_pose
		_mode_fov_from = cur_fov
		_mode_t = 1.0 if instant else 0.0
		# C-01: vaste standen direct (korte cross-fade ≤0,15 s), orbit vloeiend (0,60 s)
		_mode_secs = CAM_HARD_SECS if CAM_HARD_MODES.has(m) else CAM_TRANSITION_SECS
		_dyn_t = 1.0
		if instant:
			var mp: Array = _mode_pose(m)
			rig.transform = mp[0]
			camera.transform = Transform3D.IDENTITY
			camera.fov = mp[1]
			_fov = camera.fov
	else:
		# terug naar de automatische regie: blend naar de stoelcamera (of het bovenaanzicht als dat aan staat)
		_dyn_from = cur_pose
		_mode_fov_from = cur_fov
		_dyn_t = 1.0 if instant else 0.0
		_dyn_secs = CAM_DYNAMIC_SECS
		_mode_t = 1.0
		if instant:
			rig.transform = base_transform()
			camera.transform = Transform3D.IDENTITY
			camera.fov = fov_for_aspect(SeatCam.lens(seats.size()))
			_fov = camera.fov
			_dolly = -1.0
	camera_mode_changed.emit(camera_mode)

## Volgende stand voor toets C / cameraknop: dynamic -> first_person -> overview -> orbit -> west -> north -> east -> south.
const CAMERA_CYCLE := ["dynamic", "first_person", "overview", "orbit", "west", "north", "east", "south"]
func cycle_camera_mode(instant := false) -> String:
	var i := CAMERA_CYCLE.find(camera_mode)
	set_camera_mode(CAMERA_CYCLE[(i + 1) % CAMERA_CYCLE.size()], instant)
	return camera_mode

func is_manual_camera() -> bool:
	return camera_mode != "dynamic"

## Orbit: sleept de camera rond het tafelcentrum (mouse motion in pixels, zoals LMB-sleep) en zoomt (wielstappen).
func orbit_drag_input(rel: Vector2) -> void:
	orbit_yaw = fposmod(orbit_yaw - rel.x * 0.004, TAU)
	orbit_pitch = SeatCam.clamp_orbit_pitch(orbit_pitch + rel.y * 0.003)

func orbit_zoom_input(steps: float) -> void:
	orbit_dist = SeatCam.clamp_orbit_dist(orbit_dist * pow(0.92, steps))

func orbit_rest() -> void:
	orbit_yaw = SeatCam.ORBIT_REST_YAW
	orbit_pitch = SeatCam.ORBIT_REST_PITCH
	orbit_dist = SeatCam.ORBIT_REST_DIST

## Mag de muis de orbit bedienen? Nooit in tests of bij input_guard (deterministische tests, geen invoer kapen).
func orbit_input_allowed() -> bool:
	return camera_mode == "orbit" and not Session.test_mode and not Session.no_input_capture and DisplayServer.get_name() != "headless"

## -> [pose (scheepsruimte), verticale fov in graden] voor de gegeven handmatige stand.
func _mode_pose(m: String) -> Array:
	var center := Vector3(0.0, TOP_Y, 0.0)
	match m:
		"first_person":
			return [_cam_transform(SEAT_CAM_POS, SEAT_CAM_TARGET), fov_for_aspect(SeatCam.CAM_LENS)]
		"overview":
			return [_cam_transform(OVERVIEW_POS, OVERVIEW_TARGET), overview_frame().y]
		"orbit":
			var ol: Array = SeatCam.orbit_look(center, orbit_yaw, orbit_pitch, orbit_dist)
			return [_cam_transform(ol[0], ol[1]), fov_for_aspect(SeatCam.CAM_LENS)]
		"west", "south", "north", "east":
			var dirs := {"south": Vector2(0, 1), "west": Vector2(-1, 0), "north": Vector2(0, -1), "east": Vector2(1, 0)}
			var cl: Array = SeatCam.compass_look(dirs[m], A, B, Dims.RAIL_R)
			return [_cam_transform(cl[0], cl[1]), fov_for_aspect(SeatCam.CAM_LENS)]
	return [base_transform(), cam_fov()]

func _process_manual_camera(delta: float) -> void:
	var mp: Array = _mode_pose(camera_mode)
	var target: Transform3D = mp[0]
	var want_fov: float = mp[1]
	# zachte push in handmatige standen (alleen een lichte blik/zoom naar de actor, geen cut)
	var soft_w := 0.0
	var soft_s := -1
	if camera_director != null:
		var sp: Dictionary = camera_director.soft_pull(delta)
		soft_w = float(sp.get("weight", 0.0))
		soft_s = int(sp.get("seat", -1))
	if _mode_t < 1.0:
		var step := delta / maxf(_mode_secs / maxf(spd(), 0.1), 0.01)
		_mode_t = minf(1.0, _mode_t + step)
		var e := _cubic_ease(_mode_t)
		rig.transform = Cinematic.blend(_mode_from, target, e)
		camera.transform = Transform3D.IDENTITY
		camera.fov = lerpf(_mode_fov_from, want_fov, e)
	else:
		rig.transform = target
		camera.transform = Transform3D.IDENTITY
		camera.fov = want_fov
	if soft_w > 0.01 and soft_s >= 0 and soft_s < seats.size() and camera_mode != "overview":
		# kijkpunt heel licht naar de speler en een heel kleine zoom: geen gedwongen cut
		var rp: Vector3 = (seats[soft_s]["root"] as Node3D).position
		var aim := Vector3(rp.x, TOP_Y + 0.35, rp.z)
		rig.transform = Transform3D(_rot_toward(target, aim, soft_w * 0.035), target.origin)
		camera.transform = Transform3D.IDENTITY
		camera.fov = want_fov * (1.0 - 0.02 * soft_w)
	_fov = camera.fov
	_look = Vector2.ZERO
	_look_target = Vector2.ZERO

static func _rot_toward(tf: Transform3D, point: Vector3, w: float) -> Basis:
	var want := Basis.looking_at(point - tf.origin, Vector3.UP)
	return tf.basis.slerp(want, clampf(w, 0.0, 1.0))

# ---- all-in-runout: het bovenaanzicht komt langzaam dichterbij, tot bord en open handen het beeld vullen

const CLOSE_PITCH := 60.0         # graden omlaag: steiler dan het gewone bovenaanzicht, dan staan de kaarten rechter in beeld
const CLOSE_SAFE := Rect2(-0.8, -0.42, 1.6, 1.12)      # vrij stuk beeld (-1..1, y omhoog): onder de potbalk en plaatjes, boven het kaartpaneel
const CLOSE_NEAR := 1.25          # nooit dichterbij dan dit (m)
const CLOSE_START := 1.16         # eerst nog zoveel verder weg; tijdens het bord schuift hij naar 1
const CLOSE_SECS := 1.8           # van het gewone bovenaanzicht naar de eerste stand
var _close_to := false            # runout in beeld (tot de volgende hand)
var _close := 0.0                 # 0 gewoon bovenaanzicht, 1 dichtbij
var _close_push := 0.0            # 0..1 rustige beweging naar voren, vol bij de river
var _close_dir := Vector3.DOWN
var _close_pts: Array = []
var close_hands: Array = []       # stoelen met een open hand in de runout
var _close_at := Vector3.ZERO     # dichtste stand, en daarvoor berekende beeldmaat
var _close_for := Vector2.ZERO

func _start_close(hands: Dictionary) -> void:
	_close_to = true
	close_hands = hands.keys()
	_close_push = 0.0
	_close_for = Vector2.ZERO
	_close_dir = Vector3(0.0, -sin(deg_to_rad(CLOSE_PITCH)), -cos(deg_to_rad(CLOSE_PITCH)))
	_close_pts = []
	var ovs := _board_scale() / maxf(BOARD_SCALE, 0.001)
	var h := BOARD_SCALE * ovs * Dims.CARD_SIZE.y * 0.5
	for k in [-2.45, 2.45]:
		for z in [-h, h]:
			_close_pts.append(Vector3(k * 0.072 * BOARD_SCALE * ovs, TOP_Y, BOARD_Z + z))
	for i in hands:
		var mid := _show_spot(i)
		for x in [-0.1, 0.1]:
			for z in [-0.07, 0.07]:
				_close_pts.append(Vector3(mid.x + x, TOP_Y, mid.z + z))

## Staat (of schuift) de camera dicht op het bord? Dan horen de naamplaatjes bij de open handen (NamePlates._by_hands).
func close_up() -> bool:
	return _close_to and overview and _close > 0.35 and not (cinema != null and cinema.active)

func close_hand_rect(i: int, cam: Camera3D) -> Rect2:
	return _screen_rect(cam, _show_spot(i), Vector2(0.092, 0.066))

func close_board_rect(cam: Camera3D) -> Rect2:
	var s := _board_scale()
	return _screen_rect(cam, Vector3(0.0, TOP_Y, BOARD_Z), Vector2(2.45 * 0.072, Dims.CARD_SIZE.y * 0.5) * s)

func _screen_rect(cam: Camera3D, mid: Vector3, half: Vector2) -> Rect2:
	var r := Rect2(cam.unproject_position(ship.to_global(mid)), Vector2.ZERO)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			r = r.expand(cam.unproject_position(ship.to_global(mid + Vector3(x * half.x, 0.0, z * half.y))))
	return r

## Waar de open hand van stoel `i` ligt. In een runout iets verder het vilt op: daar liggen geen handen meer overheen.
const SHOW_INWARD := 0.1
func _show_spot(i: int) -> Vector3:
	var mid: Vector3 = (seats[i]["card_pos"][0] + seats[i]["card_pos"][1]) * 0.5
	if _close_to:
		var to := Vector3(-mid.x, 0.0, BOARD_Z - mid.z)
		mid += to.normalized() * (SHOW_INWARD if i != 0 else 0.03)
	return mid

## Camera van de runout (in de ruimte van het schip): `cur` is het gewone bovenaanzicht van dit frame.
func _close_pose(cur: Transform3D, delta: float) -> Transform3D:
	var on: bool = _close_to and overview and debug_pose == null and not (cinema != null and cinema.active)
	_close = move_toward(_close, 1.0 if on else 0.0, delta * spd() / (CLOSE_SECS if on else 0.7))
	if _close <= 0.0 or _close_pts.is_empty():
		return cur
	if on:
		var goal: float = [0.15, 0.4, 0.4, 0.4, 1.0, 1.0][clampi(board_open, 0, 5)]
		_close_push = lerpf(_close_push, goal, 1.0 - exp(-0.55 * delta * spd()))
	var sz := get_viewport().get_visible_rect().size
	var frame := Vector2(sz.x / maxf(sz.y, 1.0), cam_fov() if on else _close_for.y)
	if not frame.is_equal_approx(_close_for) and on:
		_close_for = frame
		_close_at = SeatCam.fit_points(_close_pts, _close_dir, tan(deg_to_rad(frame.y) * 0.5), frame.x, CLOSE_SAFE, CLOSE_NEAR)
	var mid := Vector3(0.0, TOP_Y, BOARD_Z)
	var back := (mid - _close_at).dot(_close_dir) * (CLOSE_START - 1.0) * (1.0 - _close_push)
	var near := Transform3D(Basis.looking_at(_close_dir, Vector3.UP), _close_at - _close_dir * back)
	return Cinematic.blend(cur, near, smoothstep(0.0, 1.0, _close))

## Filmisch shot begint of eindigt. Of het eigen personage helemaal te zien is of alleen zijn armen, volgt uit de camera
## (OwnBody).
func show_human_avatar(on: bool) -> void:
	_cam_flags(on)

func _process(delta: float) -> void:
	_t += delta
	# review C66: in het bovenaanzicht kijken de spelers minder diep omlaag (geen kruin-op-tafel), rustiger nek
	for d in seats:
		var a = d.get("actor")
		if a != null and is_instance_valid(a) and "top_view" in a:
			a.top_view = overview
	if director != null:
		director.tick(delta)
	if dealer != null:
		dealer.tick(delta)
	_update_holds()
	if not _looking:
		_look_target = _look_target.lerp(Vector2.ZERO, 1.0 - exp(-1.3 * delta))
	_look = _look.lerp(_look_target, 1.0 - exp(-14.0 * delta))
	_update_pot_label()
	# handmatige camerastand (orbit/compass/first_person/overview): eigen pose, vloeiende cubic-overgang
	if camera_mode != "dynamic":
		_process_manual_camera(delta)
		return
	# terug uit een handmatige stand naar dynamic: blend naar de stoelcamera
	if _dyn_t < 1.0:
		_dyn_t = minf(1.0, _dyn_t + delta / maxf(_dyn_secs / maxf(spd(), 0.1), 0.01))
		var de := _cubic_ease(_dyn_t)
		rig.transform = Cinematic.blend(_dyn_from, base_transform(), de)
		camera.transform = Transform3D.IDENTITY
		camera.fov = lerpf(_mode_fov_from, cam_fov() if not overview else overview_frame().y, de)
		_fov = camera.fov
		_dolly = -1.0
		_close = 0.0
		return
	var calm := 0.0 if (cinema != null and cinema.active) else 1.0
	# de stoelcamera kijkt mee met wie aan de beurt is (of net iets deed): hoofd en handen altijd in beeld
	var want := Vector3.ZERO
	if not overview and not Session.no_sway and debug_pose == null and (calm > 0.0 or cinema.returning):
		want = attn_target(_focus_seat, float(ctrl.ff_mult))
		if own_body.busy():
			want.z = 0.0        # je eigen handen zijn nog bezig: niet naar achteren, uit je eigen lijf
	for k in 3:
		var e := _ease_to(_attn[k], _attn_v[k], want[k], ATTN_SPEED if Settings.turn_camera == SeatCam.FOLLOW else SeatCam.NUDGE_SPEED, delta)
		_attn[k] = e.x
		_attn_v[k] = e.y
	var breathe := 1.0 if (Settings.breathing and not Session.no_sway) else 0.0
	var amp := calm * breathe * (0.35 if overview else 1.0)
	var off := Vector3(sin(_t * 0.83) * 0.004, sin(_t * 1.21 + 0.8) * 0.005 + sin(_t * 0.37) * 0.003, sin(_t * 0.61 + 2.0) * 0.004) * amp
	var rot := Vector3(sin(_t * 0.67 + 1.0) * 0.0013 * amp + _look.y * calm, sin(_t * 0.49) * 0.0017 * amp + _look.x * calm, sin(_t * 0.41) * 0.0009 * amp)
	_fov = cam_fov() if _fov < 0.0 else lerpf(_fov, cam_fov(), 1.0 - exp(-6.0 * delta))
	# bovenaanzicht op brede schermen: iets naar beneden kijken, zodat bovenin geen rand van de lounge (witte balk) in beeld komt
	if overview and debug_pose == null and not (cinema != null and cinema.active):
		rot.x -= overview_wide_tilt()
	# all-in: korte, zachte schok en een kleine zoom (uit te zetten in de instellingen)
	if _shake > 0.001:
		_shake *= exp(-2.4 * delta)
		_shake_t += delta
		var s := _shake * _shake
		off += Vector3(sin(_shake_t * 31.0) * 0.006, sin(_shake_t * 23.0 + 1.0) * 0.005, 0.0) * s
		rot.z += sin(_shake_t * 17.0) * 0.004 * s
		camera.fov = _fov - 3.0 * sin(minf(_shake_t / 1.2, 1.0) * PI) * (1.0 if _shake_t < 1.2 else 0.0)
	else:
		_shake = 0.0
		_shake_t = 0.0
		camera.fov = _fov
	_dolly = cam_dolly() if _dolly < 0.0 else lerpf(_dolly, cam_dolly(), 1.0 - exp(-6.0 * delta))
	off += Vector3(_attn.y, 0.0, _dolly + _attn.z)
	# draaien om de verticale as (niet om de gekantelde as van de camera: dan zou de horizon scheef gaan)
	var rb := rig.transform.basis
	camera.transform = Transform3D(rb.inverse() * Basis(Vector3.UP, _attn.x) * rb * Basis.from_euler(rot), off)
	if _close_to or _close > 0.0:
		camera.transform = rig.transform.affine_inverse() * _close_pose(rig.transform * camera.transform, delta)
	# camera-director (dynamic): actiegestuurde beat over de basisstand heen, eigen pose + lens
	if camera_director != null and camera_director.wants_camera():
		var bp: Dictionary = camera_director.tick(delta)
		if bool(bp.get("active", false)):
			rig.transform = bp["pose"]
			camera.transform = Transform3D.IDENTITY
			camera.fov = camera_director.lens_fov(fov_for_aspect(camera_director.lens()))
		else:
			camera.fov = _fov

## Instelling "Turn camera". Calm: het basisbeeld (SeatCam.fit_back) staat stil en laat iedereen al zien, met hooguit een
## duwtje van 1,5 graad naar wie aan de beurt is. Off: helemaal stil. Follow: zoals hieronder.
## Meekijken met de speler aan de beurt (Follow). Wie al ruim in beeld zit, krijgt alleen een lichte draai; wie ver opzij zit
## (de buren) komt met hoofd en handen binnen beeld door iets meer draaien en iets naar achteren schuiven, niet meer
## dan nodig. Het terugschuiven geldt voor de hele ronde langs de anderen (zolang een buur meespeelt), niet per beurt:
## dat scheelt heen en weer schuiven. Bij de eigen beurt (stoel 0) of niemand: recht vooruit.
const ATTN_LIGHT := 0.4          # lichte draai: dit deel van de hoek naar de speler ...
const ATTN_LIGHT_MAX := 0.2      # ... tot hooguit zoveel (rad)
const ATTN_HEAD_EDGE := 0.78     # het midden van het hoofd blijft binnen dit deel van de halve beeldbreedte
const ATTN_HAND_EDGE := 0.94
const ATTN_BACK := 0.40          # extra terugschuif zolang een buur nog meespeelt en een ander aan de beurt is (m)
const ATTN_HIDE := 0.17          # zit er een ander hoofd zo dicht (rad) voor dat van de speler aan de beurt ...
const ATTN_PEEK := Vector2(0.35, -0.10)   # ... dan kijkt de camera erlangs: opzij van de speler af, en iets naar voren (m)
const ATTN_SPEED := 0.9          # nooit sneller draaien (rad/s) of schuiven (m/s)
const ATTN_EASE := 6.5           # veer zonder doorschot (1/s)

## -> doel voor _attn bij deze stoel.
func attn_target(seat: int, ff := 1.0) -> Vector3:
	var fast := ff > 1.0
	if ff >= Pacing.SKIP_SPEED or seat <= 0 or seat >= seats.size() or Settings.turn_camera == SeatCam.OFF:
		return Vector3.ZERO      # doorspoelen: stilstaan, niet achter elke flits aan; eigen beurt: recht vooruit
	var sz := get_viewport().get_visible_rect().size
	var tan_h := tan(deg_to_rad(fov_for_aspect(SeatCam.lens(seats.size()))) * 0.5) * sz.x / maxf(sz.y, 1.0)
	var eye := SEAT_CAM_POS + Basis.looking_at(SEAT_CAM_TARGET - SEAT_CAM_POS, Vector3.UP).z * cam_dolly()
	var back_dir := (SEAT_CAM_POS - SEAT_CAM_TARGET).normalized()
	if Settings.turn_camera == SeatCam.CALM:
		var at: Vector3 = seats[seat]["root"].position
		return Vector3(SeatCam.nudge(atan2(eye.x - at.x, eye.z - at.z)), 0.0, 0.0)
	var back := 0.0
	if not fast:
		for i in range(1, seats.size()):
			if i == seat or not (seats[i]["folded"] or seats[i]["cards"].is_empty()):
				var need := absf(frame_yaw(attn_points(seats[i]["root"].transform), eye, tan_h, 0.0))
				back = maxf(back, clampf((need - 0.1) / 0.2, 0.0, 1.0) * ATTN_BACK)
	var side := 0.0
	var pts := attn_points(seats[seat]["root"].transform)
	var head: Vector3 = pts[0][0]
	if not fast and _head_hidden(seat, eye + back_dir * back):
		side = -signf(head.x) * ATTN_PEEK.x
		back = ATTN_PEEK.y
	eye += back_dir * back + Vector3(side, 0.0, 0.0)
	var light := 0.0 if fast else clampf(atan2(eye.x - head.x, eye.z - head.z) * ATTN_LIGHT, -ATTN_LIGHT_MAX, ATTN_LIGHT_MAX)
	return Vector3(frame_yaw(pts, eye, tan_h, light), side, back)

## Zit er vanaf `eye` een ander hoofd (bijna) voor dat van `seat`? Zes spelers: stoel 1 zit dan precies voor stoel 2.
func _head_hidden(seat: int, eye: Vector3) -> bool:
	var to: Vector3 = attn_points(seats[seat]["root"].transform)[0][0] - eye
	for i in range(1, seats.size()):
		var o: Vector3 = attn_points(seats[i]["root"].transform)[0][0] - eye
		if i != seat and o.length() < to.length() and absf(Vector2(o.x, o.z).angle_to(Vector2(to.x, to.z))) < ATTN_HIDE:
			return true
	return false

## Wat er van een speler in beeld moet (scheepsruimte): [[punt, deel van de halve beeldbreedte], ...], hoofd eerst
## (rechtop, achterover, voorovergebogen, zijwaartse blik en breedste schouders: de uiterste rusthoudingen).
static func attn_points(seat_tf: Transform3D) -> Array:
	return [[seat_tf * Vector3(0, 1.3, 0.03), ATTN_HEAD_EDGE], [seat_tf * Vector3(0, 1.25, 0.13), ATTN_HEAD_EDGE],
		[seat_tf * Vector3(0, 1.25, -0.16), ATTN_HEAD_EDGE],
		[seat_tf * Vector3(-0.16, 1.36, 0.1), ATTN_HEAD_EDGE], [seat_tf * Vector3(0.16, 1.36, 0.1), ATTN_HEAD_EDGE],
		[seat_tf * Vector3(0.0, 1.36, 0.22), ATTN_HEAD_EDGE],
		[seat_tf * Vector3(-0.23, 1.15, 0.05), ATTN_HEAD_EDGE], [seat_tf * Vector3(0.23, 1.15, 0.05), ATTN_HEAD_EDGE],
		[seat_tf * Vector3(-0.2, TOP_Y + 0.03, -0.26), ATTN_HAND_EDGE], [seat_tf * Vector3(0.2, TOP_Y + 0.03, -0.26), ATTN_HAND_EDGE]]

## R2-078: punten die bij de uitslag in de runout-kadrering horen: kruin en hoofd van elke winnaar. Bij de eigen
## first-person winst niet: het eigen hoofd is dan verborgen en de camera kijkt over de eigen kaarten heen.
func winner_frame_points(winners: Array) -> Array:
	var out: Array = []
	for i in winners:
		if i < 0 or i >= seats.size():
			continue
		if i == 0 and own_body != null and not own_body.full():
			continue
		var pts: Array = attn_points(seats[i]["root"].transform)
		for k in 4:
			out.append(pts[k][0])
	return out

## De draai die het dichtst bij `yaw` ligt en alle punten binnen beeld houdt (camera op `eye`, SEAT_CAM_PITCH omlaag,
## tan_h = tangens van de halve horizontale beeldhoek). Past het niet allemaal, dan wint het hoofd (eerste punt).
static func frame_yaw(pts: Array, eye: Vector3, tan_h: float, yaw: float) -> float:
	var cp := cos(deg_to_rad(SEAT_CAM_PITCH))
	var sp := sin(deg_to_rad(SEAT_CAM_PITCH))
	for k in range(pts.size() - 1, -1, -1):
		var d: Vector3 = eye - pts[k][0]
		var m: float = pts[k][1] * tan_h
		# in beeld als dist * sin(a) <= m * (dist * cos(a) * cp + d.y * sp), met a = draai t.o.v. de richting van het punt
		var r := sqrt(1.0 + m * m * cp * cp)
		var a_max := atan(m * cp) + asin(clampf(m * d.y * sp / maxf(Vector2(d.x, d.z).length() * r, 0.01), -1.0, 1.0))
		var az := atan2(d.x, d.z)
		yaw = clampf(yaw, az - a_max, az + a_max)
	return yaw

## Eén stap van een kritisch gedempte veer met een maximumsnelheid -> (waarde, snelheid).
static func _ease_to(x: float, v: float, to: float, v_max: float, delta: float) -> Vector2:
	var left := minf(delta, 0.25)
	while left > 0.0:
		var h := minf(left, 0.02)
		left -= h
		v = clampf(v + ((to - x) * ATTN_EASE * ATTN_EASE - 2.0 * ATTN_EASE * v) * h, -v_max, v_max)
		x += v * h
	return Vector2(x, v)

# ------------------------------------------------------------------ wat is er al te zien

## Het model en de controller lopen een gebaar voor op de tafel (fiches nog in de hand, kaart nog dicht). Alles wat in
## tekst of cijfers staat (log, handhint, pot, stacks) volgt wat hier al te zien is; `revealed` meldt dat er iets bij kwam.
signal revealed
var board_open := 0             # bordkaarten die open liggen
var own_dealt := 0              # eigen kaarten die er liggen
var board_expected := 0         # bordkaarten die deze hand al op tafel horen (zonder gebrande kaarten)
var own_expected := 0           # eigen kaarten die deze hand gedeeld worden
var _hands_open := {}           # stoel -> true: hand ligt open bij de showdown
var _act_n := 0

## Is er nog iets van de huidige hand op tafel onderweg: een inzet die nog in de hand zit of moet landen, bordkaarten
## die nog omdraaien of eigen kaarten die nog niet gedeeld zijn? De controller geeft de beurt pas vrij als dit false is,
## zodat beurt, pot, stacks, log en geldige acties bij dezelfde stand horen (review VT-001/002/003/005).
func reveal_busy() -> bool:
	if board_open < board_expected or own_dealt < own_expected:
		return true
	for d in seats:
		var w: Dictionary = d.get("wait", {})
		if int(w.get("bet", 0)) > 0 or int(w.get("stack", 0)) > 0:
			return true
	return false

## Handeling van `seat` die nog niet te zien is: d["wait"] = {"id", "bet": nog niet op de inzetplek, "stack": nog op de stapel}.
func _wait_act(seat: int, amount: int) -> int:
	_act_n += 1
	# zijn vorige inzet kan nog in de hand zitten (blind en meteen call, versneld): die fiches gaan nu samen mee
	var old: Dictionary = seats[seat].get("wait", {})
	seats[seat]["wait"] = {"id": _act_n, "bet": amount + int(old.get("bet", 0)), "stack": amount + int(old.get("stack", 0))}
	return _act_n

func _act_seen(seat: int, id: int, landed := false) -> void:
	var d: Dictionary = seats[seat]
	if act_seen(seat, id) and not (landed and d.has("wait") and last_act_id(seat) == -1):
		return
	var in_hand: bool = d.has("defer_chips_grab") or (d.has("hold") and d["hold"]["node"] == d["bet"])
	if not landed and in_hand and int(d["wait"]["bet"]) > 0:
		d["wait"]["id"] = -1      # gefold of gecheckt terwijl zijn blind nog in de hand zit: die telt pas mee als hij ligt
	else:
		d.erase("wait")
	revealed.emit()

func act_seen(seat: int, id: int) -> bool:
	return id <= 0 or int(seats[seat].get("wait", {}).get("id", 0)) != id

func last_act_id(seat: int) -> int:
	return int(seats[seat].get("wait", {}).get("id", -1))

func hand_seen(seat: int) -> bool:
	return _hands_open.has(seat)

func win_seen(seat: int) -> bool:
	return not _win_text.has(seat)

## De pot zoals hij op tafel ligt: zonder fiches die nog onderweg zijn naar de inzetplek.
## Een inzet waarvan de stapel al verlaagd is (de fiches zijn onderweg naar hun plek) telt al mee: anders valt hij
## tussen de stack en de pot en lijkt er tijdelijk geld te verdwijnen (review VT-004). Alleen fiches die nog op de
## stapel/in de hand zitten (wait.stack > 0) houden we uit de pot.
func shown_pot() -> int:
	var t: int = ctrl.pot_display_total()
	for d in seats:
		var w: Dictionary = d.get("wait", {})
		if int(w.get("stack", 0)) > 0:
			t -= int(w.get("bet", 0))
	return maxi(t, 0)

func _table_stack(i: int) -> int:
	return int(ctrl.disp_stack[i]) + int(seats[i].get("wait", {}).get("stack", 0))

func _unhandled_input(event: InputEvent) -> void:
	if cinema != null and cinema.active:
		return
	# orbit: LMB-sleep draait rond de tafel, wiel zoomt (alleen buiten tests en bij vrije invoer)
	if camera_mode == "orbit":
		if orbit_input_allowed():
			if event is InputEventMouseButton:
				if event.button_index == MOUSE_BUTTON_LEFT:
					_orbit_drag = event.pressed
					if event.pressed and own_card_at(event.position):
						request_peek()
				elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
					orbit_zoom_input(1.0)
				elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
					orbit_zoom_input(-1.0)
			elif event is InputEventMouseMotion and _orbit_drag:
				orbit_drag_input(event.relative)
		else:
			_orbit_drag = false
		return
	if not overview and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if own_card_at(event.position):
			request_peek()
			get_viewport().set_input_as_handled()
			return
	if overview:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_looking = event.pressed
		if not Session.no_input_capture and not Session.test_mode and DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed else Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and _looking:
		_look_target.x = clampf(_look_target.x - event.relative.x * 0.0022, -0.62, 0.62)
		_look_target.y = clampf(_look_target.y - event.relative.y * 0.0022, -0.32, 0.38)

# ------------------------------------------------------------------ PKR: actie-events, peek-camera en eigen kaarten

## Meldt een actie/gebeurtenis aan de camera-director (check/bet/call/raise/fold/deal/turn/flop/turn/river/
## reveal/win/peek). API voor HUD/avatars; in handmatige standen alleen zachte pushes (geen gedwongen cuts).
func look_at_event(kind: String, seat: int) -> void:
	if camera_director != null:
		camera_director.on_event(kind, seat)
	camera_beat.emit(kind, seat)

## Klik op de eigen holecards (schermcoördinaten): straal van de camera naar het vilt, raak-test tegen de eigen
## kaarten. Alleen dicht op het vilt liggende kaarten van stoel 0.
func own_card_at(screen_pos: Vector2) -> bool:
	if seats.is_empty() or camera == null:
		return false
	var d0: Dictionary = seats[0]
	if d0.get("folded", false) or d0["cards"].is_empty():
		return false
	var origin: Vector3 = camera.project_ray_origin(screen_pos)
	var dir: Vector3 = camera.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.02:
		return false
	var t: float = (TOP_Y + 0.010 - origin.y) / dir.y
	if t <= 0.0:
		return false
	var hit: Vector3 = ship.to_local(origin + dir * t)
	for c in d0["cards"]:
		if not is_instance_valid(c):
			continue
		var n3 := c as Node3D
		var d: Vector3 = hit - n3.position
		var inv := Basis(Vector3.UP, -n3.rotation.y)
		var l: Vector3 = inv * d
		if absf(l.x) <= Dims.CARD_SIZE.x * 0.5 + 0.018 and absf(l.z) <= Dims.CARD_SIZE.y * 0.5 + 0.018:
			return true
	return false

## Klik op de eigen kaarten: verzoek tot kijken (HUD/game koppelen peek_requested aan ctrl.human_peek) en start
## de peek-camera (PiP-bron).
func request_peek() -> void:
	if seats.is_empty() or seats[0]["cards"].is_empty() or seats[0].get("folded", false):
		return
	peek_requested.emit(0)
	start_peek_cam(0)

## Peek-camera aan (3,0 s; HUD toont get_peek_texture() als PiP linksonder). Alleen voor de eigen stoel.
const PEEK_SECS := 3.0
var _peek_token := 0
func start_peek_cam(seat: int) -> void:
	if seat != 0 or peek_cam == null or seats.is_empty():
		return
	var cards: Array = []
	for c in seats[0]["cards"]:
		if is_instance_valid(c) and int(c.card) >= 0:
			cards.append(int(c.card))
	if cards.size() < 2:
		var h = ctrl.hand if ctrl != null and ctrl.get("hand") != null else null
		if h != null and h.seats.size() > 0 and h.seats[0].hole.size() >= 2:
			cards = hole_order(h.seats[0].hole)
	if cards.size() < 2:
		return
	_peek_token += 1
	var tok := _peek_token
	peek_cam.start(cards)
	peek_started.emit(seat)
	if camera_director != null:
		camera_director.on_event("peek", seat)
	Later.run(self, PEEK_SECS, func():
		if tok == _peek_token and peek_cam != null and peek_cam.active:
			stop_peek_cam())

func stop_peek_cam() -> void:
	_peek_token += 1
	if peek_cam == null or not peek_cam.active:
		return
	peek_cam.stop()
	peek_finished.emit(0)
	if camera_director != null:
		camera_director.peek_finished.emit(0)

func peek_active() -> bool:
	return peek_cam != null and peek_cam.active

## Tekstuur van de peek-camera (SubViewport) voor de HUD-PiP linksonder.
func get_peek_texture() -> Texture2D:
	return peek_cam.texture() if peek_cam != null else null

func _update_pot_label() -> void:
	# R2-004/R2-038 (naamplaatjes dempt een inzetlabel dat een bordkaart raakt) geldt niet voor de eigen, nog
	# levende inzet: de speler moet zijn eigen bedrag op tafel kunnen blijven lezen, ook tijdens een camera-shot.
	if not seats.is_empty():
		var b0 = seats[0].get("bet")
		if b0 != null and not seats[0].get("folded", false) and b0.amount > 0 and b0.label_muted:
			b0.label_muted = false
			b0._update_label()
	if pot_label == null or ctrl == null:
		return
	var pot: int = shown_pot() if ctrl.get("disp_pot") != null else 0
	pot_label.visible = pot > 0 or ctrl.get("disp_pot") != null and int(ctrl.get("disp_pot")) > 0
	if not pot_label.visible:
		return
	var total: int = ctrl.pot_display_total() if ctrl.has_method("pot_display_total") else pot
	pot_label.text = "$%s ($%s)" % [ChipStack.format_amount(pot), ChipStack.format_amount(total)]

# ------------------------------------------------------------------ labels

func _refresh_seat(i: int) -> void:
	var d: Dictionary = seats[i]
	var stack: int = _table_stack(i)
	# tijdens de uitbetaling (WinChips) groeit de stack zelf en telt het getal op: dan de tussenstand tonen
	if not d.get("stack_lock", false):
		d["stack"].set_amount(stack)
		if director != null:
			director.update_stack(i)
	var shown: int = d.get("plate_stack", stack)
	var out_of_game: bool = (stack == 0 and d["cards"].is_empty()) or d.get("gone", false)
	var state := "normal"
	if d.get("won", false):
		state = "win"
	elif out_of_game:
		state = "out"
	elif d["folded"]:
		state = "folded"
	elif i == _turn_seat:
		state = "turn"
	# wie geen fiches meer heeft: stack 0 en daaronder "Sitting out" (niet meer dubbel "out" + "Sitting out")
	var stack_txt := ChipStack.format_amount(shown)
	if plates != null:
		var badge := ""
		var status := ""
		if ctrl.hand != null and not out_of_game:
			var h = ctrl.hand
			var bl: Array = _blind_seats(h)
			if i == h.button:
				badge = "D/SB" if bl[0] == i else "D"
			elif i == bl[0]:
				badge = "SB"
			elif i == bl[1]:
				badge = "BB"
			if h.seats[i].all_in and not d["folded"]:
				status = tr("All-in")
		elif out_of_game:
			status = tr("Sitting out")
		plates.refresh(i, ctrl.seat_name(i), stack_txt, d["action"], state, (i != 0 or overview or own_body.full()) and ctrl.seat_name(i) != "" and not d.get("leaving", false), d.get("act_kind", ""), badge, status, stack)
	d["avatar"].visible = not out_of_game

# ------------------------------------------------------------------ signalen

const HUMAN_LIFT := Vector3(-0.035, -0.33, -0.36)   # eigen kaarten: opgetild, t.o.v. de stoelcamera (onderin beeld, onder het bord)
const HUMAN_TILT := 1.05
const HUMAN_SCALE := 0.88

func _clear_hand() -> void:
	if reward != null:
		reward.finish_now()
	if win_chips != null:
		win_chips.finish_now()
	_close_to = false
	_muck_n = 0
	board_open = 0
	own_dealt = 0
	board_expected = 0
	own_expected = 0
	_hands_open.clear()
	for d in seats:
		d.erase("wait")
		for c in d["cards"]:
			c.queue_free()
		d["cards"] = []
		d["action"] = ""
		d["act_kind"] = ""
		if d.get("actor") != null and is_instance_valid(d["actor"]):
			d["actor"].set_cards(null)
		d["folded"] = false
		d["won"] = false
		d.erase("shown")
		d.erase("gone")
		d.erase("leaving")
		_drop_bet_motion(d)
		d["bet_want"] = 0
		d["bet"].set_amount(0)
		d["bet"].position = d["bet_pos"]
	for c in board_cards:
		c.queue_free()
	board_cards = []
	hand_texts = {}
	_win_cards = []
	pot_stack.set_amount(0)

## Weergavevolgorde van een handpaar: de hoogste kaart links, zoals de handnaam hem noemt ("Ace-King", "Jack-Four
## offsuit"). Zo leest links-rechts op tafel hetzelfde als de tekst (review VT-031). Onbekende kaarten (-1, netwerk)
## blijven op hun plek.
static func hole_order(cards: Array) -> Array:
	if cards.size() < 2:
		return cards.duplicate()
	var a: int = cards[0]
	var b: int = cards[1]
	if a >= 0 and b >= 0 and (a % 13) < (b % 13):
		return [b, a] + cards.slice(2)
	return cards.duplicate()

func _make_card(c: int) -> Node3D:
	var n := CardNode.new()
	n.set_card(c)
	n.position = DECK_POS + Vector3(0, 0.03, 0)
	n.rotation = Vector3(0, randf_range(-0.5, 0.5), PI)
	n.visible = false            # pas zichtbaar als de dealer hem van het pak neemt (_fly)
	ship.add_child(n)
	return n

func _is_human_cards(i: int) -> bool:
	return i == 0

## Kaart met vaart en een zachte boog van de dealer naar `dest`; draait onderweg een beetje. Vertrekt uit de hand
## van de dealer (of van het pak als de dealer geen gebaren maakt).
func _fly(t: Tween, card: Node3D, dest: Vector3, yaw: float, dur := 0.36, height := 0.06, sound := "deal") -> void:
	var y0: float = card.rotation.y
	t.tween_callback(func():
		if show_dealer and dealer != null:
			card.position = dealer.card_origin()
		card.visible = not card.has_meta("mucked")
		card.set_meta("from", card.position)
		if sound != "":
			Audio.event_at(ship, card.position, sound))
	t.tween_method(func(w: float):
		var f: Vector3 = card.get_meta("from", card.position)
		var e := 1.0 - pow(1.0 - w, 3.0)
		var p := f.lerp(dest, e)
		p.y += sin(w * PI) * height
		card.position = p
		card.rotation.y = lerp_angle(y0, yaw, e) + sin(w * PI) * 0.35, 0.0, 1.0, dur)

func _on_hand_started(hand) -> void:
	end_auto_overview()
	_clear_hand()
	# vanaf de eerste deal mogen de handen weer hun gewone rusthouding kiezen (kaarten, rand, gevouwen)
	for d in seats:
		if is_instance_valid(d.get("actor")) and d["actor"].has_method("hold_arrival_rest"):
			d["actor"].hold_arrival_rest(false)
	# halverwege aangeschoven of terug na een verbroken verbinding (LAN): wie al foldde heeft geen kaarten meer, en een
	# all-in van voor die tijd telt mee voor de runout
	_hand_allin = hand.seats.any(func(s): return s.in_hand and s.all_in)
	for i in seats.size():
		seats[i]["folded"] = hand.seats[i].in_hand and hand.seats[i].folded
	if seats[0]["folded"]:
		own_dealt = 2
	if hand.seats.size() > 0 and hand.seats[0].in_hand and not hand.seats[0].folded:
		own_expected = 2
	if ctrl.get("big_blind") != null and int(ctrl.big_blind) > 0:
		ChipStack.unit = int(ctrl.big_blind)     # stapelgrootte in verhouding tot de blinds
	_turn_seat = -1
	_focus_seat = -1
	_last_actor = -1
	var n := seats.size()
	dealer_button.visible = true
	var tw := _tween()
	tw.tween_property(dealer_button, "position", seats[hand.button]["button_pos"] + Vector3(0, 0.004, 0), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# met dealergebaren: eerst het pak oppakken, dan elke kaart met een eigen polsbeweging (iets trager dan zonder)
	var by_hand: bool = dealer != null and dealer.gestures_on()
	var delay := 0.32 if by_hand else 0.1
	var step := 0.16 if by_hand else 0.11
	var aims: Array = []
	for r in 2:
		for k in n:
			var i: int = (hand.button + 1 + k) % n
			var s = hand.seats[i]
			if not s.in_hand or s.folded:
				continue
			var d: Dictionary = seats[i]
			var hole: Array = hole_order(s.hole)
			var card := _make_card(hole[r])
			d["cards"].append(card)
			var dest: Vector3 = d["card_pos"][r] + Vector3(0, 0.002 * r, 0)
			var t := _tween_on(card)
			t.tween_interval(delay)
			_fly(t, card, dest, d["yaw"] + (0.06 if r == 0 else -0.06))
			if _is_human_cards(i) and not pkr_own_closed and open_own_3d and not lift_human_cards:
				# kaartcamera: eigen kaarten blijven op het vilt liggen, maar open zodat de camera ze kan lezen
				t.tween_interval(0.12)
				t.tween_property(card, "rotation:z", 0.0, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			elif _is_human_cards(i) and not pkr_own_closed and lift_human_cards:
				# eigen kaarten: optillen naar de speler en omdraaien, groter en goed leesbaar
				var side := -1.0 if r == 0 else 1.0
				var lift := SEAT_CAM_POS + (SEAT_CAM_POS - SEAT_CAM_TARGET).normalized() * (_seat_dolly() - SEAT_CAM_DOLLY) + HUMAN_LIFT + Vector3(side * 0.033, 0.003 * r, 0.0)
				t.tween_interval(0.12)
				t.tween_callback(func(): Audio.event_at(ship, lift, "card_flip", 1.0))
				t.tween_property(card, "rotation:z", 0.0, 0.32).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
				t.parallel().tween_property(card, "position", lift, 0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				t.parallel().tween_property(card, "rotation:x", HUMAN_TILT, 0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				t.parallel().tween_property(card, "rotation:y", -side * 0.07, 0.36)
				t.parallel().tween_property(card, "scale", Vector3.ONE * HUMAN_SCALE, 0.36)
				card.set_meta("lifted", true)
			if i == 0:
				t.tween_callback(func():
					own_dealt += 1
					revealed.emit())
			aims.append([dest, delay])
			delay += step
	if dealer != null:
		dealer.deal(aims)
	for i in n:
		_refresh_seat(i)
	# na het delen: de personages weten waar hun kaarten liggen (een hand erop leggen, zie AvatarActor.set_cards)
	Later.run(self, (delay + 0.45) / maxf(spd(), 0.1), func():
		for i in n:
			var d: Dictionary = seats[i]
			if i == 0 or d["cards"].is_empty() or d["folded"] or not is_instance_valid(d["actor"]):
				continue
			d["actor"].set_cards(d["root"].to_local(ship.to_global((d["card_pos"][0] + d["card_pos"][1]) * 0.5))))
	if director != null:
		director.on_hand_started(hand)
	look_at_event("deal", 0)

func _knock(seat: int) -> void:
	Audio.event_at(ship, _seat_pos(1.0, seats[seat]["theta"], TOP_Y + 0.08), "knock")

## Doet je eigen personage deze handeling met zijn handen? Niet als je ze toch niet ziet, niet in het bovenaanzicht (hij
## buigt dan met zijn hoofd over je kaarten en de uitslag), en niet versneld (het gebaar loopt in zijn eigen tempo en zou
## achterblijven bij het spel).
## Fiches inzetten doet hij niet met de arm: bij de teruggeschoven stoelcamera (4-6 spelers) komt de uitgerekte mouw
## als een grote kegel voor de camera. De eigen inzet schuift zelf van de eigen stapel naar de inzetplek, met het
## bedraglabel pas als hij ligt (review VT-039: herkenbaar vanaf de eigen stoel, bord blijft vrij).
const CHIP_KINDS := ["call", "bet", "raise", "allin", "post_sb", "post_bb"]

func own_gesture(kind := "") -> bool:
	return not CHIP_KINDS.has(kind) and own_body != null and not overview and own_body.hands_seen() and spd() < 1.6

func _on_action(seat: int, entry: Dictionary) -> void:
	_clock_token += 1
	var d: Dictionary = seats[seat]
	if is_instance_valid(d["actor"]) and d["actor"].has_method("finish_events"):
		d["actor"].finish_events()      # een vorig gebaar eerst afmaken, voor de fiches van deze actie klaarstaan
	# actielabel bij de speler: "Call 20", "Raise to 80", "Fold" ... (blijft staan tot de inzetten naar de pot gaan)
	d["action"] = LogText.label(entry["t"], int(entry.get("amount", 0)), int(entry.get("to", 0)))
	d["act_kind"] = entry["t"]
	_last_actor = seat
	_focus_seat = seat
	if plates != null and not entry["t"].begins_with("post_"):
		plates.flash(seat)
	match entry["t"]:
		"allin":
			_hand_allin = true
			if cinema.worth_allin(int(ctrl.disp_bet[seat]), ctrl.pot_display_total(), ctrl.big_blind):
				cinema.request_allin(seat)
			Audio.event("allin_sting")
			if Settings.camera_shake and not Session.no_sway and not cinema.active:
				_shake = 1.0
	# zie je je eigen handen niet (4 spelers of meer), dan bewegen kaarten en fiches zelf: geen gebaar om op te wachten
	var gesture: bool = director != null and director.gestures_on() and d["avatar"].visible and (seat != 0 or own_gesture(entry["t"]))
	var all_in: bool = AllinMoment.is_allin(ctrl, seat, entry)
	var push: bool = all_in and seat == 0 and not gesture and spd() < 6.0      # eigen all-in in de stoelcamera
	var wid := _wait_act(seat, int(entry.get("amount", 0))) if gesture or push else 0
	if entry["t"] == "check":
		_defer(seat, "knock", func(): _act_seen(seat, wid), gesture)
	if entry["t"] == "check" and not gesture:
		_knock(seat)
		Later.run(self, 0.2 / maxf(spd(), 0.1), func(): _knock(seat))
	if entry["t"] == "fold":
		d["folded"] = true
		var cards_away := func():
			if is_instance_valid(d["actor"]):
				d["actor"].set_cards(null)
			if not d["cards"].is_empty():
				Audio.event_at(ship, d["cards"][0].position, "card_muck")
			_muck(d["cards"])
			# de kaarten liggen plat en schuiven weg (_muck)
			Later.run(self, 0.3 / maxf(spd(), 0.1), func(): _act_seen(seat, wid))
		_defer(seat, "fold_push", cards_away, gesture)
	var bet_ev := "chip_call" if entry["t"] == "call" else ("chip_allin" if entry["t"] == "allin" else "chip_bet")
	var bet: int = ctrl.disp_bet[seat]
	d["bet_want"] = bet
	if bet != d["bet"].amount:
		var chips_move := func():
			if d.get("bet_want", 0) != bet:
				return      # inmiddels naar de pot geveegd (of nieuwe hand): niet alsnog een stapel met label neerzetten
			d["bet"].set_amount(bet)
			d["bet"].position = d["stack_pos"]
			if not act_seen(seat, wid):
				d["wait"]["stack"] = 0        # van de stapel, in de hand
				_refresh_seat(seat)
				revealed.emit()
			if gesture and is_instance_valid(d["actor"]) and d["actor"].has_method("grip_point"):
				# de fiches zitten in de hand (of worden met twee handen geschoven) tot het gebaar ze loslaat; het bedrag
				# verschijnt pas als ze op het vilt liggen
				d["bet"].mute_label()
				_hold(seat, d["bet"], "RL" if entry["t"] == "allin" else "R", "chips_release", func():
					var t3 := _tween()
					t3.tween_property(d["bet"], "position", d["bet_pos"], 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
					t3.tween_callback(func():
						_bet_landed(seat, entry, all_in)
						Audio.event_at(ship, d["bet_pos"], bet_ev)
						if d.get("bet_want", 0) == bet:
							d["bet"].set_amount(bet)
						_act_seen(seat, wid, true)))
				return
			# eigen inzet (review VT-039): de fiches schuiven zichtbaar van de eigen stapel naar de eigen inzetplek
			# naast de stoel; het bedrag verschijnt pas als ze liggen, met een korte afremmende beweging
			var own_chip: bool = seat == 0 and CHIP_KINDS.has(entry["t"]) and not all_in
			if own_chip:
				d["bet"].mute_label()
			var move_dur := 0.40 if own_chip else 0.3
			var t2 := _tween()
			if own_chip:
				# review R2-070: de eigen inzet vertrekt met een korte duw-impuls vanaf de eigen stapel: eerst de
				# eerste centimeters langzaam op gang (alsof duim en wijsvinger hem wegduwen), daarna rolt hij
				# uit naar de inzetplek. Geen sprong/teleport. De eigen arm blijft uit de stoelcamera: bij de
				# teruggeschoven camera (4-6 spelers) komt de uitgerekte mouw als een grote kegel voor de lens
				# (VT-039); de golf A-guards (avatar_actor) en own_bet_spot houden rust- en gebaararmen buiten
				# tafel en fiches. De duw-impuls is in stoel- en bovenaanzicht zichtbaar.
				var stack_now: Vector3 = d["bet"].position
				var spur: Vector3 = (d["bet_pos"] - stack_now).normalized() * 0.065
				t2.tween_property(d["bet"], "position", stack_now + spur, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				t2.tween_property(d["bet"], "position", d["bet_pos"], 0.29).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			else:
				t2.tween_property(d["bet"], "position", d["bet_pos"], move_dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_landing(move_dur / maxf(spd(), 0.1), all_in)
			t2.tween_callback(func():
				_bet_landed(seat, entry, all_in)
				Audio.event_at(ship, d["bet_pos"], bet_ev)
				if own_chip and d.get("bet_want", 0) == bet:
					d["bet"].set_amount(bet)
				_act_seen(seat, wid, true))
		if push:
			d["wait"]["stack"] = 0
			moment.push(d, int(entry.get("amount", 0)), func():
				_bet_landed(seat, entry, all_in)
				Audio.event_at(ship, d["bet_pos"], "chip_allin")
				if d.get("bet_want", 0) == bet:
					d["bet"].set_amount(bet)
				_act_seen(seat, wid, true))
		else:
			_defer(seat, "chips_grab", chips_move, gesture)
	_refresh_seat(seat)
	if director != null:
		director.on_action(seat, entry)
	# camera-director: check (knokkeltik), bet/call/raise (fiches naar de pot), fold (kaarten naar de muck)
	match entry["t"]:
		"check": look_at_event("check", seat)
		"fold": look_at_event("fold", seat)
		"call": look_at_event("call", seat)
		"bet", "raise", "allin": look_at_event("bet", seat)
	if all_in:
		moment.react(seat)

var _rest_until := 0.0         # tot dan (_t) blijven de inzetten op het vilt liggen, zie BetRest

## Over `secs` ligt er een inzet op het vilt: vanaf dan hoort hij even te blijven liggen.
func _landing(secs: float, all_in: bool) -> void:
	_rest_until = maxf(_rest_until, _t + secs + (Stakes.secs(BetRest.REST, BetRest.REST_ALLIN, ctrl.stakes) if all_in else BetRest.REST) / maxf(spd(), 0.1))

func _bet_landed(seat: int, entry: Dictionary, all_in: bool) -> void:
	_landing(0.0, all_in)
	if all_in and ctrl.hand != null:
		moment.landed(seat, maxi(int(entry.get("amount", 0)), int(ctrl.disp_bet[seat])))      # wat er nu voor hem ligt

## Hoe lang (s) de inzetten nog moeten blijven liggen voor de dealer ze mag verzamelen; <= 0 = nu (zie BetRest).
## Is het all-in-shot in beeld, dan telt dat eerst: de fiches liggen buiten beeld en er gaat nog geen hand open. Versneld
## (na een eigen fold) wacht hij alleen daarop.
func bet_rest_left() -> float:
	if cinema != null and cinema.allin_shot():
		cinema.next_player(-1)      # er komt geen volgende beurt: rond af zodra het minimum om is
		return BetRest.REST
	if ctrl.ff_mult > 1.0:
		return 0.0
	for d in seats:
		if d.has("defer_chips_grab") or (d.has("hold") and d["hold"]["node"] == d["bet"]) or int(d.get("wait", {}).get("bet", 0)) > 0:
			return BetRest.REST
	return _rest_until - _t

## Voert `fn` uit als het gebaar de gebeurtenis `kind` meldt (of na een korte reservetijd, of meteen zonder gebaar).
func _defer(seat: int, kind: String, fn: Callable, gesture: bool) -> void:
	if not gesture:
		fn.call()
		return
	var d: Dictionary = seats[seat]
	d["defer_" + kind] = fn
	Later.run(self, 1.6 / maxf(spd(), 0.1), func():
		if d.has("defer_" + kind) and d["defer_" + kind] == fn:
			d.erase("defer_" + kind)
			fn.call())


## Fiches in de hand: `node` volgt vanaf nu de hand(en) van het personage (mode "R": in de rechterhand, "RL": met
## twee handen vooruit geschoven, "rake": voor de handen uit naar de speler toe geharkt) tot het gebaar `end_event`
## meldt; dan `on_release`. Valt het gebaar weg, dan na een reservetijd toch loslaten.
func _hold(seat: int, node: Node3D, mode: String, end_event: String, on_release: Callable) -> void:
	var d: Dictionary = seats[seat]
	if d.has("hold"):
		_release_hold(seat)
	var h := {"node": node, "mode": mode, "end": end_event, "fn": on_release}
	d["hold"] = h
	Later.run(self, 2.6 / maxf(spd(), 0.1), func():
		if d.get("hold") == h:
			_release_hold(seat))

func _release_hold(seat: int) -> void:
	var d: Dictionary = seats[seat]
	if not d.has("hold"):
		return
	var h: Dictionary = d["hold"]
	d.erase("hold")
	var fn: Callable = h["fn"]
	if fn.is_valid():
		fn.call()

func _update_holds() -> void:
	for d in seats:
		if not d.has("hold"):
			continue
		var h: Dictionary = d["hold"]
		var a = d["actor"]
		# eerst controleren: een vrijgegeven knooppunt (bv. een uitbetaalde pot bij een nieuwe hand) mag niet in een getypeerde variabele
		if not is_instance_valid(h["node"]) or not is_instance_valid(a):
			d.erase("hold")
			continue
		var root: Node3D = d["root"]
		var node: Node3D = h["node"]
		var fwd: Vector3 = root.transform.basis * Vector3(0, 0, -1)
		var p: Vector3
		match h["mode"]:
			"R":
				p = ship.to_local(a.grip_point("R"))
				p.y = maxf(TOP_Y, p.y - 0.03)
			"RL":
				p = ship.to_local((a.grip_point("R") + a.grip_point("L")) * 0.5) + fwd * 0.06
				p.y = TOP_Y
			_:
				p = ship.to_local((a.grip_point("R") + a.grip_point("L")) * 0.5) - fwd * 0.05
				p.y = TOP_Y
		node.position = p
var _fiddle_next_ms := 0

func _on_gesture_event(seat: int, kind: String) -> void:
	var d: Dictionary = seats[seat]
	if d.has("hold") and d["hold"]["end"] == kind:
		_release_hold(seat)
	var key := "defer_" + kind
	if d.has(key):
		var fn: Callable = d[key]
		d.erase(key)
		fn.call()
	if kind == "knock":
		_knock(seat)
	elif kind == "chip_fiddle":
		# fichetikjes zijn sfeer: niet te vaak (min. 1,6 s tussen twee) en tijdens spraak nog veel zeldzamer (4 s)
		var now := Time.get_ticks_msec()
		var talking: bool = voices != null and voices.busy()
		if now >= _fiddle_next_ms:
			_fiddle_next_ms = now + int((4000.0 if talking else 1600.0) / maxf(spd(), 0.1))
			Audio.event_at(ship, d["stack_pos"], "chip_fiddle")
	# eigen kaarten (die hangen bij de camera) en een hand die al open ligt tilt niemand meer op
	var own_lifted: bool = d.get("shown", false) or (not d["cards"].is_empty() and d["cards"][0].has_meta("lifted"))
	if kind == "peek_lift" and not d["cards"].is_empty() and not d["folded"] and not own_lifted:
		var c = d["cards"][0]
		var t := create_tween().set_parallel(true)
		t.tween_property(c, "rotation:x", -0.5, 0.35).set_trans(Tween.TRANS_SINE)
		t.tween_property(c, "position:y", c.position.y + 0.012, 0.35)
	elif kind == "peek_drop" and not d["cards"].is_empty() and not d["folded"] and not own_lifted:
		var c2 = d["cards"][0]
		var t3 := create_tween().set_parallel(true)
		t3.tween_property(c2, "rotation:x", 0.0, 0.3).set_trans(Tween.TRANS_SINE)
		t3.tween_property(c2, "position:y", TOP_Y + 0.002, 0.3)

## Lopende fiche-beweging van een inzet stoppen: een uitgestelde "fiches pakken" en fiches die nog in de hand zitten.
func _drop_bet_motion(d: Dictionary) -> void:
	d.erase("defer_chips_grab")
	AllinMoment.drop(d)
	if d.has("hold") and d["hold"]["node"] == d["bet"]:
		d.erase("hold")
	if int(d.get("wait", {}).get("bet", 0)) > 0:
		if d.has("defer_fold_push"):
			d["wait"]["bet"] = 0      # vlot gefold: de fiches gaan mee naar de pot, maar zijn kaarten liggen er nog
			d["wait"]["stack"] = 0
		else:
			d.erase("wait")       # de fiches gaan nu met het vegen mee naar de pot
		revealed.emit()

func _on_swept() -> void:
	var any := false
	var moves: Array = []          # [stapel, stoel]: na het reiken van de dealer naar de pot schuiven
	for i in seats.size():
		# nieuwe inzetronde: labels weg, behalve all-in en fold (die blijven de hele hand gelden)
		if not seats[i].get("act_kind", "") in ["allin", "fold"]:
			seats[i]["action"] = ""
			seats[i]["act_kind"] = ""
		var bs = seats[i]["bet"]
		# een inzet die nog in de hand zit (gebaar) of nog moet landen: nu met het juiste bedrag mee naar de pot;
		# anders zet het uitgestelde gebaar de stapel (met 3D-label) na het vegen alsnog bij de speler neer
		var want: int = seats[i].get("bet_want", 0)
		var pending: bool = seats[i].has("defer_chips_grab") or (seats[i].has("hold") and seats[i]["hold"]["node"] == bs)
		_drop_bet_motion(seats[i])
		seats[i]["bet_want"] = 0
		if pending and want > 0:
			if bs.amount == 0:
				bs.position = seats[i]["bet_pos"]
			bs.set_amount(want)
		if bs.amount > 0:
			any = true
			bs.mute_label()      # het bedrag gaat naar de pot (HUD): label weg zodra de fiches gaan schuiven
			moves.append([bs, i])
	var slide := func():
		for mv in moves:
			var bs2 = mv[0]
			var si: int = mv[1]
			if not is_instance_valid(bs2) or bs2.amount == 0:
				continue
			var t := _tween()
			t.tween_property(bs2, "position", POT_POS, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
			t.tween_callback(func():
				bs2.set_amount(0)
				bs2.position = seats[si]["bet_pos"]
				pot_stack.set_amount(ctrl.disp_pot))
		if not moves.is_empty():
			Audio.event_at(ship, POT_POS, "chip_sweep")
	if any and show_dealer and dealer != null and dealer.gestures_on():
		# de dealer reikt zijwaarts naar de inzetten, verzamelt ze tussen de handen en haalt ze dan naar de pot
		# (review R2-055: geen kom rond lege ruimte; verre inzetten schuiven eerst naar het verzamelpunt)
		var pts: Array = []
		for mv in moves:
			pts.append(mv[0].position)
		dealer.sweep(pts)
		var gps: Array = dealer.sweep_gather_points()
		var gather := func():
			for mv in moves:
				var bs2 = mv[0]
				if not is_instance_valid(bs2) or bs2.amount == 0:
					continue
				var a: Vector3 = gps[0]
				var b: Vector3 = gps[1]
				var gp: Vector3 = a if bs2.position.distance_to(a) <= bs2.position.distance_to(b) else b
				var tg := _tween()
				tg.tween_property(bs2, "position", Vector3(gp.x, bs2.position.y, gp.z), 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		dealer.when("sweep_gather", gather, 0.78)
		dealer.when("sweep_pull", slide, 1.05)
	else:
		if any and dealer != null:
			var pts0: Array = []
			for mv in moves:
				pts0.append(mv[0].position)
			dealer.sweep(pts0)
		slide.call()
	if moves.is_empty() and ctrl.disp_pot > 0 and pot_stack.amount == 0:
		pot_stack.set_amount(ctrl.disp_pot)
	# terug midden in een straat (LAN): wat er deze straat al ingezet is, ligt nog voor de spelers
	for i in seats.size():
		var still: int = ctrl.disp_bet[i] if i < ctrl.disp_bet.size() else 0
		if still > 0:
			seats[i]["bet_want"] = still
			seats[i]["bet"].position = seats[i]["bet_pos"]
			seats[i]["bet"].set_amount(still)
	for i in seats.size():
		_refresh_seat(i)

## Is er na deze straat nog te bieden? Nee als hooguit een speler nog fiches heeft (volgens de getoonde stapels).
func _is_runout() -> bool:
	if not _hand_allin or ctrl.hand == null:
		return false
	var live := 0
	var with_chips := 0
	for i in seats.size():
		if seats[i]["folded"] or seats[i]["cards"].is_empty():
			continue
		live += 1
		if ctrl.disp_stack[i] > 0:
			with_chips += 1
	return live >= 2 and with_chips <= 1

## Vlucht van een bordkaart (review R2-056): de kaart glijdt laag van de hand naar het vilt, draait pas laat om zijn
## lange rand (rotatie.z) en heeft een kort contactmoment bij landing. w 0..1 -> [positie, rotatie].
static func board_flight(from: Vector3, dest: Vector3, w: float, yaw0: float, tilt: float) -> Array:
	var e := 1.0 - pow(1.0 - w, 2.2)
	var p: Vector3 = from.lerp(dest, e)
	# meteen dalen naar viltniveau, dan laag blijven (kleine boog, geen zwevende deur)
	var h := maxf(from.y - dest.y, 0.0) * (1.0 - smoothstep(0.0, 0.4, w)) + sin(w * PI) * 0.010 * (1.0 - w)
	p.y = dest.y + maxf(h, 0.0)
	var flip := smoothstep(0.62, 0.98, w)
	var rot := Vector3(tilt * smoothstep(0.55, 0.95, w), lerp_angle(yaw0, 0.0, e), PI * (1.0 - flip))
	return [p, rot]

func _on_board(_phase: int, cards: Array) -> void:
	board_expected += cards.size()
	look_at_event(["flop", "turn", "river"][clampi(_phase, 0, 2)], 0)
	if director != null:
		director.on_board(_phase, cards)
	if _is_runout():
		auto_overview("runout")
		_flatten_own_cards()
	# met dealergebaren: eerst een kaart branden (dicht naar de muck), dan de bordkaarten één voor één uit de hand
	var by_hand: bool = dealer != null and dealer.gestures_on()
	# zonder dealer (PKR-stand, kaarten uit de schoen): korte aanloop + iets rustiger spreiding, zodat er tussen
	# twee straten nog een adempauze zit (zelfde tempo als met dealerhand)
	var delay := 0.5 if by_hand else 0.42
	var dests: Array = []
	if by_hand:
		var burn := _make_card(-1)
		burn.set_meta("burn", true)
		burn.set_muck(1.0)
		board_cards.append(burn)       # ruimt _clear_hand mee op (card = -1 telt niet mee in _board_ints)
		var bdest := _muck_dest(_muck_n)
		_muck_n += 1
		var bt := _tween_on(burn)
		bt.tween_interval(0.22)
		_fly(bt, burn, bdest, MUCK_YAW + randf_range(-0.12, 0.12), 0.22, 0.02, "card_muck")
	for c in cards:
		var idx := _board_count()
		var card := _make_card(c)
		board_cards.append(card)
		card.scale = Vector3.ONE * _board_scale()
		var dest := _board_dest(idx)
		var t := _tween_on(card)
		t.tween_interval(delay)
		t.tween_callback(func():
			if show_dealer and dealer != null:
				card.position = dealer.card_origin()
			card.visible = true
			card.set_meta("from", card.position))
		# De kaart komt uit de hand van de dealer en draait tijdens die worp open; hij draait niet pas na het
		# landen zelfstandig om op het vilt (review VT-037). Review R2-056: hij glijdt laag over het vilt en
		# draait pas laat om zijn lange rand (kort contactmoment), niet als een rechtopstaande deur halverwege de worp.
		var y0 := randf_range(-0.35, 0.35)
		var tilt: float = BOARD_OV_TILT if overview else 0.0
		t.tween_method(func(w: float):
			var f: Array = board_flight(card.get_meta("from", dest), dest, w, y0, tilt)
			card.position = f[0]
			card.rotation = f[1], 0.0, 1.0, 0.42)
		t.tween_callback(func():
			card.position = dest
			card.rotation = Vector3(tilt, 0.0, 0.0)
			Audio.event_at(ship, dest, "card_flip")
			board_open += 1
			revealed.emit())
		dests.append([dest, delay])
		delay += 0.24 if by_hand else 0.24
	if by_hand:
		dealer.board(dests)

## Aantal open bordkaarten (zonder de gebrande kaarten).
func _board_count() -> int:
	var n := 0
	for c in board_cards:
		if not c.has_meta("burn"):
			n += 1
	return n

func _on_turn_started(seat: int, is_human: bool, secs: float) -> void:
	_clock_token += 1   # een nieuwe beurt (of handeling) stopt de waarschuwing van de vorige
	cinema.next_player(seat)      # een all-in-shot maakt eerst zijn minimum af (overslaan kan altijd)
	_turn_seat = seat; yacht.set_active_seat(seats[seat]["root"])   # subtiele spot op de speler aan de beurt (yacht.gd)
	_focus_seat = seat
	_refresh_seat(seat)
	if is_human and ctrl.human_controlled:
		Audio.event("turn_cue")
		_watch_turn_clock(secs)
	if director != null:
		director.on_turn_started(seat, is_human)
	look_at_event("turn_own" if seat == 0 else "turn_other", seat)
	if director != null:
		# bots twijfelen af en toe even en spelen met hun fiches
		var d: Dictionary = seats[seat]
		if not is_human and is_bot_seat(seat) and director.gestures_on() and d["avatar"].visible and randf() < 0.3:
			Later.run(self, 0.2 / maxf(spd(), 0.1), func():
				if _turn_seat == seat and is_instance_valid(d["actor"]) and not d["actor"].hands_busy():
					d["actor"].gesture_fiddle(d["root"].to_local(ship.to_global(d["stack_pos"]))))

## Stack zoals hij nu getoond wordt: tijdens de uitbetaling de optellende tussenstand, anders de echte stack.
func shown_stack(i: int) -> int:
	if i < 0 or i >= seats.size():
		return 0
	# eigen saldo: tijdens de uitbetaling meteen de definitieve stand, niet de tussenstand van de teller (review VT-007)
	if seats[i].get("stack_lock", false) and ctrl.get("human_controlled") == true and ctrl.get("human_seat") != null and int(ctrl.human_seat) == i:
		return int(ctrl.disp_stack[i])
	return int(seats[i].get("plate_stack", _table_stack(i)))

## De inzet van een stoel die al op het vilt ligt.
func shown_bet(i: int) -> int:
	if i < 0 or i >= seats.size() or i >= ctrl.disp_bet.size():
		return 0
	var w: Dictionary = seats[i].get("wait", {})
	var pending: int = int(w.get("bet", 0)) if int(w.get("stack", 0)) > 0 else 0
	return maxi(int(ctrl.disp_bet[i]) - pending, 0)

## Is er nog iets te zien of te horen van de vorige handeling of van de dealer: een stem, het gebaar van wie net iets
## deed, de dealer die deelt/veegt/bordkaarten legt, of fiches die nog in de hand zitten? Het spel wacht hierop
## (TableController._settle), zodat handelingen niet door elkaar lopen.
## Heeft de dealer nog bordkaarten of een melding te zeggen? Het bord wacht hierop (TableController).
func dealer_voice_pending() -> bool:
	return voices != null and voices.dealer_pending()

func presentation_busy() -> bool:
	if cinema != null and cinema.holding():
		return true      # het gezicht van wie all-in ging is nog maar net in beeld
	if voices != null and voices.busy():
		return true
	if win_chips != null and win_chips.busy():
		return true      # de pot gaat nog naar de winnaar(s)
	if dealer != null and dealer.actor != null and is_instance_valid(dealer.actor) and dealer.actor.busy():
		return true
	if _last_actor >= 0 and _last_actor < seats.size():
		var d: Dictionary = seats[_last_actor]
		# het gebaar zelf hoeft niet helemaal terug in rust te zijn: alleen tot de fiches/kaarten zijn losgelaten
		if d.has("defer_chips_grab") or d.has("defer_fold_push") or d.has("hold"):
			return true
	return false

var _last_actor := -1

func _on_turn_ended(seat: int) -> void:
	_turn_seat = -1; yacht.set_active_seat(null)
	if director != null:
		director.on_turn_ended(seat)
	_refresh_seat(seat)

func _board_ints() -> Array:
	var out: Array = []
	for c in board_cards:
		if c.card >= 0:
			out.append(c.card)
	return out

var _last_reveal_order: Array = []
## Volgorde waarin de handen bij de showdown open gaan (laatste agressor eerst, met de klok mee); voor de
## reveal-beat van de camera-director.
func showdown_order() -> Array:
	return _last_reveal_order.duplicate()

func _on_showdown(hands: Dictionary) -> void:
	_last_reveal_order = hands.keys() if hands is Dictionary else []
	if director != null:
		director.on_showdown(hands)
	look_at_event("showdown", 0)
	auto_overview("showdown")
	var board := _board_ints()
	var k := 0
	var show_rate: float = ctrl.show_rate if "show_rate" in ctrl else 1.0
	# handnamen van alle handen samen: met kicker als twee handen anders dezelfde naam hebben
	var hand_names: Dictionary = Runout.names(hands, board)
	if board.size() < 5:
		_start_close(hands)
	# De handen staan in showvolgorde (laatste agressor eerst, met de klok mee): één voor één omdraaien, met de handnaam
	# op het moment dat de hand open gaat. Hand voor hand een vaste tik (Showdown.STEP), zodat je elke hand kunt lezen.
	for i in hands:
		var cards: Array = seats[i]["cards"]
		seats[i]["shown"] = true
		if i != 0 and is_instance_valid(seats[i]["actor"]):
			seats[i]["actor"].set_cards(null)      # handen van de kaarten af
		var at: float = (0.2 + k * Showdown.STEP) * show_rate
		# netwerk: de kaarten komen pas bij de showdown binnen; zet ze in dezelfde leesvolgorde (hoogste links)
		var shown_hole: Array = hole_order(hands[i]) if hands.has(i) else []
		for j in cards.size():
			var c = cards[j]
			if c.card < 0 and j < shown_hole.size():
				c.set_card(shown_hole[j])
			if c.has_meta("lifted"):
				continue
			var t := _tween_on(c)
			t.tween_interval(at + j * 0.1)
			t.tween_callback(func(): Audio.event_at(ship, c.position, "card_flip", -1.0))
			t.tween_property(c, "rotation:z", 0.0, 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			t.parallel().tween_property(c, "position:y", TOP_Y + 0.03, 0.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			t.tween_property(c, "position:y", TOP_Y + 0.002 + 0.002 * j, 0.2)
			if overview:
				_present_step(t, c, i, j)
		var open_seat: int = i
		var to := _tween_on(self)
		to.tween_interval(at + 0.4)
		to.tween_callback(func():
			_hands_open[open_seat] = true
			revealed.emit())
		if board.size() >= 3:
			hand_texts[i] = hand_names.get(i, "")
			var seat: int = i
			var tt := _tween_on(self)
			tt.tween_interval(at + 0.35)
			tt.tween_callback(func():
				if seat < seats.size():
					seats[seat]["action"] = hand_texts.get(seat, "")
					seats[seat]["act_kind"] = "show"
					_refresh_seat(seat))
		k += 1
	_flatten_own_cards()

## Open kaarten bij het bovenaanzicht: groter, rechtop voor de camera (niet meer gedraaid naar de stoel) en licht naar
## de camera gekanteld, zodat ze van bovenaf leesbaar zijn.
const SHOW_SCALE := 1.45
const SHOW_TILT := 0.45
func _present_step(t: Tween, c: Node3D, seat: int, j: int) -> void:
	var d: Dictionary = seats[seat]
	var mid := _show_spot(seat)
	# review C85: een gekantelde kaart zakt met zijn onderrand anders door het vilt; til hem over de volle hoogte van de kanteling
	var tilt_lift := sin(SHOW_TILT) * Dims.CARD_SIZE.y * 0.5 * SHOW_SCALE
	var dest := Vector3(mid.x + (j - 0.5) * 0.085, TOP_Y + 0.004 + tilt_lift + 0.002 * j, mid.z)
	t.tween_property(c, "position", dest, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(c, "rotation", Vector3(SHOW_TILT, (j - 0.5) * 0.06, 0.0), 0.35)
	t.parallel().tween_property(c, "scale", Vector3.ONE * SHOW_SCALE, 0.35)

## Eigen opgetilde kaarten (hangen bij de stoelcamera) bij het bovenaanzicht net zo neerleggen als de rest.
func _flatten_own_cards() -> void:
	if not overview:
		return
	var d: Dictionary = seats[0]
	for r in d["cards"].size():
		var c = d["cards"][r]
		if not c.has_meta("lifted"):
			continue
		c.remove_meta("lifted")
		_present_step(_tween_on(c), c, 0, r)

## R2-040: welke kaarten van de winnende vijf horen bij een groep (paar/drie/vier) en welke zijn de rustigere
## kicker(s)? Geeft {kaart: gloedfactor}: gegroepeerde kaarten 1,0, losse kickers 0,48; bij straat/flush/hoog
## (geen groepen) allemaal 0,9. Zo licht de goudmarkering op het vilt de paren sterker op dan de kicker.
static func five_glow(five: Array) -> Dictionary:
	var cnt := {}
	for c in five:
		if int(c) < 0:
			continue
		var r: int = int(c) % 13 + 2
		cnt[r] = int(cnt.get(r, 0)) + 1
	var has_group := false
	for r in cnt:
		if int(cnt[r]) >= 2:
			has_group = true
	var out := {}
	for c in five:
		if int(c) < 0:
			out[c] = 0.8
			continue
		var r2: int = int(c) % 13 + 2
		out[c] = (1.0 if int(cnt[r2]) >= 2 else 0.48) if has_group else 0.9
	return out

## Winnende vijf kaarten (van alle winnaars bij de showdown) laten oplichten; de rest iets dimmen. R2-040: de vijf
## blijven bij elkaar horen (de winnaar zijn hole cards doen mee) en zijn gegroepeerd: paren/drie/vier branden
## sterker dan de losse kicker, die rustiger oplicht en minder optilt.
func _highlight_winners(winners: Array) -> void:
	var board := _board_ints()
	var holes := {}
	for i in winners:
		var hole: Array = []
		for c in seats[i]["cards"]:
			hole.append(c.card)
		holes[i] = hole
	var fives := Showdown.winning_fives(holes, board, winners)
	var lit_board := Showdown.lit_board(fives, board)
	var board_glow := {}
	var seat_glow := {}
	for i in fives:
		var sg: Dictionary = five_glow(fives[i])
		seat_glow[i] = sg
		for c in fives[i]:
			board_glow[c] = maxf(float(board_glow.get(c, 0.0)), float(sg.get(c, 0.9)))
	var lit: Array = []
	for c in board_cards:
		lit.append([c, lit_board.has(c.card), float(board_glow.get(c.card, 1.0))])
	for i in seats.size():
		if seats[i]["folded"]:
			continue
		for c in seats[i]["cards"]:
			if c.visible and c.is_open():
				var on_hole: bool = seat_glow.has(i) and (seat_glow[i] as Dictionary).has(c.card)
				lit.append([c, on_hole, float((seat_glow[i] as Dictionary).get(c.card, 1.0)) if on_hole else 1.0])
	for pair in lit:
		var c = pair[0]
		var on: bool = pair[1]
		var k: float = pair[2]
		var t := _tween_on(c)
		if on:
			_win_cards.append(c)
			t.tween_method(func(g: float): c.set_glow(g), 0.0, k, 0.5).set_trans(Tween.TRANS_SINE)
			if not c.has_meta("lifted"):
				# gegroepeerde kaarten (k = 1) tillen iets meer op dan de rustige kicker (k = 0,48)
				t.parallel().tween_property(c, "position:y", c.position.y + 0.010 + 0.010 * k, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
				if board_cards.has(c):
					t.parallel().tween_property(c, "position:z", c.position.z + 0.012 + 0.013 * k, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			t.tween_method(func(g: float): c.set_dim(g), 0.0, 1.0, 0.5)

var _win_text := {}            # stoel -> "wins X", getoond zodra de fiches van die stoel binnenkomen
var _result_ms := 0           # tijdstip van de uitslag (voor de tempolog)

func _show_win_text(i: int) -> void:
	if ctrl.get("log_tempo") == true and _win_text.has(i):
		GameLog.info("PAYOUT stoel %d: getal begint %.2f s na de uitslag" % [i, (Time.get_ticks_msec() - _result_ms) / 1000.0])
	if _win_text.has(i) and i < seats.size():
		seats[i]["action"] = _win_text[i]
		seats[i]["act_kind"] = "win" if seats[i].get("won", false) else "refund"
		_win_text.erase(i)
		_refresh_seat(i)
		revealed.emit()

func _on_hand_finished(result: Dictionary) -> void:
	_result_ms = Time.get_ticks_msec()
	runout.finish()
	reward.prepare(result)
	if director != null:
		director.on_hand_finished(result)
	var payouts: Array = result["payouts"]
	# winst is wat je echt wint; een niet-gecallde inzet die terugkomt (refunds) telt voor de stack, niet als winst
	var won := Winnings.won(result)
	var refunds := Winnings.refunds(result)
	var showdown: bool = result.get("showdown", false)
	var winners: Array = []
	for i in payouts.size():
		if won[i] > 0:
			winners.append(i)
	if showdown:
		_highlight_winners(winners)
	pot_stack.set_amount(0)
	# pot naar de winnaar(s): even wachten zodat de winnende kaarten gezien worden; dan schuift de dealer elke pot naar
	# zijn winnaar(s) en springen de fiches op de stack (WinChips: zijpotten en gedeelde potten als eigen stromen)
	var wait: float = WinChips.SHOW_WAIT if showdown else WinChips.FOLD_WAIT
	var shuffle_at := WinChips.shuffle_at(WinChips.streams(result), showdown)
	_win_text.clear()
	win_chips.start(result, wait)
	for i in winners:
		seats[i]["won"] = true
		# "wins X" verschijnt pas als de eerste fiches op de stack springen (WinChips.first_payout): tot dan staat er nog
		# de oude stack, en "wins 2.185" naast "0" lijkt een fout
		_win_text[i] = tr("wins %s") % ChipStack.format_amount(won[i])
		seats[i]["act_kind"] = "win"
		if not win_chips.has_work_for(i):
			_show_win_text(i)
	for i in refunds.size():
		if refunds[i] > 0 and not winners.has(i):
			_win_text[i] = tr("returned %s") % ChipStack.format_amount(refunds[i])
			if not win_chips.has_work_for(i):
				_show_win_text(i)
	for i in seats.size():
		_refresh_seat(i)
	if ctrl.human_controlled and won.size() > ctrl.human_seat and won[ctrl.human_seat] > 0:
		Later.run(self, (wait + 0.3) / maxf(spd(), 0.1), func(): Audio.event("win"))
	# dealer schudt alvast voor de volgende hand (na het laatste schuifgebaar)
	Later.run(self, shuffle_at / maxf(spd(), 0.1), func():
		if is_inside_tree():
			Audio.event_at(ship, DECK_POS, "shuffle")
			# het schudgebaar mag de volgende hand niet ophouden: alleen als het voor die tijd klaar is
			var pause = ctrl.get("hand_pause")
			var moment = get("reward")      # RewardMoment (grote pot): dan is er tijd genoeg
			if dealer != null and ((moment != null and moment.running) or DealerScript.shuffle_fits(shuffle_at, float(pause) if pause != null else 3.0)):
				dealer.shuffle())
	var best := 0
	for i in won.size():
		if won[i] > won[best]:
			best = i
	# R2-078: het gezicht van de winnaar bij de uitslag in kader. In de stoelcamera kijkt de aandacht naar de winnaar
	# (behalve bij eigen first-person winst: dan blijft de camera recht vooruit); in het bovenaanzicht/close-runout
	# nemen we zijn kruin/hoofd mee in de kadrering, zodat de vijf bordkaarten binnen CLOSE_SAFE leesbaar blijven.
	if best < seats.size() and best < won.size() and won[best] > 0:
		_focus_seat = best
		look_at_event("win", best)
	if _close_to and not winners.is_empty():
		var extra: Array = winner_frame_points(winners)
		if not extra.is_empty():
			_close_pts.append_array(extra)
			_close_for = Vector2.ZERO      # kadrering opnieuw berekenen met het gezicht erbij
	reward.start(result)
	if not reward.running and won[best] > 0 and not showdown and float(ctrl.get("ff_mult") if ctrl.get("ff_mult") != null else 1.0) <= 1.0:
		cinema.request_win(best, won[best])


## Winnaar harkt de pot (`share`, ligt voor hem) met beide handen naar zijn stapel. `on_done(share)`: wat er daarna met
## de fiches gebeurt (WinChips: ze springen op de stack); zonder: de stapel zakt weg (testgebaar --gesture rake).
func _rake(seat: int, share: Node3D, on_done := Callable(), at := Vector3.INF, release_after := -1.0) -> void:
	var d: Dictionary = seats[seat]
	var a = d["actor"]
	var fired := [false]
	var ref: WeakRef = weakref(share)          # de stapel kan al weg zijn: een lambda mag hem dan niet zelf vasthouden
	var done := func():
		if fired[0]:
			return
		fired[0] = true
		if on_done.is_valid():
			on_done.call()
			return
		var pile: Node3D = ref.get_ref()
		if pile == null:
			return
		Audio.play_at(ship, d["stack_pos"], "chip_stack", -6.0)
		var t := _tween_on(pile)
		t.tween_property(pile, "scale", Vector3(1, 0.2, 1), 0.15)
		t.tween_callback(pile.queue_free)
	if not is_instance_valid(a) or not is_instance_valid(share):
		done.call()
		return
	var root: Node3D = d["root"]
	var pile_at: Vector3 = share.position if at == Vector3.INF else at
	a.gesture_collect(root.to_local(ship.to_global(pile_at)), root.to_local(ship.to_global(d["stack_pos"])))
	_defer(seat, "rake_grab", func():
		var pile: Node3D = ref.get_ref()
		if pile == null:
			done.call()
			return
		_hold(seat, pile, "rake", "rake_end", done)
		# de fiches vertrekken al tijdens het harken (release_after >= 0), niet pas als de handen klaar zijn
		if release_after >= 0.0:
			Later.run(self, release_after / maxf(spd(), 0.1), done), true)
func _cam_flags(_is_overview: bool) -> void:
	own_body.refresh()
	_refresh_seat(0)

## Welk deel van het eigen personage te zien is, is veranderd (OwnBody): naamplaatje mee.
func own_body_changed() -> void:
	if is_inside_tree():
		_refresh_seat(0)

func yacht_quality() -> int:
	return Graphics.current

## Testmodus (--gesture bet|allin|rake): iedereen behalve stoel 0 doet het gebaar, met echte fiches in de hand.
func demo_gesture(kind: String) -> void:
	if kind in ["stack", "riffle", "view"]:
		# idle-leven (avatar_idle.gd): fiches stapelen of schudden, naar het uitzicht kijken
		for i in range(1, seats.size()):
			var a = seats[i]["actor"]
			if not is_instance_valid(a) or not seats[i]["avatar"].visible:
				continue
			var st: Vector3 = seats[i]["root"].to_local(ship.to_global(seats[i]["stack_pos"]))
			a.stack_local = st
			match kind:
				"stack": a.gesture_stack(st)
				"riffle": a.gesture_riffle(st)
				"view": a.look_out(1.0 if i % 2 == 0 else -1.0, 6.0)
		return
	if kind == "drink":
		for i in range(1, seats.size()):
			if is_instance_valid(seats[i]["actor"]) and seats[i]["avatar"].visible:
				seats[i]["actor"].gesture_drink()
		return
	for i in range(1, seats.size()):
		var d: Dictionary = seats[i]
		var a = d["actor"]
		if not is_instance_valid(a) or not d["avatar"].visible:
			continue
		var root: Node3D = d["root"]
		var stack_l: Vector3 = root.to_local(ship.to_global(d["stack_pos"]))
		var bet_l: Vector3 = root.to_local(ship.to_global(d["bet_pos"]))
		var chips := ChipStack.new(false)
		chips.pile = kind != "bet"
		chips.set_amount(600 if kind != "bet" else 75)
		ship.add_child(chips)
		var si := i
		if kind == "rake":
			chips.position = d["bet_pos"]
			_rake(si, chips)
			continue
		chips.visible = false
		d["defer_chips_grab"] = func():
			chips.visible = true
			_hold(si, chips, "RL" if kind == "allin" else "R", "chips_release", func():
				var t := _tween_on(chips)
				t.tween_property(chips, "position", d["bet_pos"], 0.12)
				t.tween_interval(1.5)
				t.tween_callback(chips.queue_free))
		if kind == "allin":
			a.gesture_allin(stack_l, bet_l)
		else:
			a.gesture_bet(stack_l, bet_l)


## Stoelcamera iets naar achteren langs de kijkrichting (lokale +z), zodat de HUD (pot bovenin, eigen kaarten onderin)
## geen hoofd van de overbuur en geen bordkaarten bedekt. Bij bredere schermen wordt de verticale beeldhoek kleiner
## (CAM_MAX_HFOV); dan schuift de camera zo ver terug dat de overbuur even groot blijft als bij 16:9.
const SEAT_CAM_DOLLY := 0.16
func cam_dolly() -> float:
	if (cinema != null and cinema.active) or debug_pose != null:
		return 0.0
	if overview:
		return overview_frame().x
	return _seat_dolly()

## Zo ver (m) staat de stoelcamera nu achter de eigen ogen.
func seat_cam_back() -> float:
	return _seat_dolly() + _attn.z

## Terugschuif van de stoelcamera (m), ook als er net een shot of het bovenaanzicht in beeld is.
func _seat_dolly() -> float:
	var t := tan(deg_to_rad(SEAT_CAM_FOV) * 0.5)
	var t2 := tan(deg_to_rad(fov_for_aspect()) * 0.5)
	var dist := 2.0 * (B + SEAT_RIM) + SEAT_CAM_BACK     # ongeveer tot de overbuur
	var back := SEAT_CAM_DOLLY + maxf(0.0, dist * (t / maxf(t2, 0.01) - 1.0))
	return back + _fit_back(back)

## Zo ver moet de stoelcamera daarbovenop nog terug tot iedereen in beeld past (verandert alleen met de beeldverhouding).
var _fit := Vector2(-1.0, 0.0)     # [beeldverhouding, terugschuif]
func _fit_back(dolly: float) -> float:
	var sz := get_viewport().get_visible_rect().size
	var aspect := sz.x / maxf(sz.y, 1.0)
	if not is_equal_approx(aspect, _fit.x) and seats.size() > 1:
		var dir := (SEAT_CAM_POS - SEAT_CAM_TARGET).normalized()
		var heads: Array = []
		# bij 2/3 spelers zitten de tegenstanders ver tegenover de speler: het oude, ruime beeld blijft (eigen stapel
		# vrij van het kaartpaneel); vanaf 4 spelers ook de uiterste schouders/achterover-punten meenemen (VT-084)
		var wide := seats.size() >= 4
		for i in range(1, seats.size()):
			for p in attn_points(seats[i]["root"].transform).slice(0, 8 if wide else 3):
				heads.append(p[0])
		_fit = Vector2(aspect, SeatCam.fit_back(heads, SEAT_CAM_POS + dir * dolly, dir, tan(deg_to_rad(fov_for_aspect(SeatCam.lens(seats.size()))) * 0.5) * aspect, SeatCam.FIT_EDGE if wide else 0.92))
	return _fit.y

## Beeldhoek van de camera nu: in het overzicht zie overview_frame, in de stoel SeatCam.lens, in een shot de standaard.
func cam_fov() -> float:
	if overview and debug_pose == null and not (cinema != null and cinema.active):
		return overview_frame().y
	if debug_pose != null or (cinema != null and cinema.active and not cinema.returning):
		return fov_for_aspect(cinema.lens() if debug_pose == null else SEAT_CAM_FOV) * (reward.zoom if reward != null else 1.0)
	return fov_for_aspect(SeatCam.lens(seats.size()))

## Plek op de vloer van een stoel bij hoek theta.
func seat_point(theta: float) -> Vector3:
	return (_seat_place(theta)[0] as Vector3) * Vector3(1, 0, 1)

## Overzichtscamera op brede schermen (21:9, 32:9): de verticale beeldhoek wordt daar kleiner (CAM_MAX_HFOV), waardoor
## de hoofden aan de overkant en de eigen stoel buiten beeld vielen. Net als de stoelcamera schuift hij dan terug
## langs de kijkrichting tot de 16:9-hoogte weer past, maar nooit door het plafond van de hardtop. Wat dan nog
## ontbreekt, komt uit een iets bredere beeldhoek (horizontaal tot OVERVIEW_MAX_HFOV). -> (terugschuif m, verticale fov)
const OVERVIEW_MAX_HFOV := 116.0
const OVERVIEW_WIDE_TILT := 3.2         # graden extra omlaag vanaf 21:9 (zie overview_wide_tilt)

## Extra kijkhoek omlaag (rad) van de overzichtscamera: 0 bij 16:9, vol vanaf ~21:9.
func overview_wide_tilt() -> float:
	var vp := get_viewport()
	var sz := Vector2(1920, 1080) if vp == null else vp.get_visible_rect().size
	var aspect := sz.x / maxf(sz.y, 1.0)
	return deg_to_rad(OVERVIEW_WIDE_TILT) * clampf((aspect - 16.0 / 9.0) / (21.0 / 9.0 - 16.0 / 9.0), 0.0, 1.0)
const OVERVIEW_CEIL_GAP := 0.3          # minimaal zoveel onder het plafond (Yacht.ROOF_Y) blijven
func overview_frame() -> Vector2:
	var base := fov_for_aspect()
	var t := tan(deg_to_rad(SEAT_CAM_FOV) * 0.5)
	var t2 := tan(deg_to_rad(base) * 0.5)
	if t2 >= t - 0.0001:
		return Vector2(0.0, base)
	var d := OVERVIEW_POS.distance_to(OVERVIEW_TARGET)
	var up := (OVERVIEW_POS - OVERVIEW_TARGET).normalized().y
	var s_max := maxf(0.0, (Yacht.ROOF_Y - OVERVIEW_CEIL_GAP - OVERVIEW_POS.y) / maxf(up, 0.05))
	var s := minf(d * (t / t2 - 1.0), s_max)
	var tv := t * d / (d + s)                   # wat er na het terugschuiven nog nodig is voor de 16:9-hoogte
	var vp := get_viewport()
	var sz := Vector2(1920, 1080) if vp == null else vp.get_visible_rect().size
	var aspect := sz.x / maxf(sz.y, 1.0)
	tv = minf(tv, tan(deg_to_rad(OVERVIEW_MAX_HFOV) * 0.5) / aspect)
	tv = maxf(tv, t2)
	return Vector2(s, rad_to_deg(2.0 * atan(tv)))

## Verticale beeldhoek voor de huidige beeldverhouding: bij 16:9 SEAT_CAM_FOV. Smaller (16:10, 4:3): dezelfde
## horizontale hoek als 16:9 (de tafel blijft passen). Breder (21:9, 32:9): eerst meer zijkant, maar horizontaal nooit
## meer dan CAM_MAX_HFOV (anders rekken de personages aan de rand uit).
func fov_for_aspect(lens := SEAT_CAM_FOV) -> float:
	var vp := get_viewport()
	var sz := Vector2(1920, 1080) if vp == null else vp.get_visible_rect().size
	var aspect := sz.x / maxf(sz.y, 1.0)
	var t := tan(deg_to_rad(lens) * 0.5)
	var base := 16.0 / 9.0
	if aspect < base:
		return rad_to_deg(2.0 * atan(t * base / aspect))
	var t_max := tan(deg_to_rad(CAM_MAX_HFOV) * 0.5)
	return rad_to_deg(2.0 * atan(minf(t, t_max / aspect)))

## Hoeken (theta, zie _seat_pos) van `n` stoelen, gemeten als boog langs de omtrek op stoelafstand van de rand (niet
## op gelijke hoeken: dan vallen er op een ovale tafel gaten midden op de lange zijden). Stoel 0 (de speler) zit midden
## op de lange zijde aan de kant van de camera, de dealer recht tegenover hem (DEALER_THETA). Stoel i+1 zit gezien van
## bovenaf met de klok mee naast stoel i (in de stoelcamera links van stoel i, zoals aan een echte tafel: delen,
## dealerknop en beurten gaan naar links). De andere spelers zitten aan weerszijden van de dealer, met SeatCam.gap tussen
## twee buren: als groep tegenover stoel 0, zodat hun gezichten in het basisbeeld passen en niemand naast de camera zit.
## Bij een even aantal spelers zit er links van de speler één meer.
## De 8 fysieke stoelposities rond de tafel (theta, zie _seat_pos): gelijke boogafstand langs de stoelellips,
## beginnend bij de eigen stoel zuid (0) en met de klok mee gezien van bovenaf (1 = zuidwest, 2 = west, ..., 4 = noord).
func seat_slot_thetas() -> Array:
	var cum := _seat_arc()
	var steps := cum.size() - 1
	var total: float = cum[steps]
	var out: Array = []
	for k in Dims.SEAT_SLOTS:
		var s: float = total * float(k) / float(Dims.SEAT_SLOTS)
		var k2 := 0
		while k2 < steps and cum[k2 + 1] < s:
			k2 += 1
		var f := 0.0 if k2 >= steps else (s - cum[k2]) / maxf(cum[k2 + 1] - cum[k2], 1e-6)
		var th := TAU * (float(k2) + f) / float(steps)
		# in _seat_pos loopt theta tegen de klok in (van zuid naar oost); voor klokvolgorde spiegelen
		out.append(0.0 if k == 0 else fposmod(TAU - th, TAU))
	return out

## Hoeken van de bezette stoelen voor `n` spelers (2-6): de eigen stoel is altijd positie 0 (zuid); de overige
## spelers bezetten de gekozen posities uit de 8 fysieke stoelposities (TableDims.slot_indices), in klokvolgorde.
func seat_thetas(n: int) -> Array:
	var all := seat_slot_thetas()
	var out: Array = []
	for s in Dims.slot_indices(n):
		out.append(all[int(s)])
	return out

## Opgetelde booglengte langs de stoelellips (afstand SEAT_RIM buiten de middellijn van de rand) voor theta 0..TAU.
func _seat_arc() -> PackedFloat32Array:
	var steps := 720
	var a := A + SEAT_RIM
	var b := B + SEAT_RIM
	var cum := PackedFloat32Array([0.0])
	var prev := Vector2(0.0, b)
	for k in range(1, steps + 1):
		var th := TAU * k / steps
		var p := Vector2(a * sin(th), b * cos(th))
		cum.append(cum[k - 1] + p.distance_to(prev))
		prev = p
	return cum

# ------------------------------------------------------------------ muck

var _muck_n := 0
const MUCK_YAW := 0.38          # vaste hoek van de aflegstapel (haaks op het pak, dat op PI - 0.25 ligt)

## Plek van de k-de afgelegde kaart: één compacte bundel naast de dealer, iets opgestapeld en met een vaste draai,
## zodat de muck niet als losse levende handen leest (review VT-035).
func _muck_dest(k: int) -> Vector3:
	return Vector3(MUCK_POS.x - 0.012 + 0.008 * (k % 3), TOP_Y + 0.0022 + 0.0009 * k, MUCK_POS.z - 0.010 + 0.007 * (k % 2))

## Gefolde kaarten: dicht, met een korte schuifbeweging over het vilt naar de muck rechts voor de dealer (MUCK_POS);
## daar vormen ze samen met de gebrande kaarten één gedempte bundel tot de volgende hand (dan ruimt _clear_hand ze op).
## Eigen kaarten (opgetild of open op het vilt) worden eerst laag neergelegd en pas op het vilt omgedraaid; de twee
## kaarten vertrekken een fractie na elkaar, zodat er geen rechtopstaand open vlak voor de camera klapt (VT-038).
func _muck(cards: Array) -> void:
	var moved := false
	var k0 := _muck_n
	for c in cards:
		if not is_instance_valid(c):
			continue
		if not c.visible:
			c.set_meta("mucked", true)      # nog niet gedeeld (snel gefold tijdens het delen): blijft onzichtbaar
			continue
		moved = true
		var k := _muck_n
		_muck_n += 1
		var dest := _muck_dest(k)
		var lifted: bool = c.has_meta("lifted")
		if lifted:
			c.remove_meta("lifted")
		var from: Vector3 = c.position
		var y0: float = c.rotation.y
		var y1: float = MUCK_YAW + randf_range(-0.12, 0.12)
		var t := _tween_on(c)
		t.tween_interval(0.07 * (k - k0))      # de tweede kaart vertrekt een fractie later
		if lifted:
			# eigen (opgetilde) kaarten: eerst plat en laag naar het vilt, zonder rechtop te draaien in beeld
			t.tween_property(c, "rotation:x", 0.0, 0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			t.parallel().tween_property(c, "rotation:z", 0.0, 0.15)
			t.parallel().tween_property(c, "position", Vector3(from.x, TOP_Y + 0.002, from.z - 0.05), 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			t.parallel().tween_property(c, "scale", Vector3.ONE, 0.15)
		elif c.is_open():
			# open op het vilt: op tafelhoogte dichtrollen (niet rechtop voor de camera)
			t.tween_property(c, "rotation:z", PI, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			t.parallel().tween_property(c, "rotation:x", 0.0, 0.12)
		t.tween_callback(func(): c.set_muck(1.0))
		t.tween_callback(func(): c.set_meta("from", c.position))
		t.tween_method(func(w: float):
			var f: Vector3 = c.get_meta("from", from)
			var e := 1.0 - pow(1.0 - w, 3.0)
			var p := f.lerp(dest, e)
			p.y = lerpf(f.y, dest.y, e) + sin(w * PI) * 0.002
			c.position = p
			c.rotation = Vector3(0.0, lerp_angle(y0, y1, e), PI), 0.0, 1.0, 0.42)
	if moved and dealer != null:
		Later.run(self, 0.6 / maxf(spd(), 0.1), func():
			if is_instance_valid(dealer):
				dealer.muck())

## Zachte waarschuwing als jouw beurttijd bijna op is: een dubbele houten tik, daarna in de laatste 3 seconden
## elke seconde een heel zacht tikje. Vervalt zodra je iets doet of er een nieuwe beurt begint (`_clock_token`).
func _watch_turn_clock(secs: float) -> void:
	if secs <= 0.0:
		return
	var token := _clock_token
	var lead := minf(CLOCK_WARN_LEAD, secs * 0.5)
	var cues: Array = [[secs - lead, "time_warn"]]
	for k in [3, 2, 1]:
		if float(k) < lead - 0.6:
			cues.append([secs - k, "time_tick"])
	for c in cues:
		var ev: String = c[1]
		Later.run(self, maxf(c[0], 0.01), func():
			if token == _clock_token and is_inside_tree():
				Audio.event(ev))

## Stoelen van de kleine en grote blind. De host-hand (PokerHand) weet ze; de spiegel op een LAN-client niet, daar
## volgen ze uit de knop en wie meedoet (zelfde regel als PokerHand, ook heads-up).
func _blind_seats(h) -> Array:
	if "sb_seat" in h:
		return [h.sb_seat, h.bb_seat]
	var n: int = h.seats.size()
	var live: Array = []
	for k in range(1, n + 1):
		var s: int = (h.button + k) % n
		if h.seats[s].in_hand:
			live.append(s)
	if live.size() < 2:
		return [-1, -1]
	if live.size() == 2:
		return [h.button, live[0]] if h.seats[h.button].in_hand else [live[0], live[1]]
	return [live[0], live[1]]

# ------------------------------------------------------------------ bordkaarten: maat per camera

func _board_scale() -> float:
	if not overview:
		return BOARD_SCALE
	# PKR-look: het overzicht staat verder terug (2,9 m / 35 gr), dus de bordkaarten groeien mee voor dezelfde
	# leesbaarheid (rec_visual >= 62 px); begrens de schaal zodat de vijf kaarten binnen het vilt/rail passen.
	var fit := (A - Dims.RAIL_R - 0.012) / maxf(0.1755 * BOARD_SCALE, 0.001)
	return BOARD_SCALE * minf(BOARD_OV_SCALE, fit)

## Plek van bordkaart `idx` (0..4): in het bovenaanzicht groter, iets uit elkaar en schuin naar de camera.
func _board_dest(idx: int) -> Vector3:
	var s := _board_scale()
	var lift := 0.0
	if overview:
		lift = sin(BOARD_OV_TILT) * Dims.CARD_SIZE.y * 0.5 * s     # de onderrand blijft op het vilt
	return Vector3((idx - 2) * 0.072 * s, TOP_Y + 0.002 + lift, BOARD_Z)

## Bordkaarten die al liggen meebewegen met de camerawissel (bovenaanzicht = groot en gekanteld).
func _board_pose() -> void:
	var idx := 0
	for c in board_cards:
		if c.has_meta("burn") or c.card < 0:
			continue
		var t := _tween_on(c)
		var d := _board_dest(idx)
		t.tween_property(c, "scale", Vector3.ONE * _board_scale(), 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		t.parallel().tween_property(c, "position:x", d.x, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		t.parallel().tween_property(c, "position:y", d.y, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		t.parallel().tween_property(c, "rotation:x", BOARD_OV_TILT if overview else 0.0, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		idx += 1

## Testmodus (--win-demo small|big|split|side): de pot meteen uitbetalen, voor screenshots van de winst-animatie.
## small: een kleine pot naar stoel 2; big: een grote pot naar stoel 3; split: een gedeelde pot (stoel 1 en 4);
## side: hoofdpot naar stoel 2 en een zijpot naar stoel 4; refund: hoofdpot naar stoel 2, stoel 4 krijgt zijn niet-gecallde inzet terug.
func demo_win(kind: String) -> void:
	var n := seats.size()
	var bb: int = maxi(int(ctrl.big_blind), 1)
	var payouts: Array = []
	payouts.resize(n)
	payouts.fill(0)
	var pots: Array = []
	match kind:
		"big":
			pots = [{"amount": bb * 160, "winners": [3 % n]}]
		"split":
			pots = [{"amount": bb * 60 + 1, "winners": [1 % n, 4 % n]}]
		"side":
			pots = [{"amount": bb * 70, "winners": [2 % n]}, {"amount": bb * 35, "winners": [4 % n]}]
		"refund":
			pots = [{"amount": bb * 60, "winners": [2 % n]}, {"amount": bb * 25, "winners": [4 % n], "refund": true}]
		_:
			pots = [{"amount": bb * 9, "winners": [2 % n]}]
	var total := 0
	for p in pots:
		var w: Array = p["winners"]
		for k in w.size():
			payouts[w[k]] += p["amount"] / w.size() + (1 if k < p["amount"] % w.size() else 0)
		total += p["amount"]
	for i in n:
		ctrl.disp_stack[i] += payouts[i]
		seats[i]["bet"].set_amount(0)
	if Session.view_mode == "win":
		# camera boven het vilt, gericht op de stack(s) van de winnaar(s)
		var tgt := Vector3.ZERO
		var nw := 0
		for i in n:
			if payouts[i] > 0:
				tgt += seats[i]["stack_pos"].lerp(seats[i]["bet_pos"], 0.35)
				nw += 1
		tgt /= maxf(nw, 1)
		var from := tgt.lerp(POT_POS, 0.75 if nw == 1 else 1.0) + Vector3(0, 0.42 if nw == 1 else 0.75, 0)
		debug_pose = _cam_transform(from, tgt)
		rig.transform = debug_pose
	pot_stack.set_amount(total)
	# split/side: met handnamen in de banner (testtekst), zodat de uitslag-banner te beoordelen is
	var sd := kind in ["split", "side", "refund"] and Session.view_mode != "win"
	if sd:
		hand_texts = {1 % n: "Pair of Jacks", 2 % n: "Flush", 4 % n: "Pair of Jacks"}
	var refunds := Winnings.refunds_from_pots(pots, n)
	var won: Array = []
	for i in n:
		won.append(payouts[i] - refunds[i])
	ctrl.hand_finished.emit({"payouts": payouts, "refunds": refunds, "won": won, "pots": pots, "showdown": sd})
