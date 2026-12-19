extends Node3D
## Omgevingsgeluid per stage. Jacht: zee, golven tegen de romp, wind, tuigage en een lounge-laag (stereo), lantaarns
## (ruimtelijk, alleen als ze branden), af en toe verre meeuwen en het kraken van het schip; de mix verandert met de
## tijd van de dag. Binnenstages (penthouse, Monte Carlo-salon) hebben hun eigen laagmix (stadsdrukte / salonstemmen,
## zachte lucht, lampen) zonder meeuwen of kraken. Alles op de bus "Omgeving" (de Ambience-slider).

const Audio = preload("audio.gd")

var yacht
var _kind := "yacht"
var _layers_for_kind := {}
static var tension := 0.0         # 0..1 (Tension): sfeer zakt weg, geen meeuwen of gekraak
const TENSE_DB := -26.0
## Lagen van het jacht: naam -> [volume overdag dB, volume bij nacht dB]; zie day_factor().
const LAYERS := {
	"amb_sea": [-7.0, -9.0],
	"amb_hull": [-14.0, -11.0],
	"amb_wind": [-17.0, -22.0],
	"amb_rigging": [-21.0, -17.0],
	"amb_lounge": [-30.0, -19.0],
}
## Eigen laagmix per binnenstage (eerste getal = vroege avond, tweede = laat op de avond).
const KIND_LAYERS := {
	"yacht": LAYERS,
	"penthouse": {
		"amb_lounge": [-25.0, -19.0],   # geroezemoes uit de lounge
		"amb_wind": [-29.0, -25.0],     # stadslucht hoog boven de straat
		"amb_hull": [-34.0, -30.0],     # verkeersgerommel in de diepte
	},
	"salon": {
		"amb_lounge": [-23.0, -17.0],   # stemmen en spelers in de salon
		"amb_wind": [-37.0, -33.0],     # avondlucht buiten de ramen
	},
	## Terrace (PKR): water, wind en vogels, 12-18 dB onder het spelniveau (referentie -9 dB: bed op -21..-27 dB).
	"terrace": {
		"amb_sea": [-21.0, -23.0],
		"amb_wind": [-25.0, -27.0],
		"amb_birds": [-24.0, -26.0],
	},
}
## Spelniveau (dB) waartegen de terrace-omgeving 12-18 dB lager staat (zie work/notes/pkr_flow.md).
const GAME_REF_DB := -9.0
const TERRACE_BED_MIN := 12.0
const TERRACE_BED_MAX := 18.0

var _layers := {}   # naam -> AudioStreamPlayer
var _lanterns: Array = []
var _gull_t := 8.0
var _prev_roll_v := 0.0
var _prev_roll := 0.0
var _creak_cool := 0.0
var _fade := 0.0

static func layers_for(kind: String) -> Dictionary:
	return KIND_LAYERS.get(kind, LAYERS)

func setup(p_yacht) -> void:
	yacht = p_yacht
	_kind = str(yacht.get("ambience_kind")) if yacht.get("ambience_kind") != null else "yacht"
	if not KIND_LAYERS.has(_kind):
		_kind = "yacht"
	_layers_for_kind = layers_for(_kind)
	if Audio.silent():
		set_process(false)
		return
	for n in _layers_for_kind:
		_layers[n] = _loop(n)
	for l in yacht.lanterns:
		var p := AudioStreamPlayer3D.new()
		p.stream = Audio.stream("lantern")
		p.bus = Audio.BUS_AMB
		p.unit_size = 0.5
		p.max_distance = 6.0
		p.volume_db = -80.0
		p.attenuation_filter_cutoff_hz = 20500.0
		l.add_child(p)
		_lanterns.append(p)
	_gull_t = randf_range(5.0, 14.0)

func _loop(name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = Audio.stream(name)
	p.bus = Audio.BUS_AMB
	p.volume_db = -60.0
	add_child(p)
	if p.stream != null:
		p.play(randf() * 20.0)
	return p

func _day() -> float:
	if _kind == "yacht":
		return day_factor(yacht.elev_deg)
	if yacht.get("ambience_day") != null:
		return clampf(float(yacht.ambience_day), 0.0, 1.0)
	return 0.2

func _process(delta: float) -> void:
	if yacht == null:
		return
	# rustig infaden bij het begin
	_fade = minf(1.0, _fade + delta / 3.0)
	var day := _day()
	for n in _layers:
		var p: AudioStreamPlayer = _layers[n]
		p.volume_db = lerpf(-60.0, layer_db(n, day, _kind), sqrt(_fade)) + TENSE_DB * tension
	# lantaarns/kaarsen: zacht geknisper zodra ze branden (op het jacht bij schemer, binnen altijd)
	var k := clampf((3.0 - yacht.elev_deg) / 10.0, 0.0, 1.0) if _kind == "yacht" else 1.0
	for p in _lanterns:
		if k > 0.05:
			if not p.playing and p.stream != null:
				p.play(randf() * 7.0)
			p.volume_db = linear_to_db(k) - 16.0
		elif p.playing:
			p.stop()
	if tension > 0.2:
		return
	if _kind != "yacht" and _kind != "terrace":
		return          # geen meeuwen of scheepskraken in een penthouse of salon
	# verre meeuwen (minder als het donker wordt)
	_gull_t -= delta
	if _gull_t <= 0.0:
		_gull_t = randf_range(14.0, 38.0) / maxf(day_factor(yacht.elev_deg), 0.3)   # overdag vaker
		if yacht.elev_deg > -5.0:
			var a := randf() * TAU
			var dist := randf_range(35.0, 70.0)
			Audio.play_at(yacht.world, Vector3(cos(a) * dist, randf_range(10.0, 22.0), sin(a) * dist - 10.0), "gull",
				-6.0 + randf_range(-4.0, 1.0), 0.08, 18.0, Audio.BUS_AMB)
	# kraken: op de keerpunten van het overhellen
	_creak_cool -= delta
	if yacht.sway_on:
		var roll: float = yacht.ship.rotation.z
		var v := (roll - _prev_roll) / maxf(delta, 0.0001)
		if signf(v) != signf(_prev_roll_v) and _creak_cool <= 0.0 and randf() < 0.45:
			_creak_cool = randf_range(3.0, 7.0)
			var side := 1.0 if roll > 0.0 else -1.0
			var pos := Vector3(side * randf_range(4.0, 6.5), randf_range(0.2, 0.9), randf_range(-4.0, 2.0))
			Audio.play_at(yacht.ship, pos, "creak", -12.0 + randf_range(-4.0, 0.0), 0.12, 3.0, Audio.BUS_AMB)
		_prev_roll_v = v
		_prev_roll = roll

## 1 = vol daglicht, 0 = nacht, uit de zon-hoogte in graden (zelfde drempels als de lantaarns en meeuwen).
static func day_factor(elev_deg: float) -> float:
	return clampf((elev_deg + 4.0) / 14.0, 0.0, 1.0)

## Volume (dB) van een laag bij `day` (0 nacht .. 1 dag); vloeiend ertussen. `kind` = stage-soort (standaard jacht).
static func layer_db(layer: String, day: float, kind := "yacht") -> float:
	var table := layers_for(kind)
	if not table.has(layer):
		table = LAYERS
	var l: Array = table[layer]
	return lerpf(float(l[1]), float(l[0]), day)

## Hoeveel dB onder het spelniveau (GAME_REF_DB) staat een laag van een stage? (Terrace: 12-18 dB, CLD-012.)
static func bed_gap_db(layer: String, day: float, kind := "terrace") -> float:
	return GAME_REF_DB - layer_db(layer, day, kind)
