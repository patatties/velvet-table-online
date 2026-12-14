extends RefCounted
## Velvet Table-huisstijl als SVG: embleem (ruit met V die een T draagt), woordmerk en combinaties.
## Alles is eigen tekenwerk (zie glyphs.gd); geen bestaand lettertype of merk.
## Kleurstijlen:
##   "gold"  licht logo voor donkere achtergrond: champagnegoud met fluwelen bordeaux binnenvlak
##   "ink"   donker logo voor lichte achtergrond: inkt-aubergine, geen vlakvulling
##   "mask"  wit, voor maskers (vilt-opdruk, fiches)

const G = preload("glyphs.gd")

# palet
const INK := "#160a12"
const AUBERGINE := "#2a0f1f"
const BORDEAUX := "#4a0f1e"
const CHAMPAGNE := "#e8d5a6"

static func n(v: float) -> String:
	return String.num(v, 2)

## Goudverloop (metaal met een zachte glansband), in gebruikersruimte.
static func gold_gradient(id: String, a: Vector2, b: Vector2) -> String:
	return ("<linearGradient id=\"%s\" gradientUnits=\"userSpaceOnUse\" x1=\"%s\" y1=\"%s\" x2=\"%s\" y2=\"%s\">" % [id, n(a.x), n(a.y), n(b.x), n(b.y)]) + \
		"<stop offset=\"0\" stop-color=\"#8a6631\"/><stop offset=\"0.18\" stop-color=\"#c09a55\"/>" + \
		"<stop offset=\"0.38\" stop-color=\"#efdcab\"/><stop offset=\"0.48\" stop-color=\"#f8ecc8\"/>" + \
		"<stop offset=\"0.58\" stop-color=\"#d7b674\"/><stop offset=\"0.8\" stop-color=\"#a47e3e\"/>" + \
		"<stop offset=\"1\" stop-color=\"#cfb276\"/></linearGradient>"

static func ink_gradient(id: String, a: Vector2, b: Vector2) -> String:
	return ("<linearGradient id=\"%s\" gradientUnits=\"userSpaceOnUse\" x1=\"%s\" y1=\"%s\" x2=\"%s\" y2=\"%s\">" % [id, n(a.x), n(a.y), n(b.x), n(b.y)]) + \
		"<stop offset=\"0\" stop-color=\"#3a1326\"/><stop offset=\"0.5\" stop-color=\"#1d0a15\"/><stop offset=\"1\" stop-color=\"#3a1326\"/></linearGradient>"

## Fluweel: diep bordeaux met licht in het midden-boven.
static func velvet_gradient(id: String, c: Vector2, r: float) -> String:
	return ("<radialGradient id=\"%s\" gradientUnits=\"userSpaceOnUse\" cx=\"%s\" cy=\"%s\" r=\"%s\" fx=\"%s\" fy=\"%s\">" % [id, n(c.x), n(c.y), n(r), n(c.x), n(c.y - r * 0.18)]) + \
		"<stop offset=\"0\" stop-color=\"#6b1a2d\"/><stop offset=\"0.5\" stop-color=\"#3c0c19\"/><stop offset=\"1\" stop-color=\"#1a050c\"/></radialGradient>"

static func header(w: float, h: float, defs: String) -> String:
	return "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"%s\" height=\"%s\" viewBox=\"0 0 %s %s\"><defs>%s</defs>" % [n(w), n(h), n(w), n(h), defs]

static func lozenge_d(c: Vector2, hw: float, hh: float) -> String:
	return "M %s %s L %s %s L %s %s L %s %s Z" % [n(c.x), n(c.y - hh), n(c.x + hw), n(c.y), n(c.x), n(c.y + hh), n(c.x - hw), n(c.y)]

static func small_diamond(c: Vector2, w: float, h: float, fill: String) -> String:
	return "<path d=\"%s\" fill=\"%s\"/>" % [lozenge_d(c, w * 0.5, h * 0.5), fill]

## Embleem rond `c`; hoogte = 960 * k, breedte = 768 * k.
## `paint`: verf voor lijnen en letters; `field`: vulling van de ruit ("none" = geen).
## `bold` = dikkere lijnen voor kleine formaten (icoon).
static func emblem(c: Vector2, k: float, paint: String, field: String, bold := false) -> String:
	var s := ""
	var hw := 384.0 * k
	var hh := 480.0 * k
	if field != "none":
		s += "<path d=\"%s\" fill=\"%s\"/>" % [lozenge_d(c, hw, hh), field]
	var outer_w := (26.0 if bold else 11.0) * k
	s += "<path d=\"%s\" fill=\"none\" stroke=\"%s\" stroke-width=\"%s\" stroke-linejoin=\"miter\" stroke-miterlimit=\"12\"/>" % [lozenge_d(c, hw - outer_w * 0.6, hh - outer_w * 0.75), paint, n(outer_w)]
	if not bold:
		s += "<path d=\"%s\" fill=\"none\" stroke=\"%s\" stroke-width=\"%s\" stroke-miterlimit=\"12\"/>" % [lozenge_d(c, hw - 36.0 * k, hh - 45.0 * k), paint, n(3.0 * k)]
		s += small_diamond(c + Vector2(0, -hh + 92.0 * k), 18.0 * k, 28.0 * k, paint)
		s += small_diamond(c + Vector2(0, hh - 92.0 * k), 18.0 * k, 28.0 * k, paint)
		s += small_diamond(c + Vector2(-hw + 84.0 * k, 0), 22.0 * k, 16.0 * k, paint)
		s += small_diamond(c + Vector2(hw - 84.0 * k, 0), 22.0 * k, 16.0 * k, paint)
	s += monogram(c, k, paint, bold)
	return s

## Monogram: grote V met in de binnenruimte een kleine T. Punt van de V op c.x.
static func monogram(c: Vector2, k: float, paint: String, bold := false, with_t := true) -> String:
	var vs := (430.0 if bold else 380.0) * k
	var VT := (19.0 if with_t else 24.0) if bold else 15.0
	var Vt := (7.5 if with_t else 10.0) if bold else 4.0
	var vx := (8.0 + VT * 0.5 + 0.5 + (8.0 + VT * 0.5 + 0.5 + 60.0)) * 0.5 + 1.0   # punt van de V in glyph-eenheden
	var top := c.y - vs * 0.51
	var x0 := c.x - vx * vs / 100.0
	var s := G.text_svg("V", x0, top, vs, 0.0, paint, VT, Vt)
	if not with_t:
		return s
	var ts := vs * (0.37 if bold else 0.34)
	var TT := 17.0 if bold else 13.0
	var Tt := 7.0 if bold else 3.6
	var tw: float = G.glyph("T", TT, Tt).w * ts / 100.0
	var tcx := x0 + 49.5 * vs / 100.0
	s += G.text_svg("T", tcx - tw * 0.5, top + vs * (0.085 if bold else 0.105), ts, 0.0, paint, TT, Tt)
	return s

## Woordmerk: VELVET, lijn met ruit, T A B L E. Breedte ~ 1120 * k, hoogte ~ 300 * k; (cx, top).
static func wordmark(cx: float, top: float, k: float, paint: String) -> String:
	var s := G.text_svg_centered("VELVET", cx, top, 170.0 * k, 0.2, paint)
	var ly := top + 218.0 * k
	var half := 470.0 * k
	var gap := 40.0 * k
	s += "<rect x=\"%s\" y=\"%s\" width=\"%s\" height=\"%s\" fill=\"%s\"/>" % [n(cx - half), n(ly - 1.2 * k), n(half - gap), n(2.4 * k), paint]
	s += "<rect x=\"%s\" y=\"%s\" width=\"%s\" height=\"%s\" fill=\"%s\"/>" % [n(cx + gap), n(ly - 1.2 * k), n(half - gap), n(2.4 * k), paint]
	s += small_diamond(Vector2(cx, ly), 24.0 * k, 24.0 * k, paint)
	s += G.text_svg_centered("TABLE", cx, top + 250.0 * k, 56.0 * k, 0.95, paint, 12.0, 3.6)
	return s

const WORD_W := 980.0     # breedte van de lijn; de letters VELVET zijn ~ 1000 breed bij k = 1
const WORD_H := 306.0

static func paints(style: String, a: Vector2, b: Vector2, vc: Vector2, vr: float) -> Dictionary:
	match style:
		"gold":
			return {"defs": gold_gradient("gold", a, b) + velvet_gradient("velvet", vc, vr), "paint": "url(#gold)", "field": "url(#velvet)"}
		"ink":
			return {"defs": ink_gradient("ink", a, b), "paint": "url(#ink)", "field": "none"}
		"print":
			return {"defs": gold_gradient("gold", a, b), "paint": "url(#gold)", "field": "none"}
		_:
			return {"defs": "", "paint": "#ffffff", "field": "none"}

## Alleen het embleem; artboard 1600 x 2000 (verhouding 4:5).
static func emblem_svg(style: String) -> String:
	var c := Vector2(800, 1000)
	var k := 1.85
	var p := paints(style, Vector2(300, 250), Vector2(1300, 1750), c + Vector2(0, -120), 900.0)
	return header(1600, 2000, p.defs) + emblem(c, k, p.paint, p.field) + "</svg>"

## Alleen het woordmerk; artboard 2400 x 800.
static func wordmark_svg(style: String) -> String:
	var k := 2.0
	var p := paints(style, Vector2(300, 100), Vector2(2100, 700), Vector2.ZERO, 1.0)
	return header(2400, 800, p.defs) + wordmark(1200, 400 - WORD_H * k * 0.5, k, p.paint) + "</svg>"

## Primair logo: embleem boven het woordmerk; artboard 2000 x 2400.
static func primary_svg(style: String) -> String:
	var c := Vector2(1000, 760)
	var k := 1.25
	var p := paints(style, Vector2(400, 150), Vector2(1600, 2050), c + Vector2(0, -80), 620.0)
	var s := header(2000, 2160, p.defs)
	s += emblem(c, k, p.paint, p.field)
	s += wordmark(1000, 1500, 1.62, p.paint)
	return s + "</svg>"

## Icoon (vierkant, 1024). tier 0: alleen een vette V (16-24 px), 1: vette V met T (32-48 px), 2: volledig embleem.
static func icon_svg(tier: int) -> String:
	var c := Vector2(512, 512)
	var defs := gold_gradient("gold", Vector2(150, 80), Vector2(880, 960)) + velvet_gradient("velvet", Vector2(512, 430), 760.0)
	var s := header(1024, 1024, defs)
	var r := 180.0 if tier == 2 else 150.0
	var inset := 16.0 if tier == 2 else 0.0
	s += "<rect x=\"%s\" y=\"%s\" width=\"%s\" height=\"%s\" rx=\"%s\" fill=\"url(#velvet)\"/>" % [n(inset), n(inset), n(1024.0 - inset * 2.0), n(1024.0 - inset * 2.0), n(r)]
	match tier:
		0:
			s += monogram(c + Vector2(0, 26), 1.86, "url(#gold)", true, false)
		1:
			s += monogram(c + Vector2(0, 24), 1.8, "url(#gold)", true)
		_:
			s += "<rect x=\"40\" y=\"40\" width=\"944\" height=\"944\" rx=\"%s\" fill=\"none\" stroke=\"url(#gold)\" stroke-width=\"6\" opacity=\"0.8\"/>" % n(r - 22.0)
			s += emblem(c, 0.92, "url(#gold)", "none", false)
	return s + "</svg>"

static func icon_tier(px: int) -> int:
	return 0 if px <= 24 else (1 if px <= 48 else 2)
# ------------------------------------------------------------------ kaartachterkant
## Kaartachterkant in twee lagen (zelfde maat, CARD_W x CARD_H):
##   card_back_base_svg(): fluwelen bordeaux vlak met smalle donkere rand (krijgt daarna een fluweeltextuur)
##   card_back_ornament_svg(): goud lijnwerk (guilloche-net, rozet, lijsten, embleem kop-aan-kop)
## Alles is puntsymmetrisch rond het midden (180 graden gedraaid is hetzelfde) en ook links-rechts gespiegeld gelijk,
## op het monogram na, dat kop-aan-kop staat zoals bij de figuren in een kaartspel.
const CARD_W := 1024.0
const CARD_H := 1434.0
const FIELD_INSET := 46.0
const FIELD_RADIUS := 40.0

static func card_back_base_svg() -> String:
	var defs := velvet_gradient("velvet", Vector2(CARD_W * 0.5, CARD_H * 0.5 + 60.0), 820.0)
	defs += "<radialGradient id=\"edge\" gradientUnits=\"userSpaceOnUse\" cx=\"%s\" cy=\"%s\" r=\"%s\"><stop offset=\"0\" stop-color=\"#1c0810\"/><stop offset=\"1\" stop-color=\"#0d0408\"/></radialGradient>" % [n(CARD_W * 0.5), n(CARD_H * 0.5), n(CARD_H * 0.6)]
	var s := header(CARD_W, CARD_H, defs)
	s += "<rect width=\"%s\" height=\"%s\" fill=\"url(#edge)\"/>" % [n(CARD_W), n(CARD_H)]
	var i := FIELD_INSET
	s += "<rect x=\"%s\" y=\"%s\" width=\"%s\" height=\"%s\" rx=\"%s\" fill=\"url(#velvet)\"/>" % [n(i), n(i), n(CARD_W - i * 2.0), n(CARD_H - i * 2.0), n(FIELD_RADIUS)]
	# donkere schijf onder de rozet, zodat het midden rustig is
	s += "<circle cx=\"%s\" cy=\"%s\" r=\"%s\" fill=\"#22060f\" opacity=\"0.55\"/>" % [n(CARD_W * 0.5), n(CARD_H * 0.5), n(318.0)]
	return s + "</svg>"

static func _polyline(pts: PackedVector2Array, closed: bool) -> String:
	var d := "M %s %s" % [n(pts[0].x), n(pts[0].y)]
	for i in range(1, pts.size()):
		d += " L %s %s" % [n(pts[i].x), n(pts[i].y)]
	return d + (" Z" if closed else "")

static func card_back_ornament_svg() -> String:
	var W := CARD_W
	var Hh := CARD_H
	var c := Vector2(W * 0.5, Hh * 0.5)
	var defs := gold_gradient("gold", Vector2(0, 0), Vector2(W, Hh))
	var fi := FIELD_INSET + 14.0
	defs += "<clipPath id=\"field\"><rect x=\"%s\" y=\"%s\" width=\"%s\" height=\"%s\" rx=\"%s\"/></clipPath>" % [n(fi), n(fi), n(W - fi * 2.0), n(Hh - fi * 2.0), n(FIELD_RADIUS - 12.0)]
	defs += "<clipPath id=\"loz\"><path d=\"%s\"/></clipPath>" % lozenge_d(c, 144.0, 180.0)
	var s := header(W, Hh, defs)
	# 1) guilloche-net: twee families sinusgolven die elkaar kruisen (fijne ruitjes / lensjes)
	var net := ""
	var spacing := 15.0
	var amp := 9.0
	var lam := 96.0
	var kk := int(ceil((Hh * 0.5) / spacing)) + 2
	for sign in [1.0, -1.0]:
		for j in range(-kk, kk + 1):
			var y0 := c.y + j * spacing
			var pts := PackedVector2Array()
			var x := fi - 10.0
			while x <= W - fi + 10.0:
				pts.append(Vector2(x, y0 + sign * amp * sin(TAU * (x - c.x) / lam)))
				x += 4.0
			net += "<path d=\"%s\"/>" % _polyline(pts, false)
	s += "<g clip-path=\"url(#field)\" fill=\"none\" stroke=\"url(#gold)\" stroke-width=\"1.15\" opacity=\"0.30\">%s</g>" % net
	# 2) rozet: fijne guilloche-banden r = R + A sin(N t + fase); N even -> puntsymmetrisch
	var ros := ""
	for band in [[236.0, 9.0, 40, 14], [280.0, 7.0, 56, 12]]:
		var R: float = band[0]
		var A: float = band[1]
		var N: int = band[2]
		var copies: int = band[3]
		for k2 in copies:
			var ph := PI * k2 / float(copies)
			var pts := PackedVector2Array()
			for i in 961:
				var th := TAU * i / 960.0
				var r := R + A * sin(N * th + ph)
				pts.append(c + Vector2(cos(th), sin(th)) * r)
			ros += "<path d=\"%s\"/>" % _polyline(pts, true)
	s += "<circle cx=\"%s\" cy=\"%s\" r=\"306\" fill=\"#1a050c\" opacity=\"0.55\"/>" % [n(c.x), n(c.y)]
	s += "<g fill=\"none\" stroke=\"url(#gold)\" stroke-width=\"0.9\" opacity=\"0.55\">%s</g>" % ros
	for rr in [[310.0, 2.6], [319.0, 1.0], [212.0, 1.0], [258.0, 0.7]]:
		s += "<circle cx=\"%s\" cy=\"%s\" r=\"%s\" fill=\"none\" stroke=\"url(#gold)\" stroke-width=\"%s\"/>" % [n(c.x), n(c.y), n(rr[0]), n(rr[1])]
	# parelrand
	for i in 120:
		var a := TAU * (i + 0.5) / 120.0
		var q := c + Vector2(cos(a), sin(a)) * 330.0
		s += "<circle cx=\"%s\" cy=\"%s\" r=\"2.3\" fill=\"url(#gold)\"/>" % [n(q.x), n(q.y)]
	# 3) medaillon: fluwelen ruit met zonnestralen en een juweel (symmetrisch)
	var hw := 150.0
	var hh := 188.0
	s += "<path d=\"%s\" fill=\"#3a0b18\"/>" % lozenge_d(c, hw, hh)
	var rays := ""
	for i in 48:
		var a := TAU * i / 48.0
		var q := c + Vector2(cos(a), sin(a)) * 260.0
		rays += "<line x1=\"%s\" y1=\"%s\" x2=\"%s\" y2=\"%s\"/>" % [n(c.x), n(c.y), n(q.x), n(q.y)]
	s += "<g clip-path=\"url(#loz)\" stroke=\"url(#gold)\" stroke-width=\"0.9\" opacity=\"0.4\">%s</g>" % rays
	s += "<path d=\"%s\" fill=\"none\" stroke=\"url(#gold)\" stroke-width=\"5\" stroke-miterlimit=\"12\"/>" % lozenge_d(c, hw - 3.0, hh - 4.0)
	s += "<path d=\"%s\" fill=\"none\" stroke=\"url(#gold)\" stroke-width=\"1.4\" stroke-miterlimit=\"12\"/>" % lozenge_d(c, hw - 17.0, hh - 21.0)
	s += "<path d=\"%s\" fill=\"#2a0812\" stroke=\"url(#gold)\" stroke-width=\"1.4\" stroke-miterlimit=\"12\"/>" % lozenge_d(c, hw * 0.42, hh * 0.42)
	s += small_diamond(c, 40.0, 54.0, "url(#gold)")
	s += small_diamond(c, 14.0, 19.0, "#2a0812")
	for q in [Vector2(0, -hh + 46.0), Vector2(0, hh - 46.0), Vector2(-hw + 40.0, 0), Vector2(hw - 40.0, 0)]:
		s += small_diamond(c + q, 10.0, 14.0, "url(#gold)")
	# 4) embleem kop-aan-kop boven en onder (zoals de figuren in een kaartspel), met een korte as naar de rozet
	var em := emblem(Vector2(c.x, c.y + 520.0), 0.19, "url(#gold)", "#3a0b18")
	em += "<line x1=\"%s\" y1=\"%s\" x2=\"%s\" y2=\"%s\" stroke=\"url(#gold)\" stroke-width=\"1.3\"/>" % [n(c.x), n(c.y + 344.0), n(c.x), n(c.y + 424.0)]
	em += small_diamond(Vector2(c.x, c.y + 384.0), 14.0, 20.0, "url(#gold)")
	s += em
	s += "<g transform=\"rotate(180 %s %s)\">%s</g>" % [n(c.x), n(c.y), em]	# 5) lijsten: dubbele goudlijn langs het veld, ruitjesketting ertussen, hoekornamenten
	var i1 := FIELD_INSET + 4.0
	s += "<rect x=\"%s\" y=\"%s\" width=\"%s\" height=\"%s\" rx=\"%s\" fill=\"none\" stroke=\"url(#gold)\" stroke-width=\"3\"/>" % [n(i1), n(i1), n(W - i1 * 2.0), n(Hh - i1 * 2.0), n(FIELD_RADIUS - 4.0)]
	var i2 := FIELD_INSET + 30.0
	s += "<rect x=\"%s\" y=\"%s\" width=\"%s\" height=\"%s\" rx=\"%s\" fill=\"none\" stroke=\"url(#gold)\" stroke-width=\"1.3\"/>" % [n(i2), n(i2), n(W - i2 * 2.0), n(Hh - i2 * 2.0), n(FIELD_RADIUS - 24.0)]
	# ketting van ruitjes tussen de twee lijnen, symmetrisch verdeeld per zijde
	var im := (i1 + i2) * 0.5
	var chain := ""
	for side in 2:
		var length: float = (W if side == 0 else Hh) - (i1 + 46.0) * 2.0
		var cnt := int(length / 24.0)
		if cnt % 2 == 0:
			cnt += 1
		for q in cnt:
			var t := (q - (cnt - 1) * 0.5) * (length / cnt)
			if side == 0:
				chain += small_diamond(Vector2(c.x + t, im), 9.0, 6.0, "url(#gold)")
				chain += small_diamond(Vector2(c.x + t, Hh - im), 9.0, 6.0, "url(#gold)")
			else:
				chain += small_diamond(Vector2(im, c.y + t), 6.0, 9.0, "url(#gold)")
				chain += small_diamond(Vector2(W - im, c.y + t), 6.0, 9.0, "url(#gold)")
	s += "<g opacity=\"0.85\">%s</g>" % chain
	# hoeken: ruit met een kleine tegenruit
	for sx in [0.0, 1.0]:
		for sy in [0.0, 1.0]:
			var p := Vector2(lerpf(im, W - im, sx), lerpf(im, Hh - im, sy))
			s += small_diamond(p, 26.0, 26.0, "url(#gold)")
			s += small_diamond(p, 10.0, 10.0, "#2a0812")
	return s + "</svg>"

## Embleem op een vierkant artboard (1024), voor maskers (fiches).
static func emblem_square_svg(style: String) -> String:
	var c := Vector2(512, 512)
	var p := paints(style, Vector2(150, 50), Vector2(880, 980), c + Vector2(0, -60), 480.0)
	return header(1024, 1024, p.defs) + emblem(c, 1.02, p.paint, p.field) + "</svg>"
## Liggend logo: embleem links, woordmerk rechts; artboard 2400 x 900.
static func lockup_svg(style: String) -> String:
	var c := Vector2(380, 450)
	var p := paints(style, Vector2(200, 100), Vector2(2300, 800), c + Vector2(0, -50), 420.0)
	var s := header(2400, 900, p.defs)
	s += emblem(c, 0.8, p.paint, p.field)
	s += wordmark(1590, 450 - WORD_H * 1.55 * 0.5 + 6.0, 1.55, p.paint)
	return s + "</svg>"