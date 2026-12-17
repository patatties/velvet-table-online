extends "case_base.gd"
## De melding na een hand: verschijnt tussen twee handen, nooit tijdens de eigen beurt, verdwijnt zodra er gedeeld wordt,
## en het paneel met de dagdoelen bouwt zich op uit het profiel.

const Profile = preload("res://game/store/profile.gd")
const RewardToast = preload("res://game/store/reward_toast.gd")
const GoalsPanel = preload("res://game/store/goals_panel.gd")
const HandAwards = preload("res://game/store/hand_awards.gd")
const Goals = preload("res://game/store/goals.gd")

const NEEDS_TREE := true     # zie run_tests.gd

class FakeCtrl extends Node:
	signal hand_finished(result: Dictionary)
	signal hand_started(hand)
	signal turn_started(seat: int, is_human: bool, seconds: float)
	signal turn_ended(seat: int)
	var table
	var human_seat := 0
	var hands_played := 0

const LINES := [{"reason": "hand_played", "amount": 2, "text": "Hand played"}, {"reason": "pot_won", "amount": 4, "text": "Pot won"}]

func _root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root

func test_melding_volgt_de_beurt_en_de_nieuwe_hand() -> void:
	var c := FakeCtrl.new()
	var awards := Node.new()
	awards.set_script(load("res://game/store/hand_awards.gd"))
	var t: CanvasLayer = RewardToast.attach(_root(), c, awards)
	t.show_lines(LINES, 6, 0.0)
	assert_true(t.is_showing(), "tussen twee handen zichtbaar")
	assert_true(t._head.text.contains("6"), "totaal in de kop")
	c.hand_started.emit(null)
	assert_true(not t.is_showing(), "weg zodra er gedeeld wordt")
	c.turn_started.emit(0, true, 30.0)
	t.show_lines(LINES, 6, 0.0)
	assert_true(not t.is_showing(), "nooit tijdens de eigen beurt")
	c.turn_ended.emit(0)
	t.show_lines(LINES, 6, 0.0)
	assert_true(t.is_showing(), "weer zichtbaar na de beurt")
	c.turn_started.emit(0, true, 30.0)
	assert_true(not t.is_showing(), "verdwijnt als de beurt begint")
	c.turn_started.emit(2, false, 0.0)
	assert_true(not t._my_turn, "een bot aan de beurt hindert niet")
	t.queue_free()
	awards.free()
	c.free()

func test_melding_komt_van_de_awarder() -> void:
	var p := Profile.new(ProjectSettings.globalize_path("user://test_econ_toast_profile.cfg"))
	var c := FakeCtrl.new()
	var a := HandAwards.attach(c, p)
	var t: CanvasLayer = RewardToast.attach(_root(), c, a)
	a.awarded.emit(LINES, 6, 1)
	assert_true(t._gen > 0, "de melding is gevraagd")
	a.awarded.emit(LINES, 0, 2)       # niets erbij gekomen: geen melding
	t.queue_free()
	c.free()

func test_doelenpaneel_toont_drie_doelen_en_mijlpalen() -> void:
	var path := ProjectSettings.globalize_path("user://test_econ_panel_profile.cfg")
	var p := Profile.new(path)
	var panel := GoalsPanel.new()
	panel.setup(p)
	_root().add_child(panel)
	var rows := panel._box.get_child_count()
	assert_eq(rows, 1 + 3 + 1 + 1 + Goals.next_milestones(p).slice(0, 3).size(), "kop, drie doelen, scheiding, kop, mijlpalen")
	Goals.record(p, {"played": true, "won": 5, "hole": []})
	await panel.get_tree().process_frame
	assert_eq(panel._box.get_child_count(), rows, "ververst zonder extra rijen")
	var narrow := GoalsPanel.new()
	narrow.show_milestones = false
	narrow.setup(p)
	assert_eq(narrow._box.get_child_count(), 1 + 3)
	narrow.free()
	panel.queue_free()
	for e in ["", ".bak", ".tmp"]:
		for q in [path, ProjectSettings.globalize_path("user://test_econ_toast_profile.cfg")]:
			if FileAccess.file_exists(q + e):
				DirAccess.remove_absolute(q + e)
