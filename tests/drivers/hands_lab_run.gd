extends SceneTree
## Meetbank voor handen zonder venster: per personage rust en alle gebaren, met vaste seeds en een vaste tijdstap, dus
## dezelfde uitkomst bij elke run. Voor voor/na-vergelijking:
##   godot_console --headless --path . --script tests/drivers/hands_lab_run.gd [-- seconden [rust|gebaren]]
const T = preload("res://tests/test_hands.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var secs := float(args[0]) if args.size() > 0 else 120.0
	await process_frame      # tweens lopen pas als de wortel in de boom zit
	var t = T.new()
	var sum := {}
	for part in (["rust", "gebaren"] if args.size() < 2 else [args[1]]):
		for m in T.Catalog.count():
			var r: Dictionary = t.run_rest(m, secs) if part == "rust" else t.run_gestures(m)
			print("%s %s" % [part, T.Catalog.entry(m)["id"]], " ", _line(r))
			for k in r:
				var key: String = part + "/" + str(k)
				sum[key] = maxf(sum.get(key, 0.0), r[k]) if str(k).ends_with("_max") else sum.get(key, 0.0) + r[k]
		var tot := {}
		for k in sum:
			if k.begins_with(part + "/"):
				tot[k.get_slice("/", 1)] = sum[k]
		print("TOTAAL ", part, " ", _line(tot))
	quit()

static func _line(r: Dictionary) -> String:
	var n: float = maxf(r["n"], 1.0)
	return "sprong=%d (max %.0f mm) draai=%d (max %.0f gr) vilt>10mm=%.0f%% gem=%.1f mm max=%.0f mm fiches=%.0f%% vingers=%d mouw=%d/%d hoog=%.0f mm (max %.0f)" % [r["sprong"], r["sprong_max"] * 1000.0, r["draai"],
		rad_to_deg(r["draai_max"]), 100.0 * r["diep"] / n, 1000.0 * r["diep_som"] / n, r["diep_max"] * 1000.0, 100.0 * r["fiches"] / n, r["vingers"], r["mouw"], r["mouw_n"], 1000.0 * r["hoog_som"] / maxf(r["hoog_n"], 1.0), 1000.0 * r["hoog_max"]]
