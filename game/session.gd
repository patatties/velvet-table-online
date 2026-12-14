extends RefCounted
## Gegevens die van het hoofdmenu (of de opdrachtregel) naar de tafelscene gaan.
## Opdrachtregel (na `--`): --test --windowed --mute --no-input-capture --autoplay N
##   --bots K --stack S --seed N --fast --screenshot pad --maxtime SEC
##   --quality 0..3 --time 0..1 --freeze-time --no-sway --no-cinematic --view seat|overview|cine --res BxH --fps-report

static var num_bots := 3
static var start_stack := 1000
static var tempo := 1.0          # 1.0 = normaal; kleiner = snellere bots
static var test_mode := false
static var windowed := false
static var mute := false
static var no_input_capture := false
static var autoplay := 0
static var fast := false
static var rng_seed := -1
static var screenshot_path := ""
static var max_time := 0.0
static var quality := -1          # -1 = uit instellingen
static var time_override := -1.0  # 0..1; -1 = uit instellingen
static var freeze_time := false
static var no_sway := false
static var cinematic_off := false
static var window_size := Vector2i.ZERO
static var view_mode := ""        # "", "seat", "overview", "cine"
static var fps_report := false
static var screenshot_quit := false
static var speed_override := 0.0

static func parse_args(args: PackedStringArray) -> void:
	var i := 0
	while i < args.size():
		var a := args[i]
		match a:
			"--test": test_mode = true
			"--windowed": windowed = true
			"--mute": mute = true
			"--no-input-capture": no_input_capture = true
			"--fast": fast = true
			"--autoplay": autoplay = _int_arg(args, i); i += 1
			"--bots": num_bots = clampi(_int_arg(args, i), 1, 5); i += 1
			"--stack": start_stack = maxi(_int_arg(args, i), 100); i += 1
			"--seed": rng_seed = _int_arg(args, i); i += 1
			"--screenshot": screenshot_path = args[i + 1] if i + 1 < args.size() else ""; i += 1
			"--maxtime": max_time = float(_int_arg(args, i)); i += 1
			"--quality": quality = clampi(_int_arg(args, i), 0, 3); i += 1
			"--time": time_override = clampf(float(args[i + 1]) if i + 1 < args.size() else 0.0, 0.0, 1.0); i += 1
			"--freeze-time": freeze_time = true
			"--no-sway": no_sway = true
			"--no-cinematic": cinematic_off = true
			"--fps-report": fps_report = true
			"--screenshot-quit": screenshot_quit = true
			"--speed": speed_override = float(args[i + 1]) if i + 1 < args.size() else 0.0; i += 1
			"--view": view_mode = args[i + 1] if i + 1 < args.size() else ""; i += 1
			"--res":
				var parts := (args[i + 1] if i + 1 < args.size() else "").split("x")
				if parts.size() == 2:
					window_size = Vector2i(int(parts[0]), int(parts[1]))
				i += 1
		i += 1

static func _int_arg(args: PackedStringArray, i: int) -> int:
	return int(args[i + 1]) if i + 1 < args.size() else 0

static func blinds() -> Vector2i:
	var bb := maxi(10, int(round(start_stack / 100.0 / 5.0)) * 5)
	return Vector2i(maxi(5, bb / 2), bb)
