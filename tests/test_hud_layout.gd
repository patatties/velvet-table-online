extends "case_base.gd"
## Tafel-HUD layout (A1-A35, D89-D94/D97): schaal, veilige marges, één stijl, cursor en de volledige
## layoutmeting aan de echte tafel op 720p/1080p/1440p/3440x1440.

const HudLayout = preload("res://game/hud_layout.gd")
const Hud = preload("res://game/hud.gd")

func _run(script: String) -> Dictionary:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", script], out, true)
	return {"code": code, "text": "\n".join(out)}

## A31: HUD schaalt met de viewporthoogte (720p kleiner, 1080p basis, 1440p groter).
func test_hud_schaalt_met_viewporthoogte() -> void:
	assert_true(absf(HudLayout.scale_for(720.0) - 2.0 / 3.0) < 0.001, "720p = 0.67")
	assert_true(absf(HudLayout.scale_for(1080.0) - 1.0) < 0.001, "1080p = 1.0")
	assert_true(absf(HudLayout.scale_for(1440.0) - 4.0 / 3.0) < 0.001, "1440p = 1.33")
	for sz in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(2560, 1440), Vector2(3440, 1440)]:
		var v: Vector2 = HudLayout.virtual_size(sz)
		assert_true(absf(v.y - 1080.0) < 0.01, "%s: virtuele hoogte 1080" % str(sz))
	var safe := HudLayout.safe_rect(Vector2(3440, 1440))
	assert_true(absf(safe.size.x - 1920.0) < 0.01, "ultrawide: veilig vlak 16:9 in het midden")
	assert_true(safe.position.x > (3440.0 / (1440.0 / 1080.0) - 1920.0) * 0.5 - 0.01, "ultrawide: gecentreerd")

## A32/D97: marge en overlap-hulpjes.
func test_marge_en_overlap() -> void:
	var vp := Vector2(1920, 1080)
	assert_true(HudLayout.inside(Rect2(18, 18, 300, 200), vp), "binnen 12 px veilige marge")
	assert_true(not HudLayout.inside(Rect2(4, 18, 300, 200), vp), "buiten de marge is fout")
	assert_true(HudLayout.overlaps(Rect2(0, 0, 100, 100), Rect2(90, 90, 50, 50)), "overlap gedetecteerd")
	assert_true(not HudLayout.overlaps(Rect2(0, 0, 100, 100), Rect2(120, 0, 50, 50)), "gescheiden zones")
	assert_true(HudLayout.SAFE_MARGIN >= 12.0 and HudLayout.ZONE_SIDE * HudLayout.scale_for(720.0) >= 12.0, "ook op 720p minstens 12 px")

## A30: één paneelstijl voor alle HUD-panelen.
func test_een_paneelstijl() -> void:
	var a := HudLayout.panel_style(0.86)
	var b := HudLayout.panel_style(0.9)
	for sb in [a, b]:
		assert_eq(sb.border_width_left, 1, "dunne rand")
		assert_eq(sb.corner_radius_top_left, 12, "vaste radius")
		assert_true(sb.shadow_size <= 12, "matige schaduw")
	assert_eq(a.corner_radius_top_right, b.corner_radius_top_right)
	assert_focus_box(HudLayout.focus_box())

func assert_focus_box(f: StyleBoxFlat) -> void:
	assert_true(f.draw_center == false and f.border_width_left == 2, "focusring: alleen rand, 2 px")
	assert_true(f.border_color == HudLayout.UiTheme.GOLD_BRIGHT, "focusring goud")

## D90: cursor-drempel.
func test_cursor_drempel() -> void:
	assert_true(not HudLayout.cursor_should_hide(1.99, true), "voor 2 s zichtbaar")
	assert_true(HudLayout.cursor_should_hide(2.0, true), "na 2 s verborgen")
	assert_true(not HudLayout.cursor_should_hide(9.0, false), "niet tijdens menu/typn")

## De volledige meting aan de echte tafel.
func test_hud_layout_flow() -> void:
	var r := _run("res://tests/drivers/hud_layout_flow.gd")
	for line in r["text"].split("\n"):
		assert_true(not line.contains("SCRIPT ERROR") and not line.contains("Parse Error"), "geen scriptfout: " + line)
	assert_eq(r["code"], 0, "exitcode van hud_layout_flow: " + r["text"].right(3500))
	assert_true(r["text"].contains("HUD LAYOUT OK"), "HUD-layout aan de tafel: " + r["text"].right(3500))

## Log-opbouw: header niet dubbel (A14) en uitslag niet in de compacte weergave (A15).
func test_log_dedupe_en_bron() -> void:
	var src := FileAccess.get_file_as_string("res://game/hud.gd")
	assert_true(src.contains("A14") and src.contains("return                # A14"), "handkop niet dubbel in het log")
	assert_true(src.contains("kind != \"win\""), "uitslag niet in de compacte logweergave")
	assert_true(not src.contains("const LAST_KINDS := [\"fold\", \"check\", \"call\", \"bet\", \"raise\", \"allin\", \"board\", \"show\", \"win\", \"out\"]"), "uitslag niet ook in last_action")

## A33: reveal-hook in de HUD (pas na de eerste kaarten, gefaseerd).
func test_hud_verborgen_tot_deal() -> void:
	var src := FileAccess.get_file_as_string("res://game/hud.gd")
	assert_true(src.contains("A33") and src.contains("safe.visible = false"), "HUD start verborgen")
	assert_true(src.contains("func _reveal_ui") and src.contains("_show_own()"), "reveal na de eerste kaarten")
	assert_true(src.contains("tween_interval(delay)"), "gefaseerd infaden")
