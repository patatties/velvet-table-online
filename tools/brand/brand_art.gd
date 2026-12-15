extends RefCounted
## Huisstijl als SVG, voor zover het spel hem zelf tekent: het icoon op klein formaat en de bordeaux kaartrug (tweede
## deck). Het logo "Emerald Salon" en de kaartrug "Laurel Royale" zelf komen uit assets/brand/set (render_masters.mjs).

static func n(v: float) -> String:
	return String.num(v, 2)

static func gold_gradient(id: String, a: Vector2, b: Vector2) -> String:
	return ("<linearGradient id=\"%s\" gradientUnits=\"userSpaceOnUse\" x1=\"%s\" y1=\"%s\" x2=\"%s\" y2=\"%s\">" % [id, n(a.x), n(a.y), n(b.x), n(b.y)]) + \
		"<stop offset=\"0\" stop-color=\"#8a6631\"/><stop offset=\"0.18\" stop-color=\"#c09a55\"/>" + \
		"<stop offset=\"0.38\" stop-color=\"#efdcab\"/><stop offset=\"0.48\" stop-color=\"#f8ecc8\"/>" + \
		"<stop offset=\"0.58\" stop-color=\"#d7b674\"/><stop offset=\"0.8\" stop-color=\"#a47e3e\"/>" + \
		"<stop offset=\"1\" stop-color=\"#cfb276\"/></linearGradient>"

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

# ------------------------------------------------------------------ icoon
## V en T van het logo als eenvoudige contour (cursieve schreefletters), in het stelsel van velvet_table_medaillon.png.
const V_D := "M370,757 L561,757 L559,770 Q503,775 503,812 L548,1130 L735,845 Q745,780 692,770 L694,757 L825,757 L822,770 Q785,785 755,835 L500,1233 L466,1233 L405,820 Q398,775 370,770 Z"
const T_D := "M718,862 L1080,862 L1040,1003 L1026,1003 Q1040,880 935,878 L848,1230 Q838,1265 902,1275 L897,1287 L687,1287 L690,1275 Q745,1270 758,1240 L850,878 Q750,880 698,1003 L685,1003 Z"

## Icoon voor 16-64 px (1024 x 1024): groen medaillon met een dikke gouden rand. Tot en met 24 px alleen de V, daarboven VT.
static func icon_small_svg(px: int) -> String:
	var defs := gold_gradient("gold", Vector2(150, 80), Vector2(880, 960))
	defs += "<linearGradient id=\"letter\" x1=\"0\" y1=\"0\" x2=\"0\" y2=\"1\"><stop offset=\"0\" stop-color=\"#fff0c4\"/><stop offset=\"1\" stop-color=\"#e3bd68\"/></linearGradient>"
	defs += "<radialGradient id=\"green\" gradientUnits=\"userSpaceOnUse\" cx=\"512\" cy=\"400\" r=\"560\"><stop offset=\"0\" stop-color=\"#178059\"/><stop offset=\"0.6\" stop-color=\"#0d5a40\"/><stop offset=\"1\" stop-color=\"#063325\"/></radialGradient>"
	var rim := 92.0 if px <= 24 else 70.0
	var s := header(1024, 1024, defs)
	s += "<ellipse cx=\"512\" cy=\"512\" rx=\"466\" ry=\"510\" fill=\"url(#gold)\"/>"
	s += "<ellipse cx=\"512\" cy=\"512\" rx=\"%s\" ry=\"%s\" fill=\"url(#green)\"/>" % [n(466.0 - rim), n(510.0 - rim)]
	if px <= 24:      # alleen de V, groot en vet
		s += "<g transform=\"translate(512 524) scale(1.12 1.12) translate(-597 -995)\"><path d=\"%s\" fill=\"url(#letter)\" stroke=\"#f3d489\" stroke-width=\"34\"/></g>" % V_D
	else:
		s += "<g transform=\"translate(512 520) scale(0.96) translate(-725 -1022)\"><path d=\"%s\" fill=\"url(#letter)\" stroke=\"#f3d489\" stroke-width=\"16\"/><path d=\"%s\" fill=\"none\" stroke=\"#0b4a35\" stroke-width=\"62\"/><path d=\"%s\" fill=\"url(#letter)\" stroke=\"#f3d489\" stroke-width=\"10\"/></g>" % [V_D, T_D, T_D]
	return s + "</svg>"

# ------------------------------------------------------------------ bordeaux kaartrug
## In twee lagen (zelfde maat, CARD_W x CARD_H):
##   card_back_base_svg(): fluwelen bordeaux vlak met smalle donkere rand (krijgt daarna een fluweeltextuur)
##   card_back_ornament_svg(): goud lijnwerk (guilloche-net, rozet, lijsten); het medaillon komt er in make_brand.gd op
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
	# 3) het midden blijft leeg voor het VT-medaillon (make_brand.gd zet het erin); boven en onder een korte as met ruitjes
	var axis := "<line x1=\"%s\" y1=\"%s\" x2=\"%s\" y2=\"%s\" stroke=\"url(#gold)\" stroke-width=\"1.3\"/>" % [n(c.x), n(c.y + 344.0), n(c.x), n(c.y + 560.0)]
	for q in [[384.0, 14.0, 20.0], [452.0, 34.0, 48.0], [520.0, 14.0, 20.0]]:
		axis += small_diamond(Vector2(c.x, c.y + q[0]), q[1], q[2], "url(#gold)")
	axis += small_diamond(Vector2(c.x, c.y + 452.0), 14.0, 20.0, "#2a0812")
	s += axis
	s += "<g transform=\"rotate(180 %s %s)\">%s</g>" % [n(c.x), n(c.y), axis]
	# 4) lijsten: dubbele goudlijn langs het veld, ruitjesketting ertussen, hoekornamenten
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
