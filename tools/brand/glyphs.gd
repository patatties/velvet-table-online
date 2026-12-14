extends RefCounted
## Eigen letterontwerp voor het Velvet Table-woordmerk (geen bestaand lettertype).
## Hoog-contrast romeinse kapitalen met haarlijn-schreven: dikke stammen (T), dunne armen (t).
## Kapitaalhoogte 100, basislijn y = 100, y loopt omlaag (SVG). Alleen de letters die het merk nodig heeft:
## V E L T A B, plus spatie en de ornamenten "*" (ruit) en "." (punt op halve hoogte).
## Elk glyph = { w: breedte, paths: [d-strings], evenodd: [bool] }.

const H := 100.0

static func _f(v: float) -> String:
	return String.num(v, 2)

static func poly(pts: Array) -> String:
	var s := "M"
	for i in pts.size():
		var p: Vector2 = pts[i]
		s += (" " if i == 0 else " L ") + _f(p.x) + " " + _f(p.y)
	return s + " Z"

static func rect(x0: float, y0: float, x1: float, y1: float) -> String:
	return poly([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])

## x op een lijnstuk p0-p1 bij hoogte y
static func x_at(p0: Vector2, p1: Vector2, y: float) -> float:
	return p0.x + (p1.x - p0.x) * (y - p0.y) / (p1.y - p0.y)

static func glyph(ch: String, T := 15.0, t := 4.0) -> Dictionary:
	var s := maxf(t * 0.8, 2.2)     # dikte van de schreven
	var r := 8.0                     # uitsteek van de schreven
	match ch:
		"V":
			return _v(T, t, s, r)
		"A":
			return _a(T, t, s, r)
		"E":
			return _e(T, t, s, r)
		"L":
			return _l(T, t, s, r)
		"T":
			return _t(T, t, s, r)
		"B":
			return _b(T, t, s, r)
		"*":
			return {"w": 34.0, "paths": [poly([Vector2(17, 32), Vector2(29, 50), Vector2(17, 68), Vector2(5, 50)])], "evenodd": [false]}
		".":
			return {"w": 22.0, "paths": [poly([Vector2(11, 44), Vector2(17, 50), Vector2(11, 56), Vector2(5, 50)])], "evenodd": [false]}
		_:
			return {"w": 34.0, "paths": [], "evenodd": []}

static func _v_geom(T: float, t: float, s: float, r: float) -> Dictionary:
	var cl := r + T * 0.5 + 0.5
	var cr := cl + 60.0
	var vx := (cl + cr) * 0.5 + 1.0
	var thick := [Vector2(cl - T * 0.5, 0), Vector2(cl + T * 0.5, 0), Vector2(vx + 2.0, H), Vector2(vx - 2.0, H)]
	var thin := [Vector2(cr - t * 0.5, 0), Vector2(cr + t * 0.5, 0), Vector2(vx + 2.0, H), Vector2(vx - 0.6, H)]
	var ser := [rect(cl - T * 0.5 - r, 0, cl + T * 0.5 + r, s), rect(cr - t * 0.5 - r * 1.1, 0, cr + t * 0.5 + r * 1.1, s)]
	var w := cr + t * 0.5 + r * 1.1
	return {"thick": thick, "thin": thin, "ser": ser, "w": w}

static func _v(T: float, t: float, s: float, r: float) -> Dictionary:
	var g := _v_geom(T, t, s, r)
	return {"w": g.w, "paths": [poly(g.thick), poly(g.thin)] + g.ser, "evenodd": [false, false, false, false]}

## A = V 180 graden gedraaid (dik rechts, dun links) plus een dunne dwarsbalk.
static func _a(T: float, t: float, s: float, r: float) -> Dictionary:
	var g := _v_geom(T, t, s, r)
	var w: float = g.w
	var rot := func(pts: Array) -> Array:
		var o: Array = []
		for p in pts:
			o.append(Vector2(w - p.x, H - p.y))
		return o
	var thick: Array = rot.call(g.thick)
	var thin: Array = rot.call(g.thin)
	var cl := r + T * 0.5 + 0.5
	var cr := cl + 60.0
	# voeten: gespiegelde schreven op de basislijn
	var feet := [rect(w - (cl + T * 0.5 + r), H - s, w - (cl - T * 0.5 - r), H),
		rect(w - (cr + t * 0.5 + r * 1.1), H - s, w - (cr - t * 0.5 - r * 1.1), H)]
	# dwarsbalk tussen rechterrand van de dunne en linkerrand van de dikke poot
	var y0 := 63.0
	var y1 := y0 + t
	var xl := x_at(thin[1], thin[2], (y0 + y1) * 0.5) - 1.0
	var xr := x_at(thick[0], thick[3], (y0 + y1) * 0.5) + 1.0
	# dunne poot: punten 0,1 lagen boven in V -> na rotatie onder; zoek de lijn aan de binnenkant
	var tl := [thin[0], thin[3]]
	var tr := [thin[1], thin[2]]
	var inner_thin: Array = tl if x_at(tl[0], tl[1], 60.0) > x_at(tr[0], tr[1], 60.0) else tr
	var kl := [thick[0], thick[3]]
	var kr := [thick[1], thick[2]]
	var inner_thick: Array = kl if x_at(kl[0], kl[1], 60.0) < x_at(kr[0], kr[1], 60.0) else kr
	xl = x_at(inner_thin[0], inner_thin[1], (y0 + y1) * 0.5) - 1.0
	xr = x_at(inner_thick[0], inner_thick[1], (y0 + y1) * 0.5) + 1.0
	var bar := rect(xl, y0, xr, y1)
	return {"w": w, "paths": [poly(thick), poly(thin), bar] + feet, "evenodd": [false, false, false, false, false]}

static func _e(T: float, t: float, s: float, r: float) -> Dictionary:
	var x0 := r
	var x1 := r + T
	var arm_t := t + 0.4
	var p: Array = []
	p.append(rect(x0, 0, x1, H))                         # stam
	p.append(rect(x0, 0, x0 + 50.0, arm_t))              # bovenarm
	p.append(rect(x0, 48.0, x0 + 42.0, 48.0 + t))        # middenarm
	p.append(rect(x0, H - arm_t - 0.4, x0 + 54.0, H))    # onderarm
	p.append(rect(0, 0, x0, s))                          # schreven links
	p.append(rect(0, H - s, x0, H))
	# verticale haarlijn-schreven (snavels) aan de armen
	p.append(poly([Vector2(x0 + 50.0 - t * 0.9, 0), Vector2(x0 + 50.0, 0), Vector2(x0 + 50.0, 17.0), Vector2(x0 + 50.0 - t * 0.5, 17.0)]))
	p.append(rect(x0 + 42.0 - t * 0.8, 42.0, x0 + 42.0, 58.0))
	p.append(poly([Vector2(x0 + 54.0 - t * 0.5, H - 19.0), Vector2(x0 + 54.0, H - 19.0), Vector2(x0 + 54.0, H), Vector2(x0 + 54.0 - t * 0.9, H)]))
	var ev: Array = []
	ev.resize(p.size())
	ev.fill(false)
	return {"w": x0 + 54.0, "paths": p, "evenodd": ev}

static func _l(T: float, t: float, s: float, r: float) -> Dictionary:
	var x0 := r
	var x1 := r + T
	var p: Array = []
	p.append(rect(x0, 0, x1, H))
	p.append(rect(0, 0, x1 + r, s))
	p.append(rect(0, H - s, x0, H))
	p.append(rect(x0, H - t - 0.8, x0 + 50.0, H))
	p.append(poly([Vector2(x0 + 50.0 - t * 0.5, H - 20.0), Vector2(x0 + 50.0, H - 20.0), Vector2(x0 + 50.0, H), Vector2(x0 + 50.0 - t * 0.9, H)]))
	var ev: Array = []
	ev.resize(p.size())
	ev.fill(false)
	return {"w": x0 + 50.0, "paths": p, "evenodd": ev}

static func _t(T: float, t: float, s: float, r: float) -> Dictionary:
	var w := 70.0
	var c := w * 0.5
	var p: Array = []
	p.append(rect(0, 0, w, t + 0.4))
	p.append(rect(c - T * 0.5, 0, c + T * 0.5, H))
	p.append(rect(c - T * 0.5 - r, H - s, c + T * 0.5 + r, H))
	p.append(poly([Vector2(0, 0), Vector2(t * 0.9, 0), Vector2(t * 0.5, 18.0), Vector2(0, 18.0)]))
	p.append(poly([Vector2(w - t * 0.9, 0), Vector2(w, 0), Vector2(w, 18.0), Vector2(w - t * 0.5, 18.0)]))
	var ev: Array = []
	ev.resize(p.size())
	ev.fill(false)
	return {"w": w, "paths": p, "evenodd": ev}

static func _b(T: float, t: float, s: float, r: float) -> Dictionary:
	var x0 := r
	var x1 := r + T
	var f := func(v: float) -> String: return _f(v)
	# buitencontour inclusief de linker schreven, plus twee binnenruimtes (evenodd)
	var ub := 60.0          # rechterkant bovenste buik
	var lb := 66.0          # rechterkant onderste buik
	var d := "M 0 0 H 34 C 52 0 %s 9 %s 24 C %s 36 52 44 40 47 C 56 49 %s 59 %s 73 C %s 90 54 100 34 100 H 0 V %s H %s V %s H 0 Z" % [
		f.call(ub), f.call(ub), f.call(ub), f.call(lb), f.call(lb), f.call(lb), f.call(H - s), f.call(x0), f.call(s)]
	var iu := ub - T + 1.0
	var il := lb - T
	d += " M %s %s H 32 C 42 %s %s 12 %s 24 C %s 36 41 %s 30 %s H %s Z" % [
		f.call(x1), f.call(t), f.call(t), f.call(iu), f.call(iu), f.call(iu), f.call(47.0 - t * 0.5 - 0.5), f.call(47.0 - t * 0.5 - 0.5), f.call(x1)]
	d += " M %s %s H 34 C 46 %s %s 60 %s 73 C %s 88 45 %s 34 %s H %s Z" % [
		f.call(x1), f.call(47.0 + t * 0.5 + 0.5), f.call(47.0 + t * 0.5 + 0.5), f.call(il), f.call(il), f.call(il), f.call(H - t), f.call(H - t), f.call(x1)]
	return {"w": lb, "paths": [d], "evenodd": [true]}

## Breedte van een tekst bij hoogte `size` en extra letterspatiering `track` (in eenheden van de kapitaalhoogte).
static func measure(text: String, size: float, track: float, T := 15.0, t := 4.0) -> float:
	var x := 0.0
	for i in text.length():
		var g := glyph(text[i], T, t)
		x += g.w
		if i < text.length() - 1:
			x += track * H + KERN.get(text.substr(i, 2), 0.0)
	return x * size / H

## Zet een pad (alleen absolute M L H V C Z, zoals hierboven gemaakt) om met een 2D-transform.
## Zo staan alle coordinaten in de gebruikersruimte en lopen verlopen (gradientUnits=userSpaceOnUse) door over letters heen.
static func transform_d(d: String, xf: Transform2D) -> String:
	var tok := d.replace(",", " ").split(" ", false)
	var out := PackedStringArray()
	var i := 0
	var cur := Vector2.ZERO
	var cmd := ""
	var pt := func(p: Vector2) -> String:
		var q := xf * p
		return _f(q.x) + " " + _f(q.y)
	while i < tok.size():
		var tk := tok[i]
		if tk.is_valid_float():
			pass
		else:
			cmd = tk
			i += 1
		match cmd:
			"M", "L":
				cur = Vector2(tok[i].to_float(), tok[i + 1].to_float())
				out.append(cmd + " " + pt.call(cur))
				i += 2
				if cmd == "M":
					cmd = "L"
			"H":
				cur = Vector2(tok[i].to_float(), cur.y)
				out.append("L " + pt.call(cur))
				i += 1
			"V":
				cur = Vector2(cur.x, tok[i].to_float())
				out.append("L " + pt.call(cur))
				i += 1
			"C":
				var a := Vector2(tok[i].to_float(), tok[i + 1].to_float())
				var b := Vector2(tok[i + 2].to_float(), tok[i + 3].to_float())
				cur = Vector2(tok[i + 4].to_float(), tok[i + 5].to_float())
				out.append("C " + pt.call(a) + " " + pt.call(b) + " " + pt.call(cur))
				i += 6
			"Z":
				out.append("Z")
			_:
				i += 1
	return " ".join(out)

static func _glyph_paths(g: Dictionary, xf: Transform2D) -> String:
	var out := ""
	for k in g.paths.size():
		out += "<path d=\"%s\"%s/>" % [transform_d(g.paths[k], xf), " fill-rule=\"evenodd\"" if g.evenodd[k] else ""]
	return out

## Extra afstand tussen letterparen (kerning), in glyph-eenheden.
const KERN := {"LV": -10.0, "LT": -10.0, "TA": -6.0, "AT": -6.0, "VA": -8.0, "AV": -8.0}

## SVG-paden voor een tekst; (x, y) = linksboven van de kapitalen. `fill` is een SVG-paint (bv. "url(#gold)").
static func text_svg(text: String, x: float, y: float, size: float, track: float, fill: String, T := 15.0, t := 4.0) -> String:
	var sc := size / H
	var out := "<g fill=\"%s\">" % fill
	var cx := 0.0
	for i in text.length():
		var g := glyph(text[i], T, t)
		var xf := Transform2D(0.0, Vector2(sc, sc), 0.0, Vector2(x + cx * sc, y))
		out += _glyph_paths(g, xf)
		cx += g.w + track * H
		if i + 1 < text.length():
			cx += KERN.get(text.substr(i, 2), 0.0)
	return out + "</g>"

## Tekst gecentreerd rond cx.
static func text_svg_centered(text: String, cx: float, y: float, size: float, track: float, fill: String, T := 15.0, t := 4.0) -> String:
	var w := measure(text, size, track, T, t)
	return text_svg(text, cx - w * 0.5, y, size, track, fill, T, t)

## Tekst langs een cirkel, gecentreerd op hoek `mid_deg` (0 = boven, met de klok mee).
## Bovenaan (bottom = false): basislijn op `radius`, letters naar buiten. Onderaan: kop op `radius`, letters rechtop.
static func ring_text_svg(text: String, center: Vector2, radius: float, size: float, track: float, mid_deg: float, fill: String, T := 15.0, t := 4.0, bottom := false) -> String:
	var sc := size / H
	var total := measure(text, size, track, T, t)
	var ang_total := rad_to_deg(total / radius)
	var out := "<g fill=\"%s\">" % fill
	var cx := 0.0
	for i in text.length():
		var g := glyph(text[i], T, t)
		var gw: float = g.w * sc
		var mid := cx + gw * 0.5
		var xf: Transform2D
		if bottom:
			var a := mid_deg + ang_total * 0.5 - rad_to_deg(mid / radius)
			xf = Transform2D(0.0, center) * Transform2D(deg_to_rad(a - 180.0), Vector2.ZERO) * Transform2D(0.0, Vector2(0, radius)) \
				* Transform2D(0.0, Vector2(sc, sc), 0.0, Vector2.ZERO) * Transform2D(0.0, Vector2(-g.w * 0.5, 0))
		else:
			var a := mid_deg - ang_total * 0.5 + rad_to_deg(mid / radius)
			xf = Transform2D(0.0, center) * Transform2D(deg_to_rad(a), Vector2.ZERO) * Transform2D(0.0, Vector2(0, -radius)) \
				* Transform2D(0.0, Vector2(sc, sc), 0.0, Vector2.ZERO) * Transform2D(0.0, Vector2(-g.w * 0.5, -H))
		out += _glyph_paths(g, xf)
		cx += gw + track * H * sc
		if i + 1 < text.length():
			cx += KERN.get(text.substr(i, 2), 0.0) * sc
	return out + "</g>"
