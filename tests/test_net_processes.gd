extends "case_base.gd"
## Start de echte game twee keer als kindproces (headless, testmodus, loopback): één met --host en één met
## --join, beide met --autoplay (eigen stoel via bot-logica). Controleert exitcodes, chipbehoud bij de host
## en dat de client geen afwijkingen zag. Stil, zonder venster, zonder input te vangen.

## Poort willekeurig en vrij (free_udp_port), zodat parallelle Godot-runs niet botsen; het spel zelf houdt 47610.

func _spawn(args: Array) -> Dictionary:
	var full := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--"] + args
	return OS.execute_with_pipe(OS.get_executable_path(), full, false)

func _drain(p: Dictionary, out: Array) -> void:
	for key in ["stdio", "stderr"]:
		var f: FileAccess = p.get(key)
		if f == null:
			continue
		while true:
			var buf := f.get_buffer(4096)
			if buf.is_empty():
				break
			out[0] += buf.get_string_from_utf8()

func test_host_en_client_als_aparte_processen() -> void:
	var port := free_udp_port()
	var common := ["--test", "--windowed", "--mute", "--no-input-capture", "--fast", "--maxtime", "90"]
	var host := _spawn(common + ["--host", "--port", str(port), "--bind", "127.0.0.1", "--min-players", "2",
		"--autoplay", "6", "--bots", "1", "--seed", "21", "--name", "Hester"])
	assert_true(host.has("pid"), "host gestart")
	OS.delay_msec(1500)
	# de client speelt na een eigen fold versneld af ("After I fold": alleen lokale weergave, de host bepaalt het tempo)
	var client := _spawn(common + ["--join", "127.0.0.1:%d" % port, "--autoplay", "6", "--name", "Joris", "--after-fold", "skip"])
	assert_true(client.has("pid"), "client gestart")
	var hout := [""]
	var cout := [""]
	var t0 := Time.get_ticks_msec()
	while (OS.is_process_running(host["pid"]) or OS.is_process_running(client["pid"])) and Time.get_ticks_msec() - t0 < 100000:
		_drain(host, hout)
		_drain(client, cout)
		OS.delay_msec(20)
	_drain(host, hout)
	_drain(client, cout)
	for p in [host, client]:
		if OS.is_process_running(p["pid"]):
			OS.kill(p["pid"])      # alleen onze eigen kindprocessen
	var hcode := OS.get_process_exit_code(host["pid"])
	var ccode := OS.get_process_exit_code(client["pid"])
	assert_eq(hcode, 0, "exitcode host: " + hout[0].right(800))
	assert_eq(ccode, 0, "exitcode client: " + cout[0].right(800))
	assert_true(hout[0].contains("\"violations\":0") and hout[0].contains("\"hands\":6"), "host: 6 handen, geen chip-schendingen")
	assert_true(cout[0].contains("\"desyncs\":0") and cout[0].contains("\"invalid\":0"), "client: zelfde publieke toestand, geen rommel")
	assert_true(cout[0].contains("welkom, stoel 1"), "client kreeg stoel 1")
	assert_true(cout[0].contains("FASTFORWARD x"), "client foldde en speelde de rest van de hand versneld af (zonder afwijkingen)")
	for line in (hout[0] + cout[0]).split("\n"):
		if line.contains("ERROR") or line.contains("SCRIPT ERROR"):
			assert_true(false, "fout in uitvoer: " + line)
