extends RefCounted
## Winstkans per open hand bij een bekend bord: exact zodra de flop er ligt (hooguit 990 borden), daarvoor een steekproef
## met vaste seed. Alleen open kaarten tellen mee: wat gefold is weet niemand aan tafel, en zo rekent elke LAN-client
## hetzelfde uit. Een gedeelde pot telt als deel (twee winnaars: elk een half).
## De rekenaar gebruikt bitmaskers zonder tijdelijke arrays; scores zijn gelijk aan HandEvaluator.evaluate.

const SAMPLES := 12000         # preflop: standaardfout hooguit 0,5 procentpunt

static var _top := PackedByteArray()        # masker (13 bits) -> hoogste rang 2..14
static var _cnt := PackedByteArray()        # masker -> aantal bits
static var _str := PackedByteArray()        # masker -> hoogste kaart van een straat, 0 = geen
static var _five := PackedInt32Array()      # masker -> hoogste vijf rangen als nibbles

## Tabellen vooraf maken (op de hoofdthread, bij het laden); daarna alleen lezen, dus veilig op een andere thread.
static func prepare() -> void:
	if _five.size() == 8192:
		return
	var top := PackedByteArray()
	var cnt := PackedByteArray()
	var st := PackedByteArray()
	var five := PackedInt32Array()
	top.resize(8192)
	cnt.resize(8192)
	st.resize(8192)
	five.resize(8192)
	for m in 8192:
		var n := 0
		var f := 0
		for r in range(12, -1, -1):
			if m & (1 << r):
				if n == 0:
					top[m] = r + 2
				if n < 5:
					f |= (r + 2) << (16 - 4 * n)
				n += 1
		cnt[m] = n
		five[m] = f
		for h in range(12, 3, -1):
			if (m >> (h - 4)) & 31 == 31:
				st[m] = h + 2
				break
		if st[m] == 0 and m & 0x100F == 0x100F:
			st[m] = 5
	_top = top
	_cnt = cnt
	_str = st
	_five = five

## Score van een hand uit vier kleurmaskers.
static func score(a: int, b: int, c: int, d: int) -> int:
	for m in [a, b, c, d]:
		if _cnt[m] >= 5:
			# met vijf van een kleur uit zeven kaarten kan er geen full house of carre zijn
			return (8 << 20) | (_str[m] << 16) if _str[m] > 0 else (5 << 20) | _five[m]
	var all := a | b | c | d
	var two := (a & b) | (a & c) | (a & d) | (b & c) | (b & d) | (c & d)
	if two == 0:
		return (4 << 20) | (_str[all] << 16) if _str[all] > 0 else _five[all]
	var three := (a & b & (c | d)) | (c & d & (a | b))
	var four := a & b & c & d
	if four != 0:
		return (7 << 20) | (_top[four] << 16) | (_top[all & ~four] << 12)
	if three != 0:
		var t := _top[three]
		var rest := two & ~(1 << (t - 2))
		if rest != 0:
			return (6 << 20) | (t << 16) | (_top[rest] << 12)
		if _str[all] > 0:
			return (4 << 20) | (_str[all] << 16)
		return (3 << 20) | (t << 16) | ((_five[all & ~three] >> 4) & 0xFF00)
	if _str[all] > 0:
		return (4 << 20) | (_str[all] << 16)
	var p := _top[two]
	var more := two & ~(1 << (p - 2))
	if more != 0:
		var q := _top[more]
		return (2 << 20) | (p << 16) | (q << 12) | (_top[all & ~(1 << (p - 2)) & ~(1 << (q - 2))] << 8)
	return (1 << 20) | (p << 16) | ((_five[all & ~two] >> 4) & 0xFFF0)

static func score_cards(cards: Array) -> int:
	prepare()
	var s := [0, 0, 0, 0]
	for c in cards:
		s[c / 13] |= 1 << (c % 13)
	return score(s[0], s[1], s[2], s[3])

## {stoel: [2 kaarten]}, bord (0-5) -> {stoel: aandeel 0..1}.
static func compute(hands: Dictionary, board: Array, samples := SAMPLES) -> Dictionary:
	prepare()
	var ids: Array = hands.keys()
	var n := ids.size()
	var known := {}
	var base := PackedInt32Array()       # per hand vier maskers: eigen kaarten + bord
	base.resize(n * 4)
	for c in board:
		known[c] = true
		for k in n:
			base[k * 4 + c / 13] |= 1 << (c % 13)
	for k in n:
		for c in hands[ids[k]]:
			known[c] = true
			base[k * 4 + c / 13] |= 1 << (c % 13)
	var deck := PackedInt32Array()
	for c in 52:
		if not known.has(c):
			deck.append(c)
	var share: Array = []
	share.resize(n)
	share.fill(0.0)
	var need := 5 - board.size()
	var total := 0
	if need <= 0:
		_add(base, n, [], share)
		total = 1
	elif need == 1:
		for c in deck:
			_add(base, n, [c], share)
		total = deck.size()
	elif need == 2:
		for x in deck.size():
			for y in range(x + 1, deck.size()):
				_add(base, n, [deck[x], deck[y]], share)
				total += 1
	else:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([hands.values(), board])
		var size := deck.size()
		var draw: Array = []
		draw.resize(need)
		for _s in samples:
			for j in need:
				var k := rng.randi_range(j, size - 1)
				var t := deck[k]
				deck[k] = deck[j]
				deck[j] = t
				draw[j] = t
			_add(base, n, draw, share)
		total = samples
	var out := {}
	for k in n:
		out[ids[k]] = share[k] / maxi(total, 1)
	return out

static func _add(base: PackedInt32Array, n: int, extra: Array, share: Array) -> void:
	var e0 := 0
	var e1 := 0
	var e2 := 0
	var e3 := 0
	for c in extra:
		var bit: int = 1 << (c % 13)
		match int(c) / 13:
			0: e0 |= bit
			1: e1 |= bit
			2: e2 |= bit
			_: e3 |= bit
	var best := -1
	var who := 0        # bitmasker van de beste handen
	var ties := 0
	for k in n:
		var o := k * 4
		var v := score(base[o] | e0, base[o + 1] | e1, base[o + 2] | e2, base[o + 3] | e3)
		if v > best:
			best = v
			who = 1 << k
			ties = 1
		elif v == best:
			who |= 1 << k
			ties += 1
	for k in n:
		if who & (1 << k):
			share[k] += 1.0 / ties

## Aandelen als tekst: hele procenten die samen 100 zijn; een kleine kans is nooit "0%" en een bijna zekere nooit "100%".
static func texts(shares: Dictionary) -> Dictionary:
	var out := {}
	var pct := {}
	var left := 100
	for i in shares:
		pct[i] = int(floor(shares[i] * 100.0 + 1e-9))
		left -= pct[i]
	var order: Array = shares.keys()
	order.sort_custom(func(x, y):
		var fx: float = shares[x] * 100.0 - pct[x]
		var fy: float = shares[y] * 100.0 - pct[y]
		return fx > fy if absf(fx - fy) > 1e-9 else x < y)
	for k in mini(left, order.size()):
		pct[order[k]] += 1
	for i in shares:
		var s: float = shares[i]
		if pct[i] <= 0 and s > 0.0:
			out[i] = "<1%"
		elif pct[i] >= 100 and s < 1.0:
			out[i] = ">99%"
		else:
			out[i] = "%d%%" % pct[i]
	return out
