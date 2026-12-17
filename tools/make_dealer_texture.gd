extends SceneTree
## Maakt de dealerkleding van de Rocketbox-personages die dealer kunnen zijn (Catalog.DEALERS): een net zwart gilet
## met satijnen biezen, V-hals, knopen, borstembleem en taille over een kraakhel wit overhemd met kraag, manchetten en
## en een zwarte broek. De vlinderdas is een klein 3D-mesje op de hals (zie dealer_actor.gd).
## Aanpak: de atlastriangels van het Body-oppervlak worden in rusthouding (T/A-pose) gerasterd; per texel volgt de
## 3D-plek op het lichaam, en die bepaalt of er gilet, overhemd of broek komt. Zo volgen de armsgaten, de V-hals en de
## schouderbandjes de echte vorm van elk model (ook al verschillen de UV-atlassen per model). De plooien komen uit de
## originele helderheid (verschil met een vervaagde versie), zodat patronen en kleuren van het oude jasje verdwijnen.
## Uitvoer: assets/avatars/dealer/<id>_body_color.webp (daarna `--import`).
##   godot_console --headless --path . --script tools/make_dealer_texture.gd [-- id ...]
##   VEST_MAP=<pad.png> zet daarnaast een regio-kaart (debug) neer.

func _init() -> void:
	var want := OS.get_cmdline_user_args()
	for id in (Array(want) if not want.is_empty() else MODELS):
		_make(String(id))
	quit(0)

const MODELS := ["bf01", "fa09", "fa05", "bf04", "bf02"]

var _blur := PackedFloat32Array()
var _w := 0

func _make(id: String) -> void:
	var out_path: String = ProjectSettings.globalize_path("res://assets/avatars/dealer/%s_body_color.webp" % id)
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	var src := "res://assets/avatars/rocketbox/%s/body_color.webp" % id
	var tex: Texture2D = load(src)
	if tex == null:
		print("bron ontbreekt: ", src); return
	var im: Image = tex.get_image()
	if im.is_compressed():
		im.decompress()
	im.convert(Image.FORMAT_RGBA8)
	var w := im.get_width()
	var h := im.get_height()
	var lum := PackedFloat32Array()
	lum.resize(w * h)
	for y in h:
		for x in w:
			var c0 := im.get_pixel(x, y)
			lum[y * w + x] = c0.r * 0.3 + c0.g * 0.59 + c0.b * 0.11
	_blur = _box_blur(lum, w, h, maxi(w / 160, 2))
	_w = w
	var scn: PackedScene = load("res://assets/avatars/rocketbox/%s/%s.scn" % [id, id])
	var inst: Node = scn.instantiate()
	var body: MeshInstance3D = inst.find_child("Body", true, false)
	if body == null:
		print("geen Body: ", id); return
	var arr := body.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var out_im: Image = im.duplicate()
	var map_im: Image = im.duplicate()
	var want_map := OS.get_environment("VEST_MAP")
	var mask := PackedByteArray()
	mask.resize(w * h)
	var covered := PackedByteArray()
	covered.resize(w * h)
	var painted := 0
	for t in range(0, idx.size(), 3):
		var ia := idx[t]; var ib := idx[t + 1]; var ic := idx[t + 2]
		var ua: Vector2 = uvs[ia]; var ub: Vector2 = uvs[ib]; var uc: Vector2 = uvs[ic]
		var minx := int(floor(minf(ua.x, minf(ub.x, uc.x)) * w)) - 1
		var maxx := int(ceil(maxf(ua.x, maxf(ub.x, uc.x)) * w)) + 1
		var miny := int(floor(minf(ua.y, minf(ub.y, uc.y)) * h)) - 1
		var maxy := int(ceil(maxf(ua.y, maxf(ub.y, uc.y)) * h)) + 1
		var pa := verts[ia]; var pb := verts[ib]; var pc := verts[ic]
		var na := norms[ia]; var nb := norms[ib]; var nc := norms[ic]
		for y in range(maxi(miny, 0), mini(maxy, h - 1) + 1):
			for x in range(maxi(minx, 0), mini(maxx, w - 1) + 1):
				var q := Vector2((x + 0.5) / w, (y + 0.5) / h)
				var bw := _bary(q, ua, ub, uc)
				if bw.x < -0.001 or bw.y < -0.001 or bw.z < -0.001:
					continue
				covered[y * w + x] = 1
				var p: Vector3 = pa * bw.x + pb * bw.y + pc * bw.z
				var n: Vector3 = (na * bw.x + nb * bw.y + nc * bw.z)
				var c := im.get_pixel(x, y)
				var l := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
				var bl := _blur[y * w + x]
				var col = _shade(p, n, c, l, bl, x, y)
				if col != null:
					col.a = c.a
					out_im.set_pixel(x, y, col)
					mask[y * w + x] = 1
					painted += 1
				if want_map != "":
					var mc = _mapcol(p, n, c)
					if mc != null:
						map_im.set_pixel(x, y, mc)
	if want_map != "":
		map_im.save_png(want_map)
	_dilate(out_im, mask, covered, w, h)
	var err: int = out_im.save_webp(out_path, true, 0.92)
	print("dealertextuur: ", out_path, " (", err, "), ", painted, " texels")

## Vult niet door de mesh gedekte texels (UV-padding rond de eilanden) vanuit de geschilderde rand, anders blijft
## de oude kledingkleur als gekleurde strepen langs de naden en op de schouders zichtbaar door filteren/mipmaps.
static func _dilate(im: Image, mask: PackedByteArray, covered: PackedByteArray, w: int, h: int) -> void:
	var data := im.get_data()
	var stride := 4
	var que: PackedInt32Array = PackedInt32Array()
	for y in range(1, h - 1):
		var row := y * w
		for x in range(1, w - 1):
			var i := row + x
			if mask[i] != 0:
				que.append(i)
	var head := 0
	while head < que.size():
		var i := que[head]
		head += 1
		var b := i * stride
		var r := data[b]; var g := data[b + 1]; var bl := data[b + 2]
		for off in [-1, 1, -w, w]:
			var j: int = i + off
			if j < 0 or j >= w * h or mask[j] != 0 or covered[j] != 0:
				continue
			mask[j] = 1
			var jb := j * stride
			data[jb] = r; data[jb + 1] = g; data[jb + 2] = bl
			que.append(j)
	im.set_data(w, h, false, Image.FORMAT_RGBA8, data)

static func _bary(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> Vector3:
	var v0 := b - a; var v1 := c - a; var v2 := p - a
	var den := v0.x * v1.y - v1.x * v0.y
	if absf(den) < 1e-12:
		return Vector3(-1, -1, -1)
	var v := (v2.x * v1.y - v1.x * v2.y) / den
	var ww := (v0.x * v2.y - v2.x * v0.y) / den
	return Vector3(1.0 - v - ww, v, ww)

## Fijne stofweefsel: een dun ruitpatroon van enkele texels, zodat het zwart en het wit als textiel ogen en niet als
## een egale verfpagina. Geeft -0.5..0.5.
static func _grain(ix: int, iy: int) -> float:
	return sin(float(ix + iy) * 0.78) * sin(float(ix - iy) * 0.78) * 0.5

## Overhemd: helder, koel wit met de plooien/zachte schaduw uit de bron. Iets frisser en schoner dan grijs.
static func _white_fold(l: float, bl: float) -> Color:
	var g := clampf(0.935 + (l - bl) * 0.75 + (bl - 0.5) * 0.045, 0.80, 0.985)
	return Color(g * 0.995, g * 0.997, g * 0.985)

## Gilet: diep zwart met een koele ondertoon en een lichte stofglans. `lift` maakt de satijnen biezen iets lichter.
static func _black_fold(l: float, bl: float, lift := 0.0) -> Color:
	var g := clampf(0.040 + (l - bl) * 0.22 + (bl - 0.3) * 0.030 + lift, 0.012, 0.20)
	return Color(g * 0.95, g * 0.955, g * 1.045)

## Hoeveel de pixel bij de arm/mouw hoort (0..1, zachte rand): A-houding, as van schouder naar pols.
static func _arm_w(x: float, z: float) -> float:
	if x < 0.15 or z < 0.84 or z > 1.44:
		return 0.0
	var t := clampf((x - 0.19) / 0.355, 0.0, 1.0)
	var zax := lerpf(1.345, 0.955, t)
	var thr := lerpf(0.112, 0.062, t)
	var d := absf(z - zax)
	return 1.0 - smoothstep(thr - 0.010, thr + 0.010, d)

## Borstembleem "VT" (geborduurd goud), op de linkerborst van de drager. Geeft de goudsterkte 0..1.
static func _emblem(sx: float, z: float) -> float:
	if sx < 0.052 or sx > 0.116 or z < 1.288 or z > 1.348:
		return 0.0
	var u := (sx - 0.084) / 0.028          # -1..1 over de breedte (V links, T rechts)
	var v := (z - 1.318) / 0.026           # -1..1 over de hoogte (1 = boven)
	if absf(u) > 1.0 or absf(v) > 1.0:
		return 0.0
	# V: twee schuine strepen die onderin samenkomen (u -0.86..-0.14)
	var best := 9.0
	if v > -0.82 and v < 0.82:
		var t := (0.80 - v) / 1.60          # 0 boven -> 1 onder
		best = minf(best, absf(u - (-0.82 + 0.34 * t)))
		best = minf(best, absf(u - (-0.18 - 0.34 * t)))
	# T: balk boven + stam (u 0.12..0.90)
	if u > 0.08 and u < 0.94 and absf(v - 0.60) < 0.13:
		best = minf(best, 0.0)
	if absf(u - 0.53) < 0.12 and v > -0.82 and v < 0.82:
		best = minf(best, 0.0)
	if best > 0.115:
		return 0.0
	return 1.0 - smoothstep(0.075, 0.115, best)

## Beslist de kleur voor een pixel: null = ongewijzigd (huid, hoofd, handen).
func _shade(p: Vector3, n: Vector3, c: Color, l: float, bl: float, ix := 0, iy := 0):
	var sx := p.x
	var x := absf(sx)
	var y := p.y
	var z := p.z
	if x > 0.552:
		return null
	if x > 0.50 and c.r > 0.22 and (c.r - c.b) > 0.085 and c.g > c.b * 1.08:
		return null                                  # handen en pols: huid blijft
	var grain := _grain(ix, iy)
	var aw := _arm_w(x, z)
	if aw > 0.5:
		return _sleeve(x, y, z, l, bl, grain)
	if z < 0.955:
		var bc := _black_fold(l, bl + grain * 0.012, -0.008)   # broek: net iets doffer
		return bc
	# romp / gilet
	var front := y > 0.0 or (absf(y) < 0.015 and n.y > 0.0)
	var w := 1.0
	# review VT-074: de bovenrand van het gilet liep in scherpe punten de schouder in. Zachte, bredere overgang
	# over de schouder en een bredere armsgatrand, zodat de rand op de schouder rond doorloopt.
	w *= 1.0 - smoothstep(1.468, 1.515, z)          # boven de schouders: overhemd/kraag (gilet loopt over de schouder)
	var vneck := 0.0
	if front and z > 1.165:
		vneck = clampf((z - 1.165) * 0.335, 0.0, 0.084)
		w *= smoothstep(vneck - 0.004, vneck + 0.004, x + 0.007)
	var outer := 0.176
	if z > 1.20:
		var top := 0.162 if front else 0.150
		outer = lerpf(0.176, top, smoothstep(1.20, 1.34, z))
	w *= 1.0 - smoothstep(outer - 0.006, outer + 0.006, x)
	var white := _shirt_torso(sx, x, y, z, l, bl, grain)
	var black := _black_fold(l, bl + grain * 0.016, 0.0)
	# satijnen biezen op het gilet: langs de V-hals, het armsgat, de voorbies en de zoom
	var trim := 0.0
	if front and z > 1.165:
		trim = maxf(trim, (1.0 - smoothstep(0.0095, 0.0135, x - vneck)) * smoothstep(0.0002, 0.0016, x - vneck))
	if z > 0.960:
		trim = maxf(trim, (1.0 - smoothstep(0.0060, 0.0095, outer - x)) * smoothstep(0.0002, 0.0014, outer - x))
	if z < 0.974:
		trim = maxf(trim, (1.0 - smoothstep(0.974, 0.982, z)) * smoothstep(0.955, 0.960, z) * 0.85)
	if front and z > 0.958:
		trim = maxf(trim, (1.0 - smoothstep(0.0032, 0.0058, x)) * 0.9)
	if trim > 0.0:
		black = _black_fold(l, bl + grain * 0.016, 0.105 * trim)
	# borstembleem (geborduurd goud) op de linkerborst van de drager; alleen op het gilet
	if sx > 0.0 and w > 0.55:
		var e := _emblem(sx, z) * smoothstep(0.55, 0.8, w)
		if e > 0.0:
			black = black.lerp(Color(0.80, 0.62, 0.28), e * 0.92)
	# borstzakje (welt) rechts van de drager: dun streepje met lichtrand
	if front and sx < 0.0 and w > 0.6:
		var pw := smoothstep(0.0042, 0.0012, absf(z - 1.286)) * smoothstep(0.055, 0.062, x) * (1.0 - smoothstep(0.108, 0.115, x))
		if pw > 0.0:
			black = black.lerp(Color(0.16, 0.16, 0.18), pw * 0.55)
	# knopen op de voorzijde: metaal met een randje licht
	if front and x < 0.0095 and w > 0.55:
		for bz in [1.135, 1.095, 1.055, 1.015, 0.975]:
			var d: float = Vector2(x, z - bz).length()
			if d < 0.0092:
				var rim := smoothstep(0.0048, 0.0080, d)
				var hl := 1.0 - smoothstep(0.0, 0.0042, Vector2(x - 0.0024, z - (bz + 0.0024)).length())
				var base := Color(0.30, 0.25, 0.16).lerp(Color(0.72, 0.58, 0.32), 0.35 + 0.45 * rim)
				base = base.lerp(Color(0.95, 0.85, 0.60), hl * 0.75)
				black = black.lerp(base, clampf(w * 1.5, 0.0, 1.0))
	return black.lerp(white, 1.0 - clampf(w, 0.0, 1.0))

## Overhemd op de romp: kraag met een zachte vouwlijn.
func _shirt_torso(sx: float, x: float, y: float, z: float, l: float, bl: float, grain: float) -> Color:
	var white := _white_fold(l, bl)
	var g := white.r + grain * 0.008
	# kraag: langs de hals een zachte vouwlijn en bovenin een randje
	if z > 1.415:
		var crease := 1.0 - smoothstep(0.0, 0.0065, absf(z - 1.452))
		g -= 0.10 * crease
		var top_edge := smoothstep(1.478, 1.492, z)
		g += 0.03 * top_edge
	g = clampf(g, 0.0, 0.99)
	return Color(g, white.g + grain * 0.008, white.b + grain * 0.008)

## Mouw: wit overhemd met manchet, naad en een kleine onyx manchetknoop.
func _sleeve(x: float, y: float, z: float, l: float, bl: float, grain: float) -> Color:
	var white := _white_fold(l, bl)
	var g := white.r + grain * 0.008
	var t := clampf((x - 0.19) / 0.355, 0.0, 1.0)
	if t > 0.64:
		var cuff := smoothstep(0.665, 0.705, t) * (1.0 - smoothstep(0.890, 0.925, t))
		g += 0.035 * cuff                       # manchet: iets frisser wit
		var seam := smoothstep(0.006, 0.0, absf(t - 0.678)) + smoothstep(0.005, 0.0, absf(t - 0.912))
		g -= 0.20 * clampf(seam, 0.0, 1.0)
		# manchetknoop (onyx met gouden rand) aan de voorzijde van de pols
		var zax := lerpf(1.345, 0.955, 0.800)
		if y > 0.012:
			var d: float = Vector2(x - 0.468, z - (zax + 0.004)).length()
			if d < 0.0068:
				var rim := smoothstep(0.0042, 0.0064, d)
				var hl := 1.0 - smoothstep(0.0, 0.0030, Vector2(x - 0.470, z - (zax + 0.007)).length())
				var base := Color(0.05, 0.05, 0.06).lerp(Color(0.55, 0.45, 0.24), 0.55 * rim)
				base = base.lerp(Color(0.9, 0.8, 0.55), hl * 0.6)
				return base
	g = clampf(g, 0.0, 0.99)
	return Color(g * 0.995, g * 0.997, g * 0.985)

## Debug: regio-kleuren (zwart gilet, wit overhemd, oranje huid, cyaan mouw, blauw broek, paars hoofd).
func _mapcol(p: Vector3, n: Vector3, c: Color):
	var x := absf(p.x); var y := p.y; var z := p.z
	if x > 0.552: return Color(1.0, 0.6, 0.2)
	if z < 0.955: return Color(0.15, 0.25, 0.8)
	var aw := _arm_w(x, z)
	if aw > 0.5: return Color(0.2, 0.85, 0.95)
	var front := y > 0.0 or (absf(y) < 0.015 and n.y > 0.0)
	var w := 1.0
	w *= 1.0 - smoothstep(1.405, 1.435, z)
	if front and z > 1.165:
		var vneck := clampf((z - 1.165) * 0.335, 0.0, 0.084)
		w *= smoothstep(vneck - 0.005, vneck + 0.005, x + 0.007)
	var outer := 0.176
	if z > 1.22:
		var top := 0.148 if front else 0.132
		outer = lerpf(0.176, top, smoothstep(1.22, 1.36, z))
	w *= 1.0 - smoothstep(outer - 0.004, outer + 0.004, x)
	return Color(0.08, 0.08, 0.08).lerp(Color(0.95, 0.95, 0.95), 1.0 - clampf(w, 0.0, 1.0))

static func _box_blur(src: PackedFloat32Array, w: int, h: int, r: int) -> PackedFloat32Array:
	var tmp := PackedFloat32Array()
	tmp.resize(w * h)
	for y in h:
		var row := y * w
		var s := 0.0
		for i in range(-r, r + 1):
			s += src[row + clampi(i, 0, w - 1)]
		for x in w:
			tmp[row + x] = s
			s += src[row + clampi(x + r + 1, 0, w - 1)] - src[row + clampi(x - r, 0, w - 1)]
	var out := PackedFloat32Array()
	out.resize(w * h)
	var n := float((2 * r + 1) * (2 * r + 1))
	for x in w:
		var s2 := 0.0
		for i in range(-r, r + 1):
			s2 += tmp[clampi(i, 0, h - 1) * w + x]
		for y in h:
			out[y * w + x] = s2 / n
			s2 += tmp[clampi(y + r + 1, 0, h - 1) * w + x] - tmp[clampi(y - r, 0, h - 1) * w + x]
	return out
