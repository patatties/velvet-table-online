extends Node
## Spanning in het geluid: staat er echt iets op het spel (grote pot of all-in, BigMoment), dan zakt de muziek weg
## achter een laagdoorlaatfilter, verdwijnt de zee en klinken een lage toon en een hartslag. Bij de uitslag stoppen die
## meteen en komen muziek en zee rustig terug. Gewone handen: niets.
## De muziek dempt met effecten op de muziekbus, dus los van het volume uit de instellingen; toon en hartslag spelen op
## de effectenbus en volgen die schuif. Praat er iemand, dan wijken ze (VOICE_DIP).

const Audio = preload("audio.gd")
const Ambience = preload("ambience.gd")
const BigMoment = preload("res://core/big_moment.gd")
const GameLog = preload("game_log.gd")

const RISE := 1.6              # s tot volle spanning
const DROP := 0.45             # s tot hartslag en toon weg zijn na de uitslag
const HUSH := 0.25             # s tot muziek en zee weg zijn als de fiches van een all-in landen ...
const HUSH_HOLD := 1.7         # ... en zo lang blijven ze dan minstens weg, ook als de pot klein is
const BACK := 2.8              # s tot muziek en zee terug zijn
const MUSIC_DB := -15.0
const LOWPASS_HZ := 650.0
const OPEN_HZ := 18000.0
const DRONE_DB := -13.0
const HEART_DB := -10.0
const VOICE_DIP := -6.0

var view
var target := 0.0              # 0 rust, 0,6 grote pot, 1 all-in
var duck := 0.0                # hoe ver muziek en zee weg zijn
var pulse := 0.0               # hoe ver toon en hartslag aan staan
var _hush := 0.0               # s die de stilte na een all-in nog minstens duurt
var hands_tense := 0           # voor tests en metingen
var _allin := false
var _dip := 0.0
var _drone: AudioStreamPlayer
var _heart: AudioStreamPlayer

func setup(p_view) -> void:
	view = p_view
	name = "Tension"
	var ctrl = view.ctrl
	ctrl.action_taken.connect(func(_s, e):
		_allin = _allin or str(e.get("t", "")) == "allin"
		_judge())
	ctrl.board_dealt.connect(func(_p, _c): _judge())
	ctrl.hand_started.connect(func(_h): _release())
	ctrl.hand_finished.connect(func(_r): _release())
	ctrl.session_finished.connect(func(_s): _release())
	if ctrl.has_signal("fast_forward_changed"):
		ctrl.fast_forward_changed.connect(func(_m): _judge())
	set_process(false)

## Gewenste spanning. live = spelers die nog meedoen; versneld na een eigen fold (ff > 1) blijft het rustig.
static func wanted(pot: int, big_blind: int, allin: bool, live: int, ff: float) -> float:
	if live < 2 or ff > 1.0:
		return 0.0
	var bb := float(pot) / maxi(big_blind, 1)
	if allin and bb >= BigMoment.TENSE_ALLIN_BB:
		return 1.0
	return 0.6 if bb >= BigMoment.TENSE_BB else 0.0

func _judge() -> void:
	var ctrl = view.ctrl
	if ctrl.hand == null:
		return
	var live := 0
	for s in ctrl.hand.seats:
		if s.in_hand and not s.folded:
			live += 1
	var ff = ctrl.get("ff_mult")
	var want := wanted(ctrl.pot_display_total(), int(ctrl.big_blind), _allin, live, float(ff) if ff != null else 1.0)
	if want > 0.0 and target == 0.0:
		hands_tense += 1
		if ctrl.get("log_tempo") == true:
			GameLog.info("SPANNING aan (%.1f), pot %d" % [want, ctrl.pot_display_total()])
	target = want
	if want > 0.0:
		set_process(true)

func _release() -> void:
	_allin = false
	if target > 0.0 and view.ctrl.get("log_tempo") == true:
		GameLog.info("SPANNING los")
	target = 0.0

## De fiches van een all-in liggen: meteen stil. Een en dezelfde demping als de spanning zelf, dus nooit dubbel.
func hush() -> void:
	_hush = HUSH_HOLD
	set_process(true)

func _process(dt: float) -> void:
	step(dt)
	_apply(dt)
	if target == 0.0 and _hush == 0.0 and duck == 0.0 and pulse == 0.0:
		_stop()
		set_process(false)

func step(dt: float) -> void:
	var want := 1.0 if _hush > 0.0 else target
	duck = move_toward(duck, want, dt / (BACK if want < duck else (HUSH if _hush > 0.0 else RISE)))
	_hush = maxf(0.0, _hush - dt)
	pulse = move_toward(pulse, target, dt / (RISE if target > pulse else DROP))

func _apply(dt: float) -> void:
	set_duck(duck)
	if Audio.silent():
		return
	if _drone == null:
		_drone = _loop("tension_drone")
		_heart = _loop("tension_heart")
	var talking: bool = Audio.speech_active.is_valid() and Audio.speech_active.call()
	_dip = move_toward(_dip, VOICE_DIP if talking else 0.0, dt * 30.0)
	var v := linear_to_db(maxf(smoothstep(0.0, 1.0, pulse), 0.0001))
	_drone.volume_db = DRONE_DB + v + _dip
	_heart.volume_db = HEART_DB + v + _dip
	for p in [_drone, _heart]:
		if pulse > 0.0 and not p.playing and p.stream != null:
			p.play()
		elif pulse == 0.0 and p.playing:
			p.stop()

## Muziek achter het filter en zachter, omgeving weg. 0 = alles zoals het was (effecten uit, geen rekentijd).
static func set_duck(k: float) -> void:
	Ambience.tension = k
	Audio.ensure_buses()
	var bus := AudioServer.get_bus_index(Audio.BUS_MUSIC)
	if AudioServer.get_bus_effect_count(bus) < 2:
		if k <= 0.0:
			return
		AudioServer.add_bus_effect(bus, AudioEffectLowPassFilter.new())
		AudioServer.add_bus_effect(bus, AudioEffectAmplify.new())
	var lp: AudioEffectLowPassFilter = AudioServer.get_bus_effect(bus, 0)
	lp.cutoff_hz = OPEN_HZ * pow(LOWPASS_HZ / OPEN_HZ, k)
	(AudioServer.get_bus_effect(bus, 1) as AudioEffectAmplify).volume_db = MUSIC_DB * k
	for e in 2:
		AudioServer.set_bus_effect_enabled(bus, e, k > 0.0)

func _loop(sound: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = Audio.stream(sound)
	p.bus = Audio.BUS_SFX
	p.volume_db = -80.0
	add_child(p)
	return p

func _stop() -> void:
	set_duck(0.0)
	for p in [_drone, _heart]:
		if p != null:
			p.stop()

## Van tafel weg (menu): het filter mag niet op de doorlopende muziek blijven staan.
func _exit_tree() -> void:
	_stop()
