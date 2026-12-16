extends "case_base.gd"
## Hoe lang houdt de uitbetaling de volgende hand op? Speelt de echte WinChips, ChipStack en DealerActor na op een eigen
## klok (vaste stapjes van 1/60 s), dus de uitkomst hangt niet af van hoe druk de pc is.

const WinChips = preload("res://game/win_chips.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const Dealer = preload("res://game/dealer.gd")
const DealerActor = preload("res://game/avatar/dealer_actor.gd")
const Builder = preload("res://game/avatar/rocketbox_avatar_builder.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Dims = preload("res://game/table_dims.gd")
const NEEDS_TREE := true     # zie run_tests.gd
const DT := 1.0 / 60.0
const PAUSE := 3.0           # TableController.hand_pause: zo snel mag de volgende hand komen

## Klok met de hand: timers en tweens lopen alleen als de test een stap zet.
class Clock extends RefCounted:
	var t := 0.0
	var timers: Array = []
	var tweens: Array = []
	func after(sec: float, fn: Callable) -> void:
		timers.append([t + sec, fn])
	func tween(tw: Tween) -> Tween:
		tw.pause()
		tweens.append(tw)
		return tw
	func step(dt: float) -> void:
		t += dt
		for e in timers.filter(func(x): return x[0] <= t):
			timers.erase(e)
			e[1].call()
		for tw in tweens.duplicate():
			if not tw.is_valid() or not tw.custom_step(dt):
				tweens.erase(tw)

class Chips extends WinChips:
	var clock
	func _after(sec: float, fn: Callable) -> void:
		clock.after(sec, fn)

class FakeDealer extends RefCounted:
	var clock
	func gestures_on() -> bool: return true
	func push(_to) -> void: pass
	func when(_ev: String, fn: Callable, _cap: float) -> void: clock.after(0.18, fn)

class FakeCtrl extends RefCounted:
	var big_blind := 10
	var expected_total := 6000
	var disp_stack: Array = []
	var ff_mult := 1.0

class FakeView extends Node3D:
	const POT_POS := Vector3(0, 0, 0)
	const TRAY_POS := Vector3(0, 0, -0.4)
	var ship: Node3D
	var seats: Array = []
	var ctrl
	var dealer
	var clock
	var director = null
	var plates = null
	var reward = null
	func spd() -> float: return 1.0
	func _refresh_seat(_i: int) -> void: pass
	func _tween_on(n: Node) -> Tween: return clock.tween(n.create_tween())

## Speelt een uitslag af. -> {"secs": tot WinChips klaar is, "grows": aantal keer dat een stack groeide, "apart": kleinste
## afstand tussen teruggave en pot als ze allebei aangekomen zijn, "shown": eindstand per stoel}
func _play(result: Dictionary, stacks: Array) -> Dictionary:
	var clock := Clock.new()
	var v := FakeView.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	v.clock = clock
	v.ship = v
	v.ctrl = FakeCtrl.new()
	v.dealer = FakeDealer.new()
	v.dealer.clock = clock
	var grows := [0]
	for i in stacks.size():
		var st := ChipStack.new(false)
		v.add_child(st)
		st.set_process(false)
		v.ctrl.disp_stack.append(stacks[i] + result["payouts"][i])
		var a := TAU * i / stacks.size()
		var dir := Vector3(sin(a), 0, cos(a))
		v.seats.append({"stack": st, "bet_pos": dir * 0.8, "stack_pos": dir})
		st.position = dir
		st.grown.connect(func(): grows[0] += 1)
	var w := Chips.new()
	w.clock = clock
	v.add_child(w)
	w.setup(v)
	var last := {}
	w.stack_counted.connect(func(i: int, n: int): last[i] = n)
	var showdown: bool = result.get("showdown", false)
	w.start(result, WinChips.SHOW_WAIT if showdown else WinChips.FOLD_WAIT)
	var apart := INF
	while w.busy() and clock.t < 20.0:
		clock.step(DT)
		var lying: Array = w._piles.filter(func(p): return is_instance_valid(p) and not p.is_queued_for_deletion())
		if lying.size() == 2:
			apart = lying[0].position.distance_to(lying[1].position)
		for d in v.seats:
			d["stack"]._process(DT)
	var out := {"secs": clock.t, "grows": grows[0], "apart": apart, "shown": last}
	v.get_parent().remove_child(v)
	v.free()
	return out

func _fold(won: int, refund: int) -> Dictionary:
	return {"payouts": [won + refund, 0, 0], "won": [won, 0, 0], "refunds": [refund, 0, 0], "winners": [0], "showdown": false}

func test_iedereen_past_is_klaar_voor_de_volgende_hand() -> void:
	var old := ChipStack.unit
	ChipStack.unit = 10
	for c in [[10, 5], [25, 20], [120, 61], [200, 300], [390, 1000], [75, 1830]]:
		var r := _play(_fold(c[0], c[1]), [900, 1000, 1000])
		assert_true(r["secs"] <= PAUSE, "pot %d met %d terug: fiches klaar na %.2f s (hoogstens %.1f)" % [c[0], c[1], r["secs"], PAUSE])
		assert_eq(r["shown"].get(0), 900 + c[0] + c[1], "de stack komt goed uit")
		# de teruggave maakt het hoogstens een fractie langer dan dezelfde pot zonder
		var bare := _play(_fold(c[0], 0), [900, 1000, 1000])
		# (0,65: de willekeurige draai van het potje, WinChips._slide, scheelt een paar honderdsten in de springafstand)
		assert_true(r["secs"] <= bare["secs"] + 0.65, "pot %d met %d terug: %.2f s, zonder teruggave %.2f s" % [c[0], c[1], r["secs"], bare["secs"]])
	ChipStack.unit = old

func test_teruggave_blijft_een_eigen_stapeltje() -> void:
	var r := _play(_fold(120, 61), [900, 1000, 1000])
	assert_eq(r["grows"], 1, "teruggave en pot springen samen op de stack")
	assert_true(r["apart"] != INF and r["apart"] > ChipStack.CHIP_R * 2.0, "naast elkaar, niet in elkaar (%.3f m)" % r["apart"])
	var list := WinChips.streams(_fold(120, 61))
	assert_eq(list.filter(func(s): return s["refund"]).map(func(s): return s["amount"]), [61], "de teruggave is geen winst")

func test_teruggave_van_de_verliezer_wacht_nergens_op() -> void:
	var r := _play({"payouts": [400, 200, 0], "won": [400, 0, 0], "refunds": [0, 200, 0], "winners": [0], "showdown": true}, [0, 0, 1000])
	assert_eq(r["grows"], 2)
	assert_eq(r["shown"], {0: 400, 1: 200})
	assert_true(r["secs"] < 5.0)

func test_dealer_houdt_de_volgende_hand_niet_op() -> void:
	var fold := WinChips.streams(_fold(10, 5))
	assert_eq(WinChips.pot_waves(fold), 1, "een teruggave is geen extra pot")
	assert_eq(WinChips.shuffle_at(fold, false), WinChips.shuffle_at(WinChips.streams(_fold(10, 0)), false))
	assert_true(not Dealer.shuffle_fits(WinChips.shuffle_at(fold, false), PAUSE), "een schudgebaar past niet meer voor de volgende hand")
	assert_true(Dealer.shuffle_fits(WinChips.shuffle_at(fold, false), 6.0), "wel als er tijd is")
	# de constante klopt met het echte gebaar
	var a := DealerActor.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(a)
	a.setup(Builder.new().build(AvatarAppearance.preset_for_model(0)), true, 3)
	var rim := PackedFloat32Array()
	for k in 13:
		rim.append(Dims.SEAT_RIM)
	a.set_rim(rim)
	a.set_process(false)
	a.gesture_shuffle()
	assert_true(a.busy(), "hij schudt")
	var t := 0.0
	while a.busy() and t < 10.0:
		a._g_tween.custom_step(DT)
		t += DT
	assert_true(absf(t - DealerActor.SHUFFLE_SECS) < 0.1, "schudden duurt %.2f s, SHUFFLE_SECS %.2f" % [t, DealerActor.SHUFFLE_SECS])
	a.get_parent().remove_child(a)
	a.free()
