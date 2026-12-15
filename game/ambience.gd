extends Node3D
## Omgevingsgeluid op het jachtdek in lagen: zee, golven tegen de romp, wind, tuigage en een lounge-laag (stereo), lantaarns
## (ruimtelijk, alleen als ze branden), af en toe verre meeuwen en het kraken van het schip. De mix verandert met de tijd
## van de dag (zon-hoogte van het jacht): overdag meer wind en meeuwen, bij schemer en nacht rustiger water, meer tuigage,
## lantaarns en het gemurmel van de lounge. Alles op de bus "Omgeving" (de Ambience-slider).

const Audio = preload("audio.gd")

var yacht
static var tension := 0.0         # 0..1 (Tension): zee, wind en lounge zakken weg, geen meeuwen of gekraak
const TENSE_DB := -26.0
## Lagen: naam -> [volume overdag dB, volume bij nacht dB]; zie day_factor().
const LAYERS := {
	"amb_sea": [-7.0, -9.0],
	"amb_hull": [-14.0, -11.0],
	"amb_wind": [-17.0, -22.0],
	"amb_rigging": [-21.0, -17.0],
	"amb_lounge": [-30.0, -19.0],
}

var _layers := {}   # naam -> AudioStreamPlayer
var _lanterns: Array = []
var _gull_t := 8.0
var _prev_roll_v := 0.0
var _prev_roll := 0.0
var _creak_cool := 0.0
var _fade := 0.0

func setup(p_yacht) -> void:
	yacht = p_yacht
	if Audio.silent():
		set_process(false)
		return
	for n in LAYERS:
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

func _process(delta: float) -> void:
	if yacht == null:
		return
	# rustig infaden bij het begin
	_fade = minf(1.0, _fade + delta / 3.0)
	var day := day_factor(yacht.elev_deg)
	for n in _layers:
		var p: AudioStreamPlayer = _layers[n]
		p.volume_db = lerpf(-60.0, layer_db(n, day), sqrt(_fade)) + TENSE_DB * tension
	# lantaarns: zacht geknisper zodra ze branden
	var k := clampf((3.0 - yacht.elev_deg) / 10.0, 0.0, 1.0)
	for p in _lanterns:
		if k > 0.05:
			if not p.playing and p.stream != null:
				p.play(randf() * 7.0)
			p.volume_db = linear_to_db(k) - 16.0
		elif p.playing:
			p.stop()
	if tension > 0.2:
		return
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

## Volume (dB) van een laag bij `day` (0 nacht .. 1 dag); vloeiend ertussen.
static func layer_db(layer: String, day: float) -> float:
	var l: Array = LAYERS[layer]
	return lerpf(float(l[1]), float(l[0]), day)
