extends Node3D
## Pokerfiches in kolommen per denominatie, met een bedraglabel erboven.
## De stapel toont de echte grootte: meer geld = merkbaar meer fiches (wortel van het bedrag in grote blinds), tot een
## plafond van MAX_COLUMNS kolommen van MAX_COLUMN; daarboven wisselen de kleuren naar hogere waarden.
## grow_to(): fiches (bv. een gewonnen pot) springen een voor een op de stapel en wiebelen even na.

signal chip_landed(local_pos: Vector3, n: int)   # tijdens grow_to: een fiche landt (n = hoeveelste)
signal grown                                     # grow_to is klaar (alle fiches liggen stil)

const DENOMS := [100000, 25000, 5000, 1000, 500, 100, 25, 5, 1]
const COLORS := {
	1: Color(0.88, 0.85, 0.76), 5: Color(0.72, 0.10, 0.12), 25: Color(0.10, 0.42, 0.20),
	100: Color(0.07, 0.07, 0.09), 500: Color(0.36, 0.16, 0.50), 1000: Color(0.80, 0.64, 0.22),
	5000: Color(0.10, 0.26, 0.62), 25000: Color(0.85, 0.40, 0.15), 100000: Color(0.75, 0.75, 0.80),
}
## Randpatroon per waarde: [aantal blokjes rondom, deel inleg]. Samen met het coupurecijfer op de fiche en de kleur
## is de waarde ook in grijstinten te onderscheiden (review VT-041/042).
const PATTERNS := {
	1: [4, 0.50], 5: [6, 0.42], 25: [8, 0.36], 100: [10, 0.32], 500: [5, 0.34],
	1000: [4, 0.52], 5000: [12, 0.30], 25000: [7, 0.40], 100000: [9, 0.44],
}
const MeshUtil = preload("mesh_util.gd")
const Mats = preload("materials.gd")
const CHIP_R := 0.0195          # echte fiche: 39 mm
const CHIP_H := 0.0034          # 3,4 mm dik
const MAX_COLUMN := 20          # casino: kolommen van 20
const MAX_COLUMNS := 8
const PER_ROW := 4
const PER_ROW_FAR := 6          # bij de anderen (flip): daar kijk je er laag tegenaan en valt een tweede rij weg achter de eerste
const CHIPS_EXP := 0.75         # aantal fiches ~ CHIPS_K x (bedrag in tienden van de grote blind)^0,75: 100 bb ~ 82 fiches
const CHIPS_K := 0.4611         # (82 / 1000^0,75); bijna lineair: een pot van 10% van je stack maakt de stapel zo'n 7% hoger
const RICH_MIN_CHIPS := 24      # stapels vanaf zoveel fiches krijgen hogere waarden (zie display_breakdown)
const FULL_FROM := 150          # vanaf zoveel fiches: volle stapel (zie _full_breakdown)
const LOOSE := 8                # zoveel losse fiches van een waarde mogen bovenop een andere kolom
const FINALE_GAP := 0.06        # inwisselen: de nieuwe hoogste fiches komen als laatste, een voor een (s) ...
const FINALE_MAX := 6           # ... hooguit zoveel, uit de bak van de dealer (grow_to, opts.tray)
const WOBBLE := 0.45            # zo lang wiebelt een gelande fiche na (s)
const EMBLEM := "res://assets/brand/chip_emblem.png"   # wit masker van het embleem (tools/brand/make_brand.gd)

static var _mesh: ArrayMesh = null
static var _mats := {}
static var _split_cache := {}
static var unit := 10           # grote blind van de tafel (TableView zet hem per hand): stapelgrootte t.o.v. het spel

var amount := 0
var show_label := true
var label_muted := false        # tijdelijk geen label (inzet onderweg naar de pot); weer aan bij de volgende set_amount
var pile := false               # pot: stapels los door elkaar in plaats van in een nette rij
var flip := false               # hoge waarden aan de kant van de pot (zo ziet de speler ze bij de anderen liggen)
var anim_speed := 1.0           # tempo van grow_to (TableView.spd())
var _height := 0.0
var _label: Label3D
var _holder: Node3D
var _mmis := {}                 # denominatie -> MultiMeshInstance3D
var _xfs := {}                  # denominatie -> [Transform3D] (lokaal)
var _cur := {}                  # denominatie -> [Transform3D]: wat er nu getoond wordt (ook tijdens grow_to)
var _anim = null                # Dictionary tijdens grow_to
var _fly_root: Node3D

func _init(p_label := true) -> void:
	show_label = p_label
	_holder = Node3D.new()
	add_child(_holder)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	# inzetbedrag: even groot op het scherm (fixed_size), maar kleiner en subtieler dan voorheen (review C69: de
	# blindlabels 5/10 lagen te groot over de fiches en het vilt). Dieptetest aan, zodat fiches het label niet overschrijven.
	_label.fixed_size = true
	_label.pixel_size = 0.00052
	_label.no_depth_test = false
	_label.font = Mats.serif_bold()
	_label.font_size = 38
	_label.outline_size = 11
	_label.outline_modulate = Color(0.06, 0.03, 0.02, 0.88)
	_label.modulate = Color(1.0, 0.9, 0.68)
	_label.position = Vector3(0, 0.1, 0)
	_label.visible = false
	add_child(_label)
	set_process(false)

static func _ensure() -> void:
	if _mesh != null:
		return
	var R := CHIP_R
	var H := CHIP_H
	var b := H * 0.22
	var prof := PackedVector2Array([
		Vector2(0, H * 0.5), Vector2(R - b, H * 0.5), Vector2(R - b, H * 0.5), Vector2(R, H * 0.5 - b),
		Vector2(R, H * 0.5 - b), Vector2(R, -H * 0.5 + b), Vector2(R, -H * 0.5 + b), Vector2(R - b, -H * 0.5),
		Vector2(R - b, -H * 0.5), Vector2(0, -H * 0.5)])
	prof.reverse()   # profielen lopen tegen de klok in (onderzijde, buitenrand, bovenzijde)
	_mesh = MeshUtil.lathe(prof, 40)
	var emblem: Texture2D = load(EMBLEM) if ResourceLoader.exists(EMBLEM) else null
	for d in DENOMS:
		var m := ShaderMaterial.new()
		m.shader = load("res://game/shaders/chip.gdshader")
		var base: Color = COLORS[d]
		m.set_shader_parameter("base_color", base)
		m.set_shader_parameter("stripe_color", Color(0.93, 0.91, 0.85) if base.get_luminance() < 0.7 else Color(0.2, 0.18, 0.2))
		m.set_shader_parameter("inlay_color", base.lerp(Color(0.95, 0.92, 0.85), 0.72))
		m.set_shader_parameter("chip_radius", CHIP_R)
		var pat: Array = PATTERNS.get(d, [8, 0.4])
		m.set_shader_parameter("segments", int(pat[0]))
		m.set_shader_parameter("edge_duty", float(pat[1]))
		m.set_shader_parameter("chip_value", d)
		if emblem != null:
			m.set_shader_parameter("emblem_tex", emblem)
			m.set_shader_parameter("has_emblem", true)
		# review R2-068: het zijpatroon van de fiche is vereenvoudigd (rustig, laag contrast, snel fadend op afstand);
		# het bovenvlak (embleem en inlay) houdt het volledige detail.
		m.set_shader_parameter("side_simple", 1.0)
		_mats[d] = m

static func breakdown(value: int) -> Array:
	var out: Array = []
	var rest := value
	for d in DENOMS:
		var n: int = rest / d
		if n > 0:
			out.append([d, n])
			rest -= n * d
	return out

func set_amount(value: int) -> void:
	label_muted = false
	if value == amount and _holder.get_child_count() > 0:
		_update_label()
		return
	if _anim != null:
		_anim_finish()
	amount = value
	_ensure()
	for c in _holder.get_children():
		c.queue_free()
		_holder.remove_child(c)
	_mmis = {}
	_xfs = {}
	_cur = {}
	_height = 0.0
	if value <= 0:
		_update_label()
		return
	for e in layout(value, pile, flip):
		var denom: int = e[0]
		var xf: Transform3D = e[1]
		_height = maxf(_height, xf.origin.y + CHIP_H * 0.5)
		if not _xfs.has(denom):
			_xfs[denom] = []
		_xfs[denom].append(xf)
	for denom in _xfs:
		var list: Array = _xfs[denom]
		var mmi := _make_mmi(denom, list.size())
		for q in list.size():
			mmi.multimesh.set_instance_transform(q, list[q])
		_holder.add_child(mmi)
		_mmis[denom] = mmi
		_cur[denom] = list.duplicate()
	_update_label()

static func _make_mmi(denom: int, count: int) -> MultiMeshInstance3D:
	_ensure()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _mesh
	mm.instance_count = count
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mats[denom]
	return mmi

## Waar elke fiche van een stapel met waarde `value` ligt (lokale ruimte van de stapel): [[denominatie, Transform3D], ...],
## kolom na kolom, in elke kolom van onder naar boven. Kolommen in rijen van PER_ROW naast elkaar, volgende rij ervoor
## (-z = naar het midden van de tafel). `p_pile`: pot (net niet in het gelid, zoals de dealer ze bij elkaar schuift).
static func layout(value: int, p_pile := false, p_flip := false) -> Array:
	var out: Array = []
	if value <= 0:
		return out
	var cols: Array = column_list(display_breakdown(value)).slice(0, MAX_COLUMNS)
	if p_flip:
		cols = _one_row(cols)
	var n := cols.size()
	var per_row := mini(n, PER_ROW_FAR if p_flip else PER_ROW)
	for k in n:
		var row := k / per_row
		var rows := (n + per_row - 1) / per_row
		var col_in_row := k % per_row
		var in_this_row := mini(per_row, n - row * per_row)
		var x := (col_in_row - (in_this_row - 1) / 2.0) * (CHIP_R * 2.08)
		var z := -row * (CHIP_R * 2.06)
		if p_flip:
			# breder dan vier kolommen: alleen van de kaarten af, die liggen er links naast
			x = -x + maxi(per_row - PER_ROW, 0) * 0.5 * (CHIP_R * 2.08)
			z = -(rows - 1 - row) * (CHIP_R * 2.06)
		if p_pile:
			x += _jit(k, 31) * CHIP_R * 0.25
			z += _jit(k, 47) * CHIP_R * 0.25 + (n / per_row) * CHIP_R
		var j := -1
		for part in cols[k]:
			for _q in part[1]:
				j += 1
				var lean := 0.0007 if p_pile else 0.0004
				var p := Vector3(x + _jit(k, j) * lean * 2.0, CHIP_H * (j + 0.5), z + _jit(k, j + 7) * lean * 2.0)
				# fiches liggen vrijwel recht op elkaar (alleen een lichte draai), zodat het coupurecijfer op de bovenste
				# fiche leesbaar blijft; een potstapel (p_pile) ligt wat losser
				out.append([part[0], Transform3D(Basis(Vector3.UP, _jit(k + 3, j + 11) * (0.7 if p_pile else 0.22)), p)])
	return out

## Alle fiches in één rij van hooguit PER_ROW_FAR kolommen: wat daar niet in past komt bovenop de laagste kolommen. Zo is
## een stapel van 200 grote blinds van voren breder en hoger dan een van 100, en een van 350 weer hoger.
static func _one_row(cols: Array) -> Array:
	if cols.size() <= PER_ROW_FAR:
		return cols
	var out: Array = []
	var high := PackedInt32Array()
	for c in cols.slice(0, PER_ROW_FAR):
		out.append((c as Array).duplicate())
		high.append(_total(c))
	for c in cols.slice(PER_ROW_FAR):
		for part in c:
			var left: int = part[1]
			var each := ceili(float(left) / PER_ROW_FAR)
			while left > 0:
				var low := 0
				for k in high.size():
					if high[k] < high[low]:
						low = k
				var q := mini(each, left)
				out[low].append([part[0], q])
				high[low] += q
				left -= q
	return out

## Hoeveel fiches een stapel met deze waarde laat zien: groeit met het bedrag^0,75 (in verhouding tot de grote blind,
## `unit`), zodat een dubbele stack zo'n 68% meer fiches heeft en ook een kleine pot de stapel zichtbaar verhoogt;
## plafond MAX_COLUMN x MAX_COLUMNS.
static func target_chips(value: int) -> int:
	if value <= 0:
		return 0
	var vn := float(value) * 10.0 / float(maxi(unit, 1))
	return clampi(int(round(CHIPS_K * pow(vn, CHIPS_EXP))), 1, MAX_COLUMN * MAX_COLUMNS)

## Aantallen per denominatie zoals een echte stapel eruitziet: [[waarde, aantal], ...], de hoogste eerst. Het aantal fiches
## volgt target_chips (groeigevoel bij winst), de kleur vertelt hoe rijk iemand is: een flink deel van het bedrag zit in
## hogere waarden (bij blinds 5/10: zwart vanaf ~50 bb, paars vanaf ~200 bb, daarna goud), de rest is kleingeld.
static func display_breakdown(value: int) -> Array:
	if value <= 0:
		return []
	var key := Vector2i(value, unit) if value < 0x7fffffff else Vector2i.ZERO
	if key != Vector2i.ZERO and _split_cache.has(key):
		return _split_cache[key]
	var out := _rich_breakdown(value)
	if out.is_empty():
		out = _plain_breakdown(value)
	if key != Vector2i.ZERO:
		if _split_cache.size() > 400:
			_split_cache.clear()
		_split_cache[key] = out
	return out

## Verdeling met hoge fiches, of [] als het bedrag daar te klein (of te groot) voor is. Uitgangspunt: alle fiches zijn de
## kleinste waarde `lo`; wat er dan nog over is van het bedrag gaat in het vervangen van fiches door hogere waarden.
static func _rich_breakdown(value: int) -> Array:
	var target := target_chips(value)
	if target < RICH_MIN_CHIPS:
		return []
	var bb := float(value) / maxi(unit, 1)
	if target >= FULL_FROM:
		return _full_breakdown(value, bb)
	var lo_i := -1
	for k in DENOMS.size():
		if float(DENOMS[k]) * target * 1.15 <= value:
			lo_i = k
			break
	if lo_i < 2:
		return []
	var lo: int = DENOMS[lo_i]
	var small := breakdown(value % lo)          # wat niet in `lo` past
	var small_n := _total(small)
	var share := clampf(remap(bb, 50.0, 190.0, 0.35, 0.6), 0.35, 0.6)      # hoe rijker, hoe meer in de hogere waarde
	for n in range(target - small_n, target / 2, -1):
		var split := _split(value - value % lo, n, lo_i, share)
		split.append_array(small)
		if column_list(split).size() <= MAX_COLUMNS:
			return split
	return []

## Volle stapel (vanaf ~225 bb): zes kolommen kleingeld, ongeveer half om half in twee kleuren, en
## twee kolommen met hoge waarden ervoor; een restje ligt erbovenop. De stapel blijft groot, de kleuren verschuiven met
## het bedrag: rood, groen en zwart, dan steeds meer paars, daarna goud en blauw.
static func _full_breakdown(value: int, bb: float) -> Array:
	var aim := 137.0 + clampf((bb - 220.0) / 20.0, 0.0, 12.0)
	var bulk := MAX_COLUMNS - 2
	var best: Array = []
	var best_score := -1e9
	for c_i in range(3, DENOMS.size()):
		var cheap: int = DENOMS[c_i]
		var lo: int = DENOMS[c_i - 1]
		var full_lo := lo * MAX_COLUMN * bulk
		if cheap * 4 < unit or cheap * MAX_COLUMN * bulk > value * 0.45 or full_lo < value * 0.2:
			continue
		for k in bulk + 1:
			var n_lo := k * MAX_COLUMN
			var n_cheap := (bulk - k) * MAX_COLUMN
			# zo veel van de kleinste dat de rest rond uitkomt op de waarde erboven
			var even := value - value % cheap
			for q in (lo / cheap if n_cheap > 0 else 0):
				if (even - n_cheap * cheap) % lo == 0:
					break
				n_cheap -= 1
			var rest := value - n_lo * lo - n_cheap * cheap
			if rest < 0:
				break
			for m_i in range(maxi(0, c_i - 4), c_i - 1):
				var mid: int = DENOMS[m_i]
				for h_i in range(maxi(0, m_i - 2), m_i + 1):
					var hi: int = DENOMS[h_i]
					for a in range(0 if h_i == m_i else 1, 1 if h_i == m_i else mini(MAX_COLUMN, rest / hi) + 1):
						var b := mini(MAX_COLUMN, (rest - a * hi) / mid)
						var left := rest - a * hi - b * mid
						if left >= mid * LOOSE:
							continue
						var score := -absf(n_lo + n_cheap + a + b - aim) - absf(k - 3.0) * 1.5 + minf(a, 6.0) * 0.9 - c_i * 0.5
						if score <= best_score:
							continue
						var small := breakdown(left)
						if _total(small) > LOOSE:
							continue
						var split := _merge([[hi, a], [mid, b], [lo, n_lo], [cheap, n_cheap]], small)
						if column_list(split).size() <= MAX_COLUMNS:
							best_score = score
							best = split
	return best

## Twee verdelingen samen, de hoogste waarde eerst.
static func _merge(a: Array, b: Array) -> Array:
	var got := {}
	for pair in a + b:
		got[pair[0]] = got.get(pair[0], 0) + pair[1]
	var out: Array = []
	for d in DENOMS:
		if got.get(d, 0) > 0:
			out.append([d, got[d]])
	return out

static func _total(pairs: Array) -> int:
	var n := 0
	for pair in pairs:
		n += pair[1]
	return n

## De kolommen van een verdeling: [[[waarde, aantal], ...van onder naar boven], ...]. Een handvol kleingeld (hooguit
## LOOSE fiches van een waarde) krijgt geen eigen kolom, maar ligt bovenop de laagste kolom met ruimte.
static func column_list(pairs: Array) -> Array:
	var cols: Array = []
	for k in pairs.size():
		var left: int = pairs[k][1]
		if k > 0 and left <= LOOSE and cols.size() >= 2:
			var low := -1
			var low_n := MAX_COLUMN
			for c in cols.size():
				var n := _total(cols[c])
				if n + left <= MAX_COLUMN and n < low_n:
					low = c
					low_n = n
			if low >= 0:
				cols[low].append([pairs[k][0], left])
				continue
		while left > 0:
			var h := mini(left, MAX_COLUMN)
			cols.append([[pairs[k][0], h]])
			left -= h
	return cols

## `n` fiches van DENOMS[lo_i], waarvan er zoveel door hogere vervangen zijn dat de waarde klopt (hooguit een paar extra).
static func _split(value: int, n: int, lo_i: int, share: float) -> Array:
	var lo: int = DENOMS[lo_i]
	var extra := value - n * lo
	var got := {}
	for step in [[2, share], [1, 1.0]]:
		var d_i: int = lo_i - step[0]
		if d_i < 0:
			continue
		var gain: int = DENOMS[d_i] - lo
		var c: int = mini(int(extra * float(step[1])) / gain, n)
		if c > 0:
			got[DENOMS[d_i]] = c
			extra -= c * gain
			n -= c
	n += extra / lo
	var out: Array = []
	for d in DENOMS:
		if got.has(d):
			out.append([d, got[d]])
	if n > 0:
		out.append([lo, n])
	return out

## Gewone verdeling, voor inzetten en kleine stapels. Begint bij zo weinig mogelijk fiches (breakdown()) en wisselt
## dan steeds een fiche van de grootste waarde om in kleinere (zoals een speler kleingeld heeft), tot het aantal fiches
## bij het bedrag past (target_chips: 100 bb ~ 82 fiches, 200 bb ~ 138, ~250 bb en meer = het plafond van 160). Boven het plafond
## stoppen het wisselen eerder: de stapel krijgt dan steeds hogere waarden (andere kleuren) in plaats van meer fiches.
## Hoogstens MAX_COLUMNS kolommen van MAX_COLUMN.
static func _plain_breakdown(value: int) -> Array:
	if value <= 0:
		return []
	var counts_d := {}
	for pair in breakdown(value):
		counts_d[pair[0]] = pair[1]
	var target := target_chips(value)
	for _guard in 400:
		var total := 0
		for d in counts_d:
			total += counts_d[d]
		var big := -1
		for d in DENOMS:
			if d > DENOMS[-1] and counts_d.get(d, 0) > 0:
				big = d
				break
		if big < 0:
			break
		var change := breakdown_below(big)
		var add := 0
		for pair in change:
			add += pair[1]
		if total - 1 + add > target:
			break
		var trial := counts_d.duplicate()
		trial[big] -= 1
		if trial[big] == 0:
			trial.erase(big)
		for pair in change:
			trial[pair[0]] = trial.get(pair[0], 0) + pair[1]
		var cols := 0
		for d in trial:
			cols += ceili(trial[d] / float(MAX_COLUMN))
		if cols > MAX_COLUMNS:
			break
		counts_d = trial
	var out: Array = []
	for d in DENOMS:
		if counts_d.get(d, 0) > 0:
			out.append([d, counts_d[d]])
	return out

## Aantal fiches per denominatie zoals de stapel ze toont.
static func counts(value: int) -> Dictionary:
	var c := {}
	for pair in display_breakdown(value):
		c[pair[0]] = pair[1]
	return c

## Totaal aantal fiches dat een stapel met deze waarde toont.
static func chip_count(value: int) -> int:
	var n := 0
	for pair in display_breakdown(value):
		n += pair[1]
	return n

## Wisselgeld voor één fiche van waarde `d` in de eerstvolgende kleinere waarden (bv. 25 -> 5 x 5, 1000 -> 2 x 500).
static func breakdown_below(d: int) -> Array:
	var out: Array = []
	var rest := d
	for e in DENOMS:
		if e >= d:
			continue
		var n: int = rest / e
		if n > 0:
			out.append([e, n])
			rest -= n * e
	return out

static func _jit(a: int, b: int) -> float:
	return fposmod(sin(a * 12.9898 + b * 78.233) * 43758.5453, 1.0) - 0.5

func _update_label() -> void:
	_label.visible = show_label and amount > 0 and not label_muted
	_label.text = format_label(amount)
	# review C69: label iets hoger boven de stapel, zodat het de fiches en het vilt eromheen vrijlaat
	_label.position.y = _height + 0.062

## Voor het ontwijken door naamplaatjes: staat het zwevende getal zichtbaar, waar (wereldpositie) en welke tekst.
func label_info() -> Dictionary:
	if _label == null or not _label.visible or not is_inside_tree():
		return {}
	return {"pos": _label.global_position, "text": _label.text}

## Label meteen verbergen (bv. zodra de inzet naar de pot schuift).
func mute_label() -> void:
	label_muted = true
	if _label != null:
		_update_label()

## Zwevend inzetgetal boven de fiches: hele grote bedragen afgekort (12.5M, 1.29B), zodat het label smal blijft en geen
## naamplaatje bedekt. Onder 10 miljoen gewoon met duizendtallen.
static func format_label(v: int) -> String:
	var f := float(v)
	if v >= 1000000000000:
		return String.num(f / 1e12, 2) + "T"
	if v >= 1000000000:
		return String.num(f / 1e9, 2) + "B"
	if v >= 10000000:
		return String.num(f / 1e6, 1) + "M"
	return format_amount(v)

static func format_amount(v: int) -> String:
	var s := str(v)
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += ","
		out += s[i]
	return out

# ------------------------------------------------------------------ fiches erbij (gewonnen pot)

## Alle fiches van deze stapel in wereldruimte: [[denominatie, Transform3D], ...] (bv. de pot die naar een stack gaat).
func chip_transforms_global() -> Array:
	var out: Array = []
	var g := global_transform if is_inside_tree() else transform
	for d in _xfs:
		for xf in _xfs[d]:
			out.append([d, g * (xf as Transform3D)])
	return out

## Kolommen van deze stapel: [[x, z, hoogte van de bovenkant], ...] (lokale ruimte), bv. om handen ernaast te leggen.
func columns() -> Array:
	var out: Array = []
	if amount > 0:
		for xf in _column_tops():
			out.append([xf.origin.x, xf.origin.z, xf.origin.y + CHIP_H * 0.5])
	return out

func animating() -> bool:
	return _anim != null

## Groeit naar `value`: de fiches uit `sources` ([[denominatie, Transform3D in wereldruimte], ...], bv. de pot die net
## voor de speler ligt) springen een voor een in een boogje op de stapel, de bovenste van de pot eerst, en wiebelen bij
## het landen even na. Per waarde komen ze bovenop de kolommen; zijn er meer potfiches dan de stapel er laat zien (een
## grotere stapel wisselt naar hogere waarden), dan vallen de overige bovenop een kolom en gaan erin op.
## opts: "spread" (factor op de tijd waarin alle fiches vertrekken, bv. 1,4 bij een grote pot).
## Geeft de duur terug in animatieseconden (deel door anim_speed voor echte seconden).
func grow_to(value: int, sources: Array, opts := {}) -> float:
	if _anim != null:
		_anim_finish()
	var old := counts(amount)
	set_amount(value)
	if value <= 0:
		grown.emit()
		return 0.0
	# 1. welke fiches komen erbij: per waarde de bovenste van de nieuwe stapel
	var arrivals: Array = []      # [denom, q]
	var taken := {}
	for d in _xfs:
		var order := _top_first(_xfs[d])
		var need := mini(maxi(0, order.size() - int(old.get(d, 0))), order.size())
		for k in need:
			arrivals.append([d, order[k]])
			taken["%d:%d" % [d, order[k]]] = true
	# inwisselen: de nieuwe fiches van de hoogste waarde komen straks als laatste, uit de bak van de dealer
	var finale: Array = []
	if opts.has("tray"):
		var top: int = counts(value).keys().max()
		for a in arrivals:
			if a[0] == top and finale.size() < FINALE_MAX:
				finale.append(a)
		arrivals = arrivals.filter(func(a): return not finale.has(a))
		finale.reverse()             # van onder naar boven
	# altijd een paar fiches die zichtbaar binnenkomen, ook als de stapel alleen van kleur wisselt
	var min_arrive := mini(chip_count(value), clampi(sources.size(), 6, 24))
	if arrivals.size() < min_arrive:
		var rest: Array = []
		for d in _xfs:
			for q in _xfs[d].size():
				if not taken.has("%d:%d" % [d, q]):
					rest.append([d, q])
		rest.sort_custom(func(a, b): return _xfs[a[0]][a[1]].origin.y > _xfs[b[0]][b[1]].origin.y)
		for e in rest:
			if arrivals.size() >= min_arrive:
				break
			arrivals.append(e)
	# per waarde van onder naar boven (zo wordt een kolom nooit van boven gevuld)
	arrivals.sort_custom(func(a, b):
		var pa: Vector3 = _xfs[a[0]][a[1]].origin
		var pb: Vector3 = _xfs[b[0]][b[1]].origin
		if absf(pa.y - pb.y) > 0.0001:
			return pa.y < pb.y
		return pa.x < pb.x)
	# 2. waar ze vandaan komen: de potfiches per waarde, de bovenste eerst
	var inv := (global_transform if is_inside_tree() else transform).affine_inverse()
	var buckets := {}
	for s in sources:
		var sd: int = s[0]
		if not buckets.has(sd):
			buckets[sd] = []
		buckets[sd].append(inv * (s[1] as Transform3D))
	for sd in buckets:
		buckets[sd].sort_custom(func(a, b): return a.origin.y > b.origin.y)
	var flyers: Array = []
	var unmatched: Array = []
	for a in arrivals:
		var d: int = a[0]
		if buckets.has(d) and not buckets[d].is_empty():
			flyers.append({"rd": d, "src": buckets[d].pop_front(), "d": d, "q": a[1]})
		else:
			unmatched.append(a)
	var left: Array = []          # overgebleven potfiches [denom, Transform3D], bovenste eerst
	for sd in buckets:
		for xf in buckets[sd]:
			left.append([sd, xf])
	left.sort_custom(func(a, b): return a[1].origin.y > b[1].origin.y)
	var fallback := Transform3D(Basis(), Vector3(0.0, CHIP_H * 0.5, -0.14))
	for a in unmatched:
		if not left.is_empty():
			var s: Array = left.pop_front()
			flyers.append({"rd": s[0], "src": s[1], "d": a[0], "q": a[1]})
		else:
			flyers.append({"rd": a[0], "src": fallback, "d": a[0], "q": a[1]})
			fallback = fallback.translated(Vector3(0, CHIP_H, 0))
	# de rest valt bovenop een kolom en gaat erin op
	var tops := _column_tops()
	var r := 0
	for s in left:
		flyers.append({"rd": s[0], "src": s[1], "d": -1, "q": -1, "dst": tops[r % tops.size()]})
		r += 1
	# 3. vertrekvolgorde: de bovenste potfiche eerst (de potkolommen slinken van boven af)
	flyers.sort_custom(func(a, b):
		var ya: float = a["src"].origin.y
		var yb: float = b["src"].origin.y
		if absf(ya - yb) > 0.0001:
			return ya > yb
		return a["src"].origin.x < b["src"].origin.x)
	var n_pot := flyers.size()
	var spread: float = clampf(0.03 * n_pot, 0.25, 0.8) * float(opts.get("spread", 1.0))
	if not finale.is_empty():
		spread = maxf(spread * 0.8, 0.2)        # het inwisselen past in dezelfde tijd
		var from_tray := Transform3D(Basis(), inv * (opts["tray"] as Vector3))
		for a in finale:
			flyers.append({"rd": a[0], "src": from_tray, "d": a[0], "q": a[1], "late": true})
	var n := flyers.size()
	_fly_root = Node3D.new()
	_fly_root.name = "Flying"
	add_child(_fly_root)
	var per_denom := {}
	for f in flyers:
		per_denom[f["rd"]] = per_denom.get(f["rd"], 0) + 1
	var fly_mmis := {}
	var fill := {}
	for d in per_denom:
		var mmi := _make_mmi(d, per_denom[d])
		_fly_root.add_child(mmi)
		fly_mmis[d] = mmi
		fill[d] = 0
	var end := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(value) ^ n
	for k in n:
		var f: Dictionary = flyers[k]
		if f["q"] >= 0:
			f["dst"] = _xfs[f["d"]][f["q"]]
			_set_xf(f["d"], f["q"], _hidden(f["dst"].origin))
		var src: Transform3D = f["src"]
		var dst: Transform3D = f["dst"]
		var flat := Vector3(dst.origin.x - src.origin.x, 0.0, dst.origin.z - src.origin.z)
		var dist := flat.length()
		f["fq"] = fill[f["rd"]]
		fill[f["rd"]] += 1
		f["mmi"] = fly_mmis[f["rd"]]
		f["t0"] = spread * (float(k) / maxf(n_pot - 1, 1)) * (0.85 + 0.3 * rng.randf())
		if f.has("late"):
			f["t0"] = spread + (k - n_pot) * FINALE_GAP
		f["dur"] = 0.2 + dist * 0.6 + rng.randf() * 0.04
		f["h"] = 0.018 + dist * 0.16 + maxf(0.0, dst.origin.y - src.origin.y) * 0.5
		var side := Vector3(-flat.z, 0.0, flat.x).normalized() if dist > 0.001 else Vector3.RIGHT
		f["axis"] = side
		f["spin"] = rng.randf_range(0.25, 0.55) * (1.0 if rng.randf() < 0.5 else -1.0)
		var wob_a := rng.randf() * TAU
		f["wob_axis"] = Vector3(cos(wob_a), 0.0, sin(wob_a))
		f["landed"] = false
		f["mmi"].multimesh.set_instance_transform(f["fq"], _hidden(src.origin) if f.has("late") else src)
		end = maxf(end, f["t0"] + f["dur"])
	_anim = {"t": 0.0, "flyers": flyers, "end": end + WOBBLE, "landed": 0}
	set_process(true)
	return end + WOBBLE

func _set_xf(d: int, q: int, xf: Transform3D) -> void:
	_mmis[d].multimesh.set_instance_transform(q, xf)
	_cur[d][q] = xf

static func _hidden(at: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), at)

## Indexen van de lijst, de hoogste fiche eerst.
static func _top_first(list: Array) -> Array:
	var idx: Array = range(list.size())
	idx.sort_custom(func(a, b): return list[a].origin.y > list[b].origin.y)
	return idx

## Bovenste fiche van elke kolom (lokaal).
func _column_tops() -> Array:
	var tops := {}
	for d in _xfs:
		for xf in _xfs[d]:
			var key := "%d_%d" % [roundi(xf.origin.x * 100.0), roundi(xf.origin.z * 100.0)]
			if not tops.has(key) or xf.origin.y > tops[key].origin.y:
				tops[key] = xf
	var out: Array = tops.values()
	if out.is_empty():
		out.append(Transform3D(Basis(), Vector3(0, CHIP_H * 0.5, 0)))
	return out

func _process(delta: float) -> void:
	if _anim == null:
		set_process(false)
		return
	var a: Dictionary = _anim
	a["t"] += delta * anim_speed
	var t: float = a["t"]
	for f in a["flyers"]:
		var w: float = (t - f["t0"]) / f["dur"]
		if w <= 0.0:
			continue
		var src: Transform3D = f["src"]
		var dst: Transform3D = f["dst"]
		if w < 1.0:
			var e := w * w * (3.0 - 2.0 * w)
			var p := src.origin.lerp(dst.origin, e)
			p.y = lerpf(src.origin.y, dst.origin.y, w) + f["h"] * 4.0 * w * (1.0 - w)
			var b := src.basis.slerp(dst.basis, e)
			b = Basis(f["axis"], sin(w * PI) * f["spin"]) * b
			f["mmi"].multimesh.set_instance_transform(f["fq"], Transform3D(b, p))
			continue
		if not f["landed"]:
			f["landed"] = true
			f["mmi"].multimesh.set_instance_transform(f["fq"], _hidden(dst.origin))
			a["landed"] += 1
			chip_landed.emit(dst.origin, a["landed"])
		if f["q"] < 0:
			continue
		# geland: even nawiebelen (kantelen dat snel uitdooft, een heel klein stuitertje)
		var tl: float = t - f["t0"] - f["dur"]
		var xf := dst
		if tl < WOBBLE:
			var damp := exp(-9.0 * tl)
			var tilt := 0.11 * damp * sin(34.0 * tl)
			xf = Transform3D(Basis(f["wob_axis"], tilt) * dst.basis, dst.origin + Vector3(0, absf(sin(34.0 * tl)) * 0.0011 * exp(-12.0 * tl), 0))
		_set_xf(f["d"], f["q"], xf)
	if t >= a["end"]:
		_anim_finish()

## grow_to meteen afronden: alles op zijn plek, vliegende fiches weg.
func _anim_finish() -> void:
	if _anim == null:
		return
	var a: Dictionary = _anim
	_anim = null
	set_process(false)
	for f in a["flyers"]:
		if f["q"] >= 0 and _mmis.has(f["d"]):
			_set_xf(f["d"], f["q"], f["dst"])
	if _fly_root != null and is_instance_valid(_fly_root):
		_fly_root.queue_free()
		remove_child(_fly_root)
	_fly_root = null
	grown.emit()

## Lopende grow_to nu afronden (bv. bij een nieuwe hand).
func finish_now() -> void:
	_anim_finish()
