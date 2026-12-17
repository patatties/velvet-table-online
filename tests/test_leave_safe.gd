extends "case_base.gd"
## Weg van tafel mag nooit hangen: niet op het menupersonage (driver menu_loop) en niet op een trage, vaste of kapotte schijf. Het
## saldo klopt dan toch, of het spel zegt dat het nog niet is opgeslagen.

const Roster = preload("res://game/store/roster.gd")
const Bankroll = preload("res://game/store/bankroll.gd")
const DiskWork = preload("res://game/store/disk_work.gd")

var _dir := OS.get_user_data_dir().path_join("test_leave_%d" % OS.get_process_id())
var _file := _dir.path_join("characters.cfg")
var _env := OS.get_environment("VT_ROSTER_FILE")

func _begin():
	_wipe()
	DirAccess.make_dir_recursive_absolute(_dir)
	OS.set_environment("VT_ROSTER_FILE", _file)
	Roster.use(null)
	Bankroll._seat = {}
	return Roster.current()

func _end() -> void:
	DiskWork.limit_ms = 2000
	DiskWork.settle()
	_wipe()
	OS.set_environment("VT_ROSTER_FILE", _env)
	Roster.use(null)
	Bankroll._seat = {}

func _wipe() -> void:
	DiskWork.settle()          # afrekenen wordt op de werkdraad geschreven
	if DirAccess.dir_exists_absolute(_dir):
		DirAccess.remove_absolute(_file + ".tmp")
		for f in DirAccess.get_files_at(_dir):
			DirAccess.remove_absolute(_dir.path_join(f))
		DirAccess.remove_absolute(_dir)

func _on_disk() -> Array:
	var raw = Roster.new(_file)
	return [raw.chips(), raw.at_table()]

func _ms(f: Callable) -> int:
	var t0 := Time.get_ticks_msec()
	f.call()
	return Time.get_ticks_msec() - t0

func test_menu_naar_tafel_en_terug_tientallen_keren() -> void:
	_wipe()
	DirAccess.make_dir_recursive_absolute(_dir)
	OS.set_environment("VT_ROSTER_FILE", _file)
	OS.set_environment("VT_MENU_3D", "1")
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/drivers/menu_loop.gd", "--", "--rounds", "30"], out, true)
	OS.unset_environment("VT_MENU_3D")
	var text := "\n".join(out)
	assert_eq(code, 0, text.right(2500))
	assert_true(text.contains("LUS OK") and not text.contains("SCRIPT ERROR"), text.right(2500))
	_end()

func test_volgorde_blijft_en_in_de_rij_zetten_wacht_niet() -> void:
	var got: Array = []
	var ms := _ms(func():
		for i in 5:
			DiskWork.later(_file, func():
				OS.delay_msec(60)
				got.append(i)))
	assert_true(ms < 50, "in de rij zetten wacht niet (%d ms)" % ms)
	assert_true(DiskWork.settle(_file))
	assert_eq(got, [0, 1, 2, 3, 4])

## Snelle handen op een trage schijf: de rij loopt niet op, en geen hand raakt zoek.
func test_veel_handen_op_een_trage_schijf() -> void:
	var r = _begin()
	Bankroll.sit(600)
	DiskWork.later(_file, func(): OS.delay_msec(300))
	for k in 200:
		Bankroll.hand_done(k + 1, 500 + k)
	Bankroll.leave(777)
	var ms := _ms(func(): assert_true(DiskWork.settle(_file), "op tijd klaar"))
	assert_true(ms < 900, "200 handen in een keer geschreven (%d ms)" % ms)
	assert_eq(_on_disk(), [1177, 0])
	assert_eq(Roster.new(_file).stats()["hands"], 200, "elke hand geteld")
	_end()

func test_schijf_zit_vast_bij_het_vertrek() -> void:
	var r = _begin()
	assert_eq(Bankroll.sit(600), 600)
	DiskWork.limit_ms = 150
	DiskWork.later(_file, func(): OS.delay_msec(1500))      # een schrijfopdracht die blijft hangen
	var ms := _ms(func():
		Bankroll.hand_done(1, 800)
		Bankroll.leave(750))
	assert_true(ms < 60, "weg van tafel wacht niet op de schijf (%d ms)" % ms)
	assert_eq([r.chips(), r.at_table()], [1150, 0], "in het spel klopt de balans meteen")
	ms = _ms(func(): assert_true(not r.rename(r.active_id(), "Vast"), "niet schrijven zolang het bestand vastzit"))
	assert_true(ms < 400, "hooguit een keer kort wachten (%d ms)" % ms)
	ms = _ms(func(): assert_eq(Bankroll.sit(500), 500, "spelen kan gewoon"))
	assert_true(ms < 60, "daarna wacht niemand er meer op (%d ms)" % ms)
	assert_true(Bankroll.uncounted, "en het spel weet dat deze sessie niet telt")
	Bankroll.leave(0)
	assert_eq([r.chips(), r.at_table()], [1150, 0], "een sessie die niet telt kost ook niets")
	r._check_owed()
	assert_true(r.unsaved(), "gemeld zolang het niet op schijf staat")
	OS.delay_msec(1600)
	assert_true(DiskWork.settle(_file), "de schijf doet het weer")
	r._check_owed()
	assert_true(not r.unsaved())
	assert_eq(_on_disk(), [1150, 0], "alsnog goed op schijf, niet dubbel")
	_end()

func test_schrijven_mislukt_bij_het_vertrek() -> void:
	var r = _begin()
	Bankroll.sit(600)
	DirAccess.make_dir_absolute(_file + ".tmp")              # schrijven lukt nu niet
	Bankroll.leave(900)
	assert_true(DiskWork.settle(_file))
	assert_eq([r.chips(), r.at_table()], [1300, 0])
	assert_eq(_on_disk(), [400, 600], "nog de oude stand")
	r._check_owed()                                          # ziet de fout en probeert opnieuw
	assert_true(r.unsaved())
	DiskWork.settle(_file)
	assert_eq(Bankroll.sit(500), 500, "spelen kan, zonder dat het telt")
	assert_true(Bankroll.uncounted)
	assert_eq([r.chips(), r.at_table()], [1300, 0])
	DirAccess.remove_absolute(_file + ".tmp")
	r._check_owed()
	DiskWork.settle(_file)
	r._check_owed()
	assert_true(not r.unsaved())
	assert_eq(_on_disk(), [1300, 0], "nieuwe poging gelukt, een keer verrekend")
	assert_eq(Bankroll.sit(500), 500)
	assert_true(not Bankroll.uncounted, "telt weer mee")
	Bankroll.leave(500)
	DiskWork.settle(_file)
	assert_eq(_on_disk(), [1300, 0])
	_end()

## Een andere wijziging neemt mee wat er nog openstond.
func test_andere_wijziging_neemt_de_balans_mee() -> void:
	var r = _begin()
	Bankroll.sit(600)
	DirAccess.make_dir_absolute(_file + ".tmp")
	Bankroll.leave(900)
	DiskWork.settle(_file)
	DirAccess.remove_absolute(_file + ".tmp")
	assert_true(r.rename(r.active_id(), "Mee"))
	assert_eq(_on_disk(), [1300, 0])
	assert_true(not r.unsaved())
	_end()
