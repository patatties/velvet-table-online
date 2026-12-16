extends RefCounted
## Snel rekenwerk voor de bots: handen waarderen met bitmaskers en opzoektabellen (zelfde score als hand_evaluator.gd,
## veel sneller) en de rangschikking van starthanden. Puur rekenwerk, kent geen tafel en geen andere spelers.

const PAIR := 1
const TWO_PAIR := 2
const TRIPS := 3

static var POP := PackedByteArray()        # aantal rangen in een masker (13 bits, bit 0 = twee, bit 12 = aas)
static var HI := PackedByteArray()         # hoogste rang (2..14, 0 = leeg)
static var STR := PackedByteArray()        # hoogste kaart van de straat (0 = geen)
static var DRAW := PackedByteArray()       # hoeveel verschillende rangen maken er een straat van (2 = open, 1 = gat)
static var TOP5 := PackedInt32Array()      # vijf hoogste rangen als nibbles (hoogste op bit 16)
static var PRE := PackedFloat32Array()     # PRE[a * 52 + b]: plaats van de starthand, 0 = beste, 1 = slechtste

static func init_tables() -> void:
	if not PRE.is_empty():
		return
	POP.resize(8192)
	HI.resize(8192)
	STR.resize(8192)
	DRAW.resize(8192)
	TOP5.resize(8192)
	var runs: Array = []        # [masker, hoogste kaart], hoogste eerst; als laatste A-2-3-4-5
	for high in range(14, 5, -1):
		runs.append([31 << (high - 6), high])
	runs.append([0x100F, 5])
	for m in 8192:
		var top := 0
		var k := 0
		var hi := 0
		for b in range(12, -1, -1):
			if m & (1 << b):
				if k == 0:
					hi = b + 2
				if k < 5:
					top |= (b + 2) << (16 - 4 * k)
				k += 1
		POP[m] = k
		HI[m] = hi
		TOP5[m] = top
		if k >= 4:
			var missing := 0
			for run in runs:
				var hit: int = m & run[0]
				if hit == run[0]:
					STR[m] = run[1]
					break
				if POP[hit] == 4:
					missing |= run[0] & ~m
			DRAW[m] = 0 if STR[m] > 0 else POP[missing]
	_init_preflop()

## Bord (0 tot en met 5 kaarten) als teller: [1x, 2x, 3x, 4x gezien, vier kleuren, flush op het bord zelf].
static func base(cards: Array) -> PackedInt32Array:
	var b := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
	for c in cards:
		add(b, c)
	return b

static func add(b: PackedInt32Array, c: int) -> void:
	var r := 1 << (c % 13)
	b[3] |= b[2] & r
	b[2] |= b[1] & r
	b[1] |= b[0] & r
	b[0] |= r
	var s := 4 + c / 13
	b[s] |= r
	if POP[b[s]] >= 5:
		b[8] = b[s]

## Score van bord + twee eigen kaarten; gelijk aan HandEvaluator.evaluate.
static func score(b: PackedInt32Array, c1: int, c2: int) -> int:
	var r1 := 1 << (c1 % 13)
	var r2 := 1 << (c2 % 13)
	var m1 := b[0]
	var m2 := b[1]
	var m3 := b[2]
	var m4 := b[3]
	m4 |= m3 & r1
	m3 |= m2 & r1
	m2 |= m1 & r1
	m1 |= r1
	m4 |= m3 & r2
	m3 |= m2 & r2
	m2 |= m1 & r2
	m1 |= r2
	var s1 := c1 / 13
	var s2 := c2 / 13
	var fl := b[8]
	var f := b[4 + s1] | r1
	if s1 == s2:
		f |= r2
	elif POP[b[4 + s2] | r2] >= 5:
		fl = b[4 + s2] | r2
	if POP[f] >= 5:
		fl = f
	return _rate(m1, m2, m3, m4, fl)

## Score van alleen het bord.
static func score_board(b: PackedInt32Array) -> int:
	return _rate(b[0], b[1], b[2], b[3], b[8])

static func _rate(m1: int, m2: int, m3: int, m4: int, fl: int) -> int:
	if fl and STR[fl]:
		return 8 << 20 | STR[fl] << 16
	if m4:
		var q := HI[m4]
		return 7 << 20 | q << 16 | HI[m1 & ~(1 << (q - 2))] << 12
	if m3:
		var t := HI[m3]
		var full := m2 & ~(1 << (t - 2))
		if full:
			return 6 << 20 | t << 16 | HI[full] << 12
	if fl:
		return 5 << 20 | TOP5[fl]
	if STR[m1]:
		return 4 << 20 | STR[m1] << 16
	if m3:
		var t := HI[m3]
		return 3 << 20 | t << 16 | ((TOP5[m1 & ~(1 << (t - 2))] >> 4) & 0xFF00)
	if m2:
		var p := HI[m2]
		var pb := 1 << (p - 2)
		var rest := m2 & ~pb
		if rest:
			var p2 := HI[rest]
			return 2 << 20 | p << 16 | p2 << 12 | HI[m1 & ~pb & ~(1 << (p2 - 2))] << 8
		return 1 << 20 | p << 16 | ((TOP5[m1 & ~pb] >> 4) & 0xFFF0)
	return TOP5[m1]

## Trek (flop/turn) die met minstens een eigen kaart gemaakt wordt: 2 = flush- of open straatdraw, 1 = gatdraw, 0 = niets.
static func draw_kind(b: PackedInt32Array, c1: int, c2: int) -> int:
	var r1 := 1 << (c1 % 13)
	var r2 := 1 << (c2 % 13)
	var s1 := c1 / 13
	var s2 := c2 / 13
	if s1 == s2:
		if POP[b[4 + s1] | r1 | r2] == 4:
			return 2
	elif (POP[b[4 + s1] | r1] == 4 and c1 % 13 >= 7) or (POP[b[4 + s2] | r2] == 4 and c2 % 13 >= 7):
		return 2        # drie op het bord en een eigen kaart: alleen met een hoge kaart een echte draw
	var d := DRAW[b[0] | r1 | r2]
	return mini(d, 2) if d > DRAW[b[0]] else 0

## Maakt de eigen kaart het verschil (eigen paar of beter), of ligt de hand al op het bord?
static func own_hand(hero: int, board: int) -> bool:
	var cat := hero >> 20
	if cat == 0:
		return false
	if cat != board >> 20:
		return true
	match cat:
		PAIR, TRIPS: return hero >> 16 != board >> 16
		TWO_PAIR: return hero >> 12 != board >> 12
	return hero != board

# ------------------------------------------------------------------ starthanden

## Punten voor een starthand (Chen-telling met een kleine correctie voor de hoogste kaarten).
static func _chen(hi: int, lo: int, suited: bool) -> float:
	var v := hi / 2.0
	match hi:
		14: v = 10.0
		13: v = 8.0
		12: v = 7.0
		11: v = 6.0
	var tie := hi * 0.012 + lo * 0.02
	if hi == lo:
		return maxf(5.0, v * 2.0) + tie
	var gap := hi - lo - 1
	v -= [0.0, 1.0, 2.0, 4.0][gap] if gap < 4 else 5.0
	if gap <= 1 and hi < 12:
		v += 1.0
	if suited:
		v += 2.0
	if lo >= 10:
		v += 0.8
	elif hi == 14 and lo >= 8:
		v += 1.0
	return v + tie

static func _init_preflop() -> void:
	var rows: Array = []
	for hi in range(14, 1, -1):
		for lo in range(hi, 1, -1):
			if hi == lo:
				rows.append([_chen(hi, lo, false), hi, lo, 0, 6])
			else:
				rows.append([_chen(hi, lo, true), hi, lo, 1, 4])
				rows.append([_chen(hi, lo, false), hi, lo, 0, 12])
	# vaste volgorde, ook bij gelijke punten
	rows.sort_custom(func(x, y):
		for k in 4:
			if x[k] != y[k]:
				return x[k] > y[k]
		return false)
	var pct := {}
	var seen := 0
	for row in rows:
		pct[row[1] * 1000 + row[2] * 10 + row[3]] = (seen + row[4] * 0.5) / 1326.0
		seen += row[4]
	var out := PackedFloat32Array()
	out.resize(52 * 52)
	for a in 52:
		for b in 52:
			var ra := a % 13 + 2
			var rb := b % 13 + 2
			var suited := 1 if a / 13 == b / 13 and ra != rb else 0
			out[a * 52 + b] = pct[maxi(ra, rb) * 1000 + mini(ra, rb) * 10 + suited]
	PRE = out
