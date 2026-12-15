extends "case_base.gd"
## Voorkanten van het kaartspel (assets/brand/card_faces.png): maat van de atlas, lucht rond de index, rood tegen zwart en
## echte, onderling verschillende en dubbel gespiegelde plaatjes.

const CardArt = preload("res://game/card_art.gd")

var _img: Image = null

func _atlas() -> Image:
	if _img == null:
		_img = (load(CardArt.FACES) as Texture2D).get_image()
		if _img.is_compressed():
			_img.decompress()
	return _img

func _px(card: int, x: int, y: int) -> Color:
	var c := CardArt.cell_for(card)
	return _atlas().get_pixel(int(c.x) * CardArt.CW + x, int(c.y) * CardArt.CH + y)

## Is dit inkt (duidelijk anders dan het ivoren papier)?
func _ink(c: Color) -> bool:
	return c.get_luminance() < 0.62 or c.s > 0.45

func test_atlas_heeft_52_kaarten_met_mipmaps() -> void:
	var im := _atlas()
	assert_eq(im.get_size(), Vector2i(CardArt.CW * 13, CardArt.CH * 4))
	assert_true((load(CardArt.FACES) as Texture2D).get_image().has_mipmaps(), "mipmaps: rustig op afstand")
	for card in 52:
		var n := 0
		for y in range(8, CardArt.CH - 8, 8):
			for x in range(8, CardArt.CW - 8, 8):
				if _ink(_px(card, x, y)):
					n += 1
		assert_true(n > 40, "kaart %d is getekend (%d)" % [card, n])

func test_index_in_de_kleur_van_de_kaart() -> void:
	for card in 52:
		var suit := int(CardArt.cell_for(card).y)
		var red := 0
		var dark := 0
		for y in range(14, 130, 2):
			for x in range(10, 66, 2):
				var c := _px(card, x, y)
				if c.r > 0.45 and c.g < 0.25:
					red += 1
				elif c.get_luminance() < 0.25:
					dark += 1
		if suit in [1, 2]:
			assert_true(red > 150 and dark < red * 0.2, "kaart %d rood (%d, donker %d)" % [card, red, dark])
		else:
			assert_true(dark > 150 and red < dark * 0.2, "kaart %d zwart (%d, rood %d)" % [card, dark, red])

## Losse vlekken in de kleur van de kaart (aaneengesloten, op een raster van 2 pixels): [[Rect2i, aantal], ...].
func _blobs(card: int) -> Array:
	var red := int(CardArt.cell_for(card).y) in [1, 2]
	var w := CardArt.CW / 2
	var h := CardArt.CH / 2
	var on := PackedByteArray()
	on.resize(w * h)
	for y in h:
		for x in w:
			var c := _px(card, x * 2, y * 2)
			on[y * w + x] = 1 if (c.r > 0.5 and c.g < 0.3 and c.b < 0.35 if red else maxf(c.r, maxf(c.g, c.b)) < 0.35) else 0
	var out: Array = []
	for start in w * h:
		if on[start] == 0:
			continue
		on[start] = 0
		var todo := PackedInt32Array([start])
		var box := Rect2i(start % w, start / w, 1, 1)
		var n := 0
		while not todo.is_empty():
			var k := todo[todo.size() - 1]
			todo.remove_at(todo.size() - 1)
			n += 1
			var x := k % w
			var y := k / w
			box = box.merge(Rect2i(x, y, 1, 1))
			for d in [[-1, 0], [1, 0], [0, -1], [0, 1]]:
				var nx: int = x + d[0]
				var ny: int = y + d[1]
				if nx >= 0 and ny >= 0 and nx < w and ny < h and on[ny * w + nx] == 1:
					on[ny * w + nx] = 0
					todo.append(ny * w + nx)
		if n > 60:
			out.append([Rect2i(box.position * 2, box.size * 2), n])
	return out

## Hoekvak linksboven met alleen het cijfer of de letter (en hetzelfde vak, een halve slag gedraaid).
func _in_corner(r: Rect2i, high: int) -> bool:
	var corner := Rect2i(0, 0, 82, high)
	var other := Rect2i(CardArt.CW - 82, CardArt.CH - high, 82, high)
	return corner.encloses(r) or other.encloses(r)

## Peter: "een harten 3 bevat 3 harten op de kaart, en dat geldt voor allemaal". Geteld over de hele kaart.
func test_aantal_tekens_is_de_waarde() -> void:
	for card in 52:
		var rank := int(CardArt.cell_for(card).x) + 2
		if rank in [11, 12, 13]:
			continue
		var want := 1 if rank == 14 else rank
		var signs: Array = []
		var corner := 0
		for b in _blobs(card):
			if _in_corner(b[0], 114):
				corner += 1
			else:
				signs.append(b)
		assert_eq(signs.size(), want, "kaart %d: precies %d tekens, los van elkaar en van de index" % [card, want])
		assert_eq(corner, 4 if rank == 10 else 2, "kaart %d: in de hoeken alleen het cijfer" % card)
		# groot genoeg om de kaart aan te herkennen, want de hoek toont geen teken meer
		for b in signs:
			assert_true(b[0].size.y >= 48, "kaart %d: teken is %d px hoog" % [card, b[0].size.y])

## Boer, vrouw en heer: in elke hoek de letter en een keer het teken, nergens een tweede letter.
func test_plaatjes_letter_en_teken_alleen_in_de_hoek() -> void:
	for card in range(52).filter(func(c): return CardArt.cell_for(c).x in [9.0, 10.0, 11.0]):
		assert_eq(_blobs(card).filter(func(b): return _in_corner(b[0], 180)).size(), 4, "kaart %d: letter en teken per hoek" % card)

func _diff(a: int, b: int, rot := false) -> float:
	var s := 0.0
	var n := 0
	for y in range(90, CardArt.CH - 90, 6):
		for x in range(80, CardArt.CW - 80, 6):
			var p := _px(a, x, y)
			var q := _px(b, CardArt.CW - 1 - x, CardArt.CH - 1 - y) if rot else _px(b, x, y)
			s += absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b)
			n += 1
	return s / n

func test_twaalf_verschillende_dubbel_gespiegelde_plaatjes() -> void:
	var courts := range(52).filter(func(c): return CardArt.cell_for(c).x in [9.0, 10.0, 11.0])
	assert_eq(courts.size(), 12)
	for i in courts.size():
		assert_true(_diff(courts[i], courts[i], true) < 0.08, "plaatje %d is dubbel gespiegeld (%.3f)" % [courts[i], _diff(courts[i], courts[i], true)])
		for j in range(i + 1, courts.size()):
			assert_true(_diff(courts[i], courts[j]) > 0.2, "plaatjes %d en %d verschillen (%.2f)" % [courts[i], courts[j], _diff(courts[i], courts[j])])
