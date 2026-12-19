extends Node
## Geluid: bussen (Muziek, Effecten, Omgeving onder Master), korte effecten (2D en ruimtelijk), muziek met
## in- en uitfaden. Eén exemplaar hangt aan de root, zodat de muziek doorloopt tussen menu en tafel.
## De geluiden zelf zijn eigen synthese (tools/make_audio.gd), zie assets/audio/LICENSE.txt.

const DIR := "res://assets/audio/"
const Later = preload("res://game/later.gd")
const BUS_MUSIC := "Muziek"
const BUS_SFX := "Effecten"
const BUS_AMB := "Omgeving"
const BUS_VOICE := "Stemmen"   # personages die hun handelingen uitspreken (table_voices.gd)
const BUS_UI := "Interface"    # interface/klok/beurt: volgt de bestaande SFX-volume-instelling (geen nieuwe optie)
const LOOPS := ["amb_sea", "amb_wind", "amb_hull", "amb_rigging", "amb_lounge", "amb_birds", "lantern", "music_lounge", "tension_drone", "tension_heart"]
const POOL := 12
const MAX_CHIP_VOICES := 4     # PKR mixregel: hooguit 4 fiche-klanken tegelijk; de oudste valt weg

## Gebeurtenissen aan tafel -> geluid. Spelcode roept `Audio.event_at(parent, pos, "chip_bet")` of `Audio.event("turn_cue")`
## aan; welk sample (meerdere varianten kiezen willekeurig), hoe hard en hoeveel variatie staat hier op één plek.
## sound = naam (zie stream()), db = basisvolume, pitch = willekeurige toonhoogte (+/-), vol = willekeurig volume (+/- dB),
## unit = hoe ver het ruimtelijk te horen is (alleen event_at). win-chips: gebruik "chips_land".
## layers = extra klanken bovenop de hoofdklank (voor feestmomenten, zie _play_layers): [{sound, db, delay, pitch, vol, unit}].
## De niveaus zijn afgestemd op stemmen als referentie (spraak RMS ca. -21,5 dBFS, bus 0,9): de mix is rustig en filmisch,
## stemmen staan voorop, fiches zijn aanwezig maar niet scherp, ambient is subtiel (zie work/notes/geluid_2027.md).
const EVENTS := {
	"deal":         {"sound": "card_deal",   "db": -11.0, "pitch": 0.06, "vol": 1.5},
	"card_flip":    {"sound": "card_flip",   "db": -8.0,  "pitch": 0.06, "vol": 1.5},
	"card_muck":    {"sound": "card_muck",   "db": -13.0, "pitch": 0.07, "vol": 1.5},
	"shuffle":      {"sound": "shuffle",     "db": -6.5,  "pitch": 0.04, "vol": 1.0},
	"chip_bet":     {"sound": "chip_bet",    "db": -5.0,  "pitch": 0.07, "vol": 1.5},
	"chip_call":    {"sound": "chip_call",   "db": -5.0,  "pitch": 0.07, "vol": 1.5},
	"chip_allin":   {"sound": "chip_push",   "db": -6.0,  "pitch": 0.04, "vol": 1.0, "unit": 4.5},
	"chip_sweep":   {"sound": "chip_slide",  "db": -11.0, "pitch": 0.05, "vol": 1.0},
	"chip_collect": {"sound": "chip_collect", "db": -8.0, "pitch": 0.05, "vol": 1.0},
	"chips_land":   {"sound": "chips_land",  "db": -2.5,  "pitch": 0.07, "vol": 1.5},
	"chip_pile":    {"sound": "chip_pile",   "db": -6.0,  "pitch": 0.07, "vol": 1.5},
	"chip_fiddle":  {"sound": "chip_click",  "db": -13.0, "pitch": 0.06, "vol": 1.2},
	"knock":        {"sound": "knock",       "db": -8.0,  "pitch": 0.05, "vol": 1.5},
	# 2D (interface): jouw beurt, tijd bijna op, de all-in-klap, winst
	"turn_cue":     {"sound": "turn_cue",    "db": -12.0, "pitch": 0.0, "vol": 0.0, "bus": BUS_SFX},
	"time_warn":    {"sound": "time_warn",   "db": -13.0, "pitch": 0.0, "vol": 0.0, "bus": BUS_SFX},
	"time_tick":    {"sound": "time_tick",   "db": -16.0, "pitch": 0.0, "vol": 0.0, "bus": BUS_SFX},
	"allin_sting":  {"sound": "allin",       "db": -11.0, "pitch": 0.0, "vol": 0.0, "bus": BUS_SFX},
	# winst: het "win"-moment is een korte, warme samenklank (belletjes + zacht akkoord + fiches die neerkomen);
	# "win_glow" (grote pot, eerste fiches op de stapel) is de rijkere versie met dezelfde bouwstenen, nog steeds onder de stem.
	"win_glow":     {"sound": "win_glow",    "db": -7.0,  "pitch": 0.0, "vol": 0.0, "bus": BUS_SFX,
		"layers": [
			{"sound": "chips_land", "db": -5.0,  "delay": 0.0,  "pitch": 0.06, "vol": 1.0},
			{"sound": "ui_turn",    "db": -18.0, "delay": 0.12, "pitch": 0.0,  "vol": 0.0},
			{"sound": "ui_win",     "db": -17.0, "delay": 0.25, "pitch": 0.0,  "vol": 0.0},
		]},
	"win":          {"sound": "ui_win",      "db": -12.0, "pitch": 0.0, "vol": 0.0, "bus": BUS_SFX,
		"layers": [
			{"sound": "win_glow",   "db": -6.0,  "delay": 0.0,  "pitch": 0.0,  "vol": 0.0},
			{"sound": "ui_turn",    "db": -21.0, "delay": 0.18, "pitch": 0.0,  "vol": 0.0},
			{"sound": "chips_land", "db": -7.0,  "delay": 0.28, "pitch": 0.2,  "vol": 1.0},
		]},
	# --- PKR-geluidstabel (CLD-011 / §25.2, hoofdstuk 11): dezelfde bestaande geluiden, met vaste namen per gebeurtenis.
	# Schudden: "shuffle"; deal-veeg per kaart: "deal_sweep"; check-klop: "check_knock"; fold-muck: "fold_muck".
	"deal_sweep":   {"sound": "card_deal",   "db": -11.0, "pitch": 0.06, "vol": 1.5},
	"peek_tick":    {"sound": "peek_tick",   "db": -15.0, "pitch": 0.04, "vol": 0.8},
	"check_knock":  {"sound": "knock",       "db": -8.0,  "pitch": 0.05, "vol": 1.5},
	"fold_muck":    {"sound": "card_muck",   "db": -13.0, "pitch": 0.07, "vol": 1.5},
	# fiches in drie trappen (klein / middel / groot bedrag)
	"chip_tier_1":  {"sound": "chip_bet",    "db": -9.0,  "pitch": 0.07, "vol": 1.2},
	"chip_tier_2":  {"sound": "chip_call",   "db": -7.0,  "pitch": 0.07, "vol": 1.3},
	"chip_tier_3":  {"sound": "chips_land",  "db": -4.5,  "pitch": 0.07, "vol": 1.5},
	"allin_big":    {"sound": "chip_push",   "db": -6.0,  "pitch": 0.04, "vol": 1.0, "unit": 4.5,
		"layers": [{"sound": "allin", "db": -14.0, "delay": 0.06, "pitch": 0.0, "vol": 0.0}]},
	# flop: drie tikken (kaarten draaien om, 0,18 s na elkaar)
	"flop_ticks":   {"sound": "card_flip",   "db": -9.0,  "pitch": 0.06, "vol": 1.2,
		"layers": [
			{"sound": "card_flip", "db": -10.0, "delay": 0.18, "pitch": 0.06, "vol": 1.2},
			{"sound": "card_flip", "db": -10.0, "delay": 0.36, "pitch": 0.06, "vol": 1.2},
		]},
	"pot_slide":    {"sound": "chip_collect", "db": -8.0, "pitch": 0.05, "vol": 1.0},
	"showdown_clap": {"sound": "showdown",   "db": -8.0,  "pitch": 0.03, "vol": 1.0},
	"emote":        {"sound": "emote",       "db": -15.0, "pitch": 0.04, "vol": 1.0},
	"trick":        {"sound": "chip_click",  "db": -12.0, "pitch": 0.07, "vol": 1.2},
	"chat_tick":    {"sound": "chat_tick",   "db": -17.0, "pitch": 0.0,  "vol": 0.0, "bus": BUS_UI},
	# interface (bus Interface volgt de bestaande SFX-slider)
	"ui_click":     {"sound": "ui_click",    "db": -9.0,  "pitch": 0.03, "vol": 0.0, "bus": BUS_UI},
	"ui_hover":     {"sound": "ui_hover",    "db": -17.0, "pitch": 0.03, "vol": 0.0, "bus": BUS_UI},
	"ui_turn":      {"sound": "ui_turn",     "db": -18.0, "pitch": 0.0,  "vol": 0.0, "bus": BUS_UI},
	"ui_win":       {"sound": "ui_win",      "db": -12.0, "pitch": 0.0,  "vol": 0.0, "bus": BUS_UI},
}

## Prioriteit (eigen beurt, waarschuwing, interface, winst): nooit overgeslagen bij inhalen en nooit geduckt.
const PRIORITY := ["turn_cue", "time_warn", "time_tick", "allin_sting", "allin_big", "win", "win_glow", "ui_click",
	"ui_hover", "ui_turn", "ui_win", "emote", "chat_tick"]
## Fiche-klanken die meetellen voor de 4-stemmen-regel (oudste valt weg bij meer dan 4).
const CHIP_EVENTS := ["chip_bet", "chip_call", "chip_allin", "chip_sweep", "chip_collect", "chips_land", "chip_pile",
	"chip_fiddle", "chip_tier_1", "chip_tier_2", "chip_tier_3", "allin_big", "pot_slide", "trick"]

## Tempo van de stem-ducking (Audio.duck, 0..1): snel naar volle demping als iemand praat, daarna nog even vasthouden
## (DUCK_TAIL, de naklank van een zin) en dan rustig terug. Geen harde sprongen, dus geen klikken.
const DUCK_UP := 0.10
const DUCK_TAIL := 0.8
const DUCK_DOWN := 0.45
const DUCK_HOLD := 0.85          # niveau dat tijdens de staart wordt aangehouden
const AMB_DUCK_DB := -2.5        # de omgeving (bus "Omgeving") zakt licht onder een stem, via een Amplify-effect op de bus
const DUCK := {
	"chip_fiddle": -9.0, "knock": -5.0,
	"chip_bet": -4.0, "chip_call": -4.0, "chip_pile": -4.0, "chip_sweep": -4.0, "chips_land": -4.0,
	"card_flip": -2.5, "card_muck": -3.0, "deal": -2.0,
	"chip_allin": -9.0, "allin_sting": -9.0,
}

## Dosering: een vriendelijk tikje hoeft niet vaker dan dit (seconden) achter elkaar; tijdens of vlak na een stem nog
## minder vaak. Geldt per gebeurtenis, niet per stoel (de tafel klinkt als geheel).
const MIN_GAP := {"chip_fiddle": 2.4, "knock": 0.30}
const MIN_GAP_TALK := {"chip_fiddle": 6.0}

static var speech_active := Callable()
static var duck := 0.0            # huidige ducking 0..1 (vloeiend, door _step_duck)
static var _tail := 0.0           # seconden dat de staart-demping na een stem nog doorloopt
static var _last_ms := {}         # gebeurtenis -> tijdstip waarop hij voor het laatst klonk (dosering)
static var skipped := {}          # gebeurtenis -> hoe vaak hij door dosering niet klonk (voor tests/metingen)
## Voor tests: staat `tracing` aan, dan wordt elke gebeurtenis die echt klinkt (niet gedoseerd en niet onbekend) in `trace`
## bijgehouden, ook zonder geluidskaart. Zo telt de trace wat de speler zou horen.
static var tracing := false
static var trace: Array = []
## Bij inhalen (gebeurteniswachtrij > 1,5 s achterstand): niet-prioritair geluid overslaan (CLD-010/011).
## De controller zet deze vlag via de wachtrij; tests zetten hem direct.
static var rush := false
## Geen muziek aan tafel (CLD-011): zolang de tafelstand aan staat start `music(true)` niets.
static var table_music_off := false
static var _chip_voices: Array = []      # actieve fiche-spelers (max MAX_CHIP_VOICES; oudste valt weg)

## Mag muziek nu spelen? Aan tafel nooit.
static func music_allowed(on: bool) -> bool:
	return on and not table_music_off

## Tafelstand aan/uit: aan tafel speelt geen loungemuziek (bestaande menu-muziek stopt zacht).
static func set_table_mode(on: bool) -> void:
	table_music_off = on
	if on:
		music(false, 1.2)

## Houdt de nieuwste `limit` stemmen en geeft de lijst terug die mag blijven spelen (de oudste vallen weg).
static func trim_voices(voices: Array, limit := MAX_CHIP_VOICES) -> Array:
	if voices.size() <= limit:
		return voices.duplicate()
	return voices.slice(voices.size() - limit)

static func chip_voice_count() -> int:
	_prune_voices()
	return _chip_voices.size()

static func _prune_voices() -> void:
	var keep: Array = []
	for v in _chip_voices:
		if is_instance_valid(v) and v.is_inside_tree() and v.playing:
			keep.append(v)
	_chip_voices = keep

static func _track_chip_voice(p) -> void:
	if p == null:
		return
	_chip_voices.append(p)
	_prune_voices()
	if _chip_voices.size() > MAX_CHIP_VOICES:
		var keep := trim_voices(_chip_voices, MAX_CHIP_VOICES)
		var stop_list: Array = []
		for v in _chip_voices:
			if not keep.has(v):
				stop_list.append(v)
		for v in stop_list:
			if is_instance_valid(v):
				v.stop()
		_chip_voices = keep

## Praat er iemand (TableVoices zet speech_active)? Dan wijken fiches, tikjes en stings voor de stem (DUCK, in dB).
static func talking() -> bool:
	return speech_active.is_valid() and speech_active.call()

static func _duck(ev: String) -> float:
	if not DUCK.has(ev):
		return 0.0
	var lvl: float = maxf(duck, 1.0 if talking() else 0.0)
	return 0.0 if lvl <= 0.001 else float(DUCK[ev]) * lvl

## Mag deze gebeurtenis nu klinken (inhalen en dosering, zie rush / MIN_GAP / MIN_GAP_TALK)?
## Houdt bij hoeveel er zijn overgeslagen.
static func _allowed(ev: String) -> bool:
	if rush and not PRIORITY.has(ev):
		skipped[ev] = int(skipped.get(ev, 0)) + 1
		return false
	if not MIN_GAP.has(ev):
		return true
	var gap: float = float(MIN_GAP_TALK[ev]) if talking() and MIN_GAP_TALK.has(ev) else float(MIN_GAP[ev])
	var now := Time.get_ticks_msec()
	var last: int = int(_last_ms.get(ev, -1000000))
	if now - last < int(gap * 1000.0):
		skipped[ev] = int(skipped.get(ev, 0)) + 1
		return false
	_last_ms[ev] = now
	return true

## Voor tests: dosering en ducking terug naar de beginstand (en de omgevingsbus weer open).
static func reset_audio_state() -> void:
	duck = 0.0
	_tail = 0.0
	_last_ms.clear()
	skipped.clear()
	trace.clear()
	speech_active = Callable()
	rush = false
	_chip_voices.clear()
	_apply_amb_duck()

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
	for b in [BUS_MUSIC, BUS_SFX, BUS_AMB, BUS_VOICE, BUS_UI]:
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

static var _last_pick := {}       # gebeurtenis -> laatst gekozen variant (zo blijft het geluid gevarieerd: nooit twee keer hetzelfde)

## Geluidssoorten met meerdere varianten waar nooit twee keer achter elkaar dezelfde mag komen (anders hoor je het patroon).
const NO_REPEAT := ["chip_click", "chip_stack", "chip_bet", "chip_call", "chip_push", "chips_land", "chip_pile", "card_deal",
	"card_flip", "card_muck", "knock", "shuffle"]

## Stream op naam; "chip_click" kiest willekeurig uit chip_click_0..n als die varianten bestaan.
static func stream(name: String) -> AudioStream:
	if not _hooked:
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null and tree.root != null:
			_hooked = true
			tree.root.tree_exiting.connect(func():
				_streams.clear()
				_variants.clear()
				_last_pick.clear()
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
	if vs.size() > 1 and NO_REPEAT.has(name):
		var last: String = str(_last_pick.get(name, ""))
		if pick == last:
			pick = vs[(vs.find(pick) + 1 + randi() % (vs.size() - 1)) % vs.size()]
		_last_pick[name] = pick
	if not _streams.has(pick):
		var s: AudioStream = load(DIR + pick + ".wav")
		if s is AudioStreamWAV and LOOPS.has(pick):
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_begin = 0
			s.loop_end = int(s.get_length() * s.mix_rate)
		_streams[pick] = s
	return _streams[pick]

func _ready() -> void:
	_apply_amb_duck()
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
		play("ui_hover", -17.0, 0.03, BUS_UI)
		_scale_to(b, 1.035, 0.12))
	b.mouse_exited.connect(func(): _scale_to(b, 1.0, 0.16))
	b.button_down.connect(func(): _scale_to(b, 0.965, 0.05))
	b.button_up.connect(func(): _scale_to(b, 1.035 if b.is_hovered() else 1.0, 0.12))
	b.pressed.connect(func(): play("ui_click", -9.0, 0.03, BUS_UI))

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
static func play_at(parent: Node3D, local_pos: Vector3, name: String, volume_db := 0.0, pitch_jitter := 0.05, unit_size := 3.0, bus := BUS_SFX) -> AudioStreamPlayer3D:
	if silent():
		return null
	if parent == null or not parent.is_inside_tree():
		return null
	var s := stream(name)
	if s == null:
		return null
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
	return p

## Ruimtelijk effect met een WERELDPOSITIE (positioneel t.o.v. de actieve camera/luisteraar, CLD-011).
static func event_at_world(parent: Node3D, world_pos: Vector3, ev: String, db_offset := 0.0) -> bool:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return event_at(parent, world_pos, ev, db_offset)
	return event_at(parent, parent.to_local(world_pos), ev, db_offset)

## Gebeurtenis (zie EVENTS) ruimtelijk bij de bron. `db_offset` maakt hem zachter of harder voor deze keer.
## Geeft false als de gebeurtenis onbekend is of nu gedoseerd wordt overgeslagen (MIN_GAP); alleen wat echt klinkt komt in trace.
static func event_at(parent: Node3D, local_pos: Vector3, ev: String, db_offset := 0.0) -> bool:
	var e: Dictionary = EVENTS.get(ev, {})
	if e.is_empty():
		return false
	if not _allowed(ev):
		return false
	if tracing:
		trace.append(ev)
	db_offset += _duck(ev)
	var player := play_at(parent, local_pos, e["sound"], float(e["db"]) + db_offset + randf_range(-1.0, 1.0) * float(e["vol"]),
		float(e["pitch"]), float(e.get("unit", 3.0)), e.get("bus", BUS_SFX))
	if CHIP_EVENTS.has(ev):
		_track_chip_voice(player)
	_play_layers(e, db_offset, parent, local_pos)
	return true

## Gebeurtenis zonder plek (2D), bijvoorbeeld de beurt-cue.
static func event(ev: String, db_offset := 0.0) -> bool:
	var e: Dictionary = EVENTS.get(ev, {})
	if e.is_empty():
		return false
	if not _allowed(ev):
		return false
	if tracing:
		trace.append(ev)
	db_offset += _duck(ev)
	play(e["sound"], float(e["db"]) + db_offset + randf_range(-1.0, 1.0) * float(e["vol"]), float(e["pitch"]), e.get("bus", BUS_SFX))
	_play_layers(e, db_offset, null, Vector3.ZERO)
	return true

# ------------------------------------------------------------------ laagjes (feestmomenten) en ducking per frame

## Speelt de extra klanken van een gebeurtenis (EVENTS[...].layers): direct of na een korte `delay`. Een laag die niet
## bestaat of geen plek meer heeft wordt stil overgeslagen; er komt dus nooit een fout of lekmelding als audio ontbreekt.
static func _play_layers(e: Dictionary, db_offset: float, parent: Node3D, pos: Vector3) -> void:
	var layers: Array = e.get("layers", [])
	if layers.is_empty() or silent():
		return
	for l in layers:
		var d: Dictionary = l
		var db := float(d.get("db", 0.0)) + (db_offset if bool(d.get("duck", false)) else 0.0)
		var delay := float(d.get("delay", 0.0))
		if delay <= 0.0:
			_fire_layer(d, db, parent, pos)
			continue
		var owner_node: Node = parent
		if owner_node == null or not is_instance_valid(owner_node) or not owner_node.is_inside_tree():
			owner_node = inst
		if owner_node == null or not is_instance_valid(owner_node):
			continue
		Later.run(owner_node, delay, func(): _fire_layer(d, db, parent, pos))

static func _fire_layer(d: Dictionary, db: float, parent: Node3D, pos: Vector3) -> void:
	var snd := str(d.get("sound", ""))
	var vol := randf_range(-1.0, 1.0) * float(d.get("vol", 0.0))
	var pitch := float(d.get("pitch", 0.0))
	var bus := str(d.get("bus", BUS_SFX))
	if is_instance_valid(parent) and parent.is_inside_tree():
		play_at(parent, pos, snd, db + vol, pitch, float(d.get("unit", 3.0)), bus)
	else:
		play(snd, db + vol, pitch, bus)

func _process(delta: float) -> void:
	_step_duck(delta)

## Eén frame ducking: bij spraak snel naar 1 (DUCK_UP), daarna nog DUCK_TAIL s vasthouden op DUCK_HOLD en rustig terug
## (DUCK_DOWN). Vloeiend (move_toward), zodat er nooit een harde volumeval of klik is.
func _step_duck(dt: float) -> void:
	if talking():
		_tail = DUCK_TAIL
		duck = move_toward(duck, 1.0, dt / DUCK_UP)
	elif _tail > 0.0:
		_tail = maxf(0.0, _tail - dt)
		duck = move_toward(duck, DUCK_HOLD, dt / DUCK_UP)
	else:
		duck = move_toward(duck, 0.0, dt / DUCK_DOWN)
	_apply_amb_duck()

## De omgevingsbus zakt met de ducking mee (Amplify-effect op de bus, los van het volume uit de instellingen).
static func _apply_amb_duck() -> void:
	var i := AudioServer.get_bus_index(BUS_AMB)
	if i < 0:
		return
	if AudioServer.get_bus_effect_count(i) == 0:
		if duck <= 0.001:
			return
		AudioServer.add_bus_effect(i, AudioEffectAmplify.new())
	var fx := AudioServer.get_bus_effect(i, 0) as AudioEffectAmplify
	if fx == null:
		return
	fx.volume_db = AMB_DUCK_DB * duck
	AudioServer.set_bus_effect_enabled(i, 0, duck > 0.001)

## Muziek aan (met infaden) of uit (uitfaden). Blijft spelen over scènewissels heen.
static func music(on: bool, fade := 2.5) -> void:
	if silent():
		return
	if not music_allowed(on):
		if inst != null and is_instance_valid(inst):
			inst._set_music(false, fade)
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
	duck = 0.0
	_tail = 0.0
	_apply_amb_duck()
	if inst == self:
		inst = null
