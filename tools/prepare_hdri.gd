extends SceneTree
## Zet een Poly Haven-HDRI (equirectangulair .hdr/.exr) om naar een bovenste-halve-bol-uitsnede voor de lucht.
## De onderkant (zee) tekenen we zelf, dus alleen de lucht tot iets onder de horizon wordt bewaard.
## Meldt ook waar de zon staat (azimut/hoogte), zodat yacht.gd de HDRI kan draaien naar onze zonsrichting.
##
## gebruik (vanuit mod\ of een worktree):
##   godot_console --headless --path . --script tools/prepare_hdri.gd -- --src <pad.hdr> --out res://assets/environment/sky/<naam>.exr
##       [--width 6144] [--below 8]  (graden onder de horizon die mee moeten)  [--preview <pad.png>]

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var src := ""
	var out := ""
	var width := 6144
	var below := 8.0
	var preview := ""
	var i := 0
	while i < a.size():
		match a[i]:
			"--src": src = a[i + 1]; i += 1
			"--out": out = a[i + 1]; i += 1
			"--width": width = int(a[i + 1]); i += 1
			"--below": below = float(a[i + 1]); i += 1
			"--preview": preview = a[i + 1]; i += 1
		i += 1
	var img := Image.load_from_file(src)
	if img == null:
		printerr("kan %s niet laden" % src)
		quit(1)
		return
	img.convert(Image.FORMAT_RGBF)
	var w := img.get_width()
	var h := img.get_height()
	# zon zoeken: helderste pixel boven de horizon (op een verkleinde kopie)
	var small := img.duplicate() as Image
	small.resize(1024, 512, Image.INTERPOLATE_BILINEAR)
	var best := -1.0
	var bx := 0
	var by := 0
	for y in 256:
		for x in 1024:
			var c := small.get_pixel(x, y)
			var l := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
			if l > best:
				best = l
				bx = x
				by = y
	var az := (bx + 0.5) / 1024.0 * 360.0
	var el := 90.0 - (by + 0.5) / 512.0 * 180.0
	print("zon: u=%.4f azimut(u*360)=%.1f hoogte=%.1f lum=%.1f" % [(bx + 0.5) / 1024.0, az, el, best])
	# uitsnede: van zenit tot `below` graden onder de horizon
	var rows := int(round(h * (90.0 + below) / 180.0))
	var crop := img.get_region(Rect2i(0, 0, w, rows))
	var nh := int(round(float(rows) * width / w))
	crop.resize(width, nh, Image.INTERPOLATE_CUBIC)
	crop.convert(Image.FORMAT_RGBH)
	var abs_out := ProjectSettings.globalize_path(out) if out.begins_with("res://") else out
	var err := crop.save_exr(abs_out, false)
	print("opgeslagen: %s (%dx%d, fout %d)" % [abs_out, width, nh, err])
	if preview != "":
		var p := crop.duplicate() as Image
		p.resize(1536, int(1536.0 * nh / width), Image.INTERPOLATE_BILINEAR)
		p.convert(Image.FORMAT_RGBF)
		for y in p.get_height():
			for x in p.get_width():
				var c := p.get_pixel(x, y)
				p.set_pixel(x, y, Color(c.r / (1.0 + c.r), c.g / (1.0 + c.g), c.b / (1.0 + c.b)).linear_to_srgb())
		p.convert(Image.FORMAT_RGB8)
		p.save_png(preview)
	quit()
