extends Node
## Geluid: bussen (Muziek, Effecten, Omgeving onder Master), korte effecten (2D en ruimtelijk), muziek met
## in- en uitfaden. Eén exemplaar hangt aan de root, zodat de muziek doorloopt tussen menu en tafel.
## De geluiden zelf zijn eigen synthese (tools/make_audio.gd), zie assets/audio/LICENSE.txt.

const DIR := "res://assets/audio/"
const BUS_MUSIC := "Muziek"
const BUS_SFX := "Effecten"
const BUS_AMB := "Omgeving"
const BUS_VOICE := "Stemmen"   # personages die hun handelingen uitspreken (table_voices.gd)
const LOOPS := ["amb_sea", "amb_wind", "amb_hull", "amb_rigging", "amb_lounge", "lantern", "music_lounge", "tension_drone", "tension_heart"]
const POOL := 12

## Gebeurtenissen aan tafel -> geluid. Spelcode roept `Audio.event_at(parent, pos, "chip_bet")` of `Audio.event("turn_cue")`
## aan; welk sample (meerdere varianten kiezen willekeurig), hoe hard en hoeveel variatie staat hier op één plek.
## sound = naam (zie stream()), db = basisvolume, pitch = willekeurige toonhoogte (+/-), vol = willekeurig volume (+/- dB),
## unit = hoe ver het ruimtelijk te horen is (alleen event_at). win-chips: gebruik "chips_land".
const EVENTS := {
	"deal":         {"sound": "card_deal",   "db": -9.0, "pitch": 0.06, "vol": 1.5},
	"card_flip":    {"sound": "card_flip",   "db": -9.0, "pitch": 0.06, "vol": 1.5},
	"card_muck":    {"sound": "card_muck",   "db": -9.0, "pitch": 0.07, "vol": 1.5},
	"shuffle":      {"sound": "shuffle",     "db": -9.0, "pitch": 0.04, "vol": 1.0},
	"chip_bet":     {"sound": "chip_bet",    "db": -4.0, "pitch": 0.06, "vol": 1.5},
	"chip_call":    {"sound": "chip_call",   "db": -4.0, "pitch": 0.06, "vol": 1.5},
	"chip_allin":   {"sound": "chip_push",   "db": -2.0, "pitch": 0.04, "vol": 1.0, "unit": 4.5},
	"chip_sweep":   {"sound": "chip_slide",  "db": -7.0, "pitch": 0.05, "vol": 1.0},
	"chip_collect": {"sound": "chip_collect", "db": -5.0, "pitch": 0.05, "vol": 1.0},
	"chips_land":   {"sound": "chips_land",  "db": -5.0, "pitch": 0.07, "vol": 1.5},
	"chip_pile":    {"sound": "chip_pile",   "db": -8.0, "pitch": 0.07, "vol": 1.5},
	"chip_fiddle":  {"sound": "chip_click",  "db": -9.0, "pitch": 0.08, "vol": 2.0},
	"knock":        {"sound": "knock",       "db": -6.0, "pitch": 0.05, "vol": 1.5},
	# 2D (interface): jouw beurt, tijd bijna op, de all-in-klap, winst
	"turn_cue":     {"sound": "turn_cue",    "db": -10.0, "pitch": 0.0, "vol": 0.0, "bus": BUS_SFX},
	"time_warn":    {"sound": "time_warn",   "db": -14.0, "pitch": 0.0, "vol": 0.0, "bus": BUS_SFX},
	"time_tick":    {"sound": "time_tick",   "db": -20.0, "pitch": 0.0, "vol": 0.0, "bus": BUS_SFX},
	"allin_sting":  {"sound": "allin",       "db": -9.0,  "pitch": 0.0, "vol": 0.0, "bus": BUS_SFX},
	"win_glow":     {"sound": "win_glow",    "db": -11.0, "pitch": 0.0, "vol": 0.0, "bus": BUS_SFX},
	"win":          {"sound": "ui_win",      "db": -11.0, "pitch": 0.0, "vol": 0.0, "bus": BUS_SFX},
}

## Voor tests: staat `tracing` aan, dan wordt elke aangeroepen gebeurtenis in `trace` bijgehouden (ook zonder geluidskaart).
## Klinkt er een stem (TableVoices zet dit)? Dan worden fiches en stings zachter (DUCK, in dB): de stem gaat voor.
static var speech_active := Callable()
const DUCK := {"chip_fiddle": -6.0, "chip_bet": -3.0, "chip_call": -3.0, "chip_allin": -9.0, "allin_sting": -9.0, "chips_land": -3.0}

static func _duck(ev: String) -> float:
	if DUCK.has(ev) and speech_active.is_valid() and speech_active.call():
		return float(DUCK[ev])
	return 0.0

static var tracing := false
static var trace: Array = []

static var inst: Node = null
static var _streams := {}
static var _variants := {}
static var _hooked := false

var _pool: Array = []
var _next := 0
var _music: AudioStreamPlayer
var _music_tween: Tween

## Zonder geluidskaart-uitvoer (headless: tests, CI) spelen we niets af; dat voorkomt ook lekmeldingen bij afsluiten.
static func silent() -> bool:
	return DisplayServer.get_name() == "headless"

## Zorgt dat de bussen en het geluidsknooppunt bestaan. Veilig om vaak aan te roepen.
static func ensure(tree: SceneTree) -> Node:
	ensure_buses()
	if inst != null and is_instance_valid(inst):
		return inst
	var n = load("res://game/audio.gd").new()
	n.name = "Audio"
	n.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child.call_deferred(n)
	inst = n
	return n

static func ensure_buses() -> void:
	for b in [BUS_MUSIC, BUS_SFX, BUS_AMB, BUS_VOICE]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")

static func set_bus_linear(bus: String, v: float) -> void:
	ensure_buses()
	var i := AudioServer.get_bus_index(bus)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(i, v <= 0.001)

static func bus_linear(bus: String) -> float:
	var i := AudioServer.get_bus_index(bus)
	if i < 0 or AudioServer.is_bus_mute(i):
		return 0.0
	return db_to_linear(AudioServer.get_bus_volume_db(i))

## Stream op naam; "chip_click" kiest willekeurig uit chip_click_0..n als die varianten bestaan.
static func stream(name: String) -> AudioStream:
	if not _hooked:
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null and tree.root != null:
			_hooked = true
			tree.root.tree_exiting.connect(func():
				_streams.clear()
				_variants.clear()
				_hooked = false, CONNECT_ONE_SHOT)
	if not _variants.has(name):
		var list: Array = []
		if ResourceLoader.exists(DIR + name + ".wav"):
			list.append(name)
		else:
			var k := 0
			while ResourceLoader.exists(DIR + "%s_%d.wav" % [name, k]):
				list.append("%s_%d" % [name, k])
				k += 1
		_variants[name] = list
	var vs: Array = _variants[name]
	if vs.is_empty():
		return null
	var pick: String = vs[randi() % vs.size()]
	if not _streams.has(pick):
		var s: AudioStream = load(DIR + pick + ".wav")
		if s is AudioStreamWAV and LOOPS.has(pick):
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_begin = 0
			s.loop_end = int(s.get_length() * s.mix_rate)
		_streams[pick] = s
	return _streams[pick]

func _ready() -> void:
	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = BUS_SFX
		add_child(p)
		_pool.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = BUS_MUSIC
	add_child(_music)
	get_tree().node_added.connect(_on_node_added)
	_wire_all(get_tree().root)

# ------------------------------------------------------------------ knoppen: geluid en kleine animatie

func _wire_all(n: Node) -> void:
	_on_node_added(n)
	for c in n.get_children():
		_wire_all(c)

func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.has_meta("vt_fx"):
		n.set_meta("vt_fx", true)
		wire_button(n)

## Hover- en klikgeluid plus een kleine schaal-animatie (ook voor knoppen die later worden gemaakt).
static func wire_button(b: BaseButton) -> void:
	b.mouse_entered.connect(func():
		if b.disabled:
			return
		play("ui_hover", -17.0, 0.03)
		_scale_to(b, 1.035, 0.12))
	b.mouse_exited.connect(func(): _scale_to(b, 1.0, 0.16))
	b.button_down.connect(func(): _scale_to(b, 0.965, 0.05))
	b.button_up.connect(func(): _scale_to(b, 1.035 if b.is_hovered() else 1.0, 0.12))
	b.pressed.connect(func(): play("ui_click", -9.0, 0.03))

static func _scale_to(c: Control, s: float, secs: float) -> void:
	if not c.is_inside_tree() or c is CheckButton or c is CheckBox:
		return
	c.pivot_offset = c.size * 0.5
	var old = c.get_meta("vt_tw") if c.has_meta("vt_tw") else null      # get_meta met null als standaard geeft toch een fout
	if old is Tween and old.is_valid():
		old.kill()
	var t := c.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "scale", Vector2(s, s), secs)
	c.set_meta("vt_tw", t)

## Kort 2D-effect (interface en dingen dicht bij de speler).
static func play(name: String, volume_db := 0.0, pitch_jitter := 0.04, bus := BUS_SFX) -> void:
	if silent():
		return
	if inst == null or not is_instance_valid(inst) or not inst.is_inside_tree():
		return
	inst._play2d(name, volume_db, pitch_jitter, bus)

func _play2d(name: String, volume_db: float, pitch_jitter: float, bus: String) -> void:
	var s := stream(name)
	if s == null:
		return
	var p: AudioStreamPlayer = _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = s
	p.bus = bus
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()

## Ruimtelijk effect op een plek in de 3D-wereld (hangt een tijdelijke AudioStreamPlayer3D onder `parent`).
static func play_at(parent: Node3D, local_pos: Vector3, name: String, volume_db := 0.0, pitch_jitter := 0.05, unit_size := 3.0, bus := BUS_SFX) -> void:
	if silent():
		return
	if parent == null or not parent.is_inside_tree():
		return
	var s := stream(name)
	if s == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.bus = bus
	p.volume_db = volume_db
	p.unit_size = unit_size
	p.max_db = 3.0
	p.attenuation_filter_cutoff_hz = 9000.0
	p.attenuation_filter_db = -8.0
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.position = local_pos
	parent.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

## Gebeurtenis (zie EVENTS) ruimtelijk bij de bron. `db_offset` maakt hem zachter of harder voor deze keer.
## Geeft false als de gebeurtenis onbekend is.
static func event_at(parent: Node3D, local_pos: Vector3, ev: String, db_offset := 0.0) -> bool:
	if tracing:
		trace.append(ev)
	var e: Dictionary = EVENTS.get(ev, {})
	if e.is_empty():
		return false
	db_offset += _duck(ev)
	play_at(parent, local_pos, e["sound"], float(e["db"]) + db_offset + randf_range(-1.0, 1.0) * float(e["vol"]),
		float(e["pitch"]), float(e.get("unit", 3.0)), e.get("bus", BUS_SFX))
	return true

## Gebeurtenis zonder plek (2D), bijvoorbeeld de beurt-cue.
static func event(ev: String, db_offset := 0.0) -> bool:
	if tracing:
		trace.append(ev)
	var e: Dictionary = EVENTS.get(ev, {})
	if e.is_empty():
		return false
	db_offset += _duck(ev)
	play(e["sound"], float(e["db"]) + db_offset + randf_range(-1.0, 1.0) * float(e["vol"]), float(e["pitch"]), e.get("bus", BUS_SFX))
	return true

## Muziek aan (met infaden) of uit (uitfaden). Blijft spelen over scènewissels heen.
static func music(on: bool, fade := 2.5) -> void:
	if silent():
		return
	if inst == null or not is_instance_valid(inst):
		return
	if not inst.is_inside_tree():
		inst.ready.connect(func(): inst._set_music(on, fade), CONNECT_ONE_SHOT)
		return
	inst._set_music(on, fade)

func _set_music(on: bool, fade: float) -> void:
	if _music_tween != null:
		_music_tween.kill()
	_music_tween = create_tween()
	if on:
		if not _music.playing:
			_music.stream = stream("music_lounge")
			_music.volume_db = -40.0
			_music.play()
		_music_tween.tween_property(_music, "volume_db", 0.0, fade).set_trans(Tween.TRANS_SINE)
	elif _music.playing:
		_music_tween.tween_property(_music, "volume_db", -40.0, fade).set_trans(Tween.TRANS_SINE)
		_music_tween.tween_callback(_music.stop)

static func music_playing() -> bool:
	return inst != null and is_instance_valid(inst) and inst._music != null and inst._music.playing

func _exit_tree() -> void:
	# streams loslaten, anders meldt Godot bij afsluiten "resources still in use"
	if _music != null:
		_music.stop()
		_music.stream = null
	for p in _pool:
		p.stop()
		p.stream = null
	_streams.clear()
	_variants.clear()
	if inst == self:
		inst = null
