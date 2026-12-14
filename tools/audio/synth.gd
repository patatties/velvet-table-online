extends RefCounted
## Kleine DSP-gereedschapskist voor tools/make_audio.gd: ruis, filters, resonatoren, galm en WAV-uitvoer.
## Alles is eigen werk (geen samples van derden); de geluiden worden vooraf gerenderd naar assets/audio/.

const SR := 44100

var rng := RandomNumberGenerator.new()

func _init(seed_value := 1) -> void:
	rng.seed = seed_value

static func buf(secs: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(secs * SR))
	return b

# ------------------------------------------------------------------ ruis

func white(n: int, amp := 1.0) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(n)
	for i in n:
		b[i] = (rng.randf() * 2.0 - 1.0) * amp
	return b

## Roze ruis (Paul Kellet, economy).
func pink(n: int) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(n)
	var b0 := 0.0
	var b1 := 0.0
	var b2 := 0.0
	for i in n:
		var w := rng.randf() * 2.0 - 1.0
		b0 = 0.99765 * b0 + w * 0.0990460
		b1 = 0.96300 * b1 + w * 0.2965164
		b2 = 0.57000 * b2 + w * 1.0526913
		b[i] = (b0 + b1 + b2 + w * 0.1848) * 0.2
	return b

## Bruine ruis (geïntegreerd, met lek).
func brown(n: int) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(n)
	var y := 0.0
	for i in n:
		y = y * 0.997 + (rng.randf() * 2.0 - 1.0) * 0.06
		b[i] = y
	return b

# ------------------------------------------------------------------ filters (RBJ-biquads)

static func _coefs(kind: String, freq: float, q: float, gain_db := 0.0) -> Array:
	var w0 := TAU * clampf(freq, 10.0, SR * 0.49) / SR
	var cw := cos(w0)
	var sw := sin(w0)
	var alpha := sw / (2.0 * q)
	var b0 := 0.0; var b1 := 0.0; var b2 := 0.0; var a0 := 1.0; var a1 := 0.0; var a2 := 0.0
	match kind:
		"lp":
			b0 = (1.0 - cw) * 0.5; b1 = 1.0 - cw; b2 = b0
			a0 = 1.0 + alpha; a1 = -2.0 * cw; a2 = 1.0 - alpha
		"hp":
			b0 = (1.0 + cw) * 0.5; b1 = -(1.0 + cw); b2 = b0
			a0 = 1.0 + alpha; a1 = -2.0 * cw; a2 = 1.0 - alpha
		"bp":
			b0 = alpha; b1 = 0.0; b2 = -alpha
			a0 = 1.0 + alpha; a1 = -2.0 * cw; a2 = 1.0 - alpha
		"peak":
			var A := pow(10.0, gain_db / 40.0)
			b0 = 1.0 + alpha * A; b1 = -2.0 * cw; b2 = 1.0 - alpha * A
			a0 = 1.0 + alpha / A; a1 = -2.0 * cw; a2 = 1.0 - alpha / A
	return [b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0]

## Vast filter, in place.
static func filt(b: PackedFloat32Array, kind: String, freq: float, q := 0.707, gain_db := 0.0) -> PackedFloat32Array:
	var c := _coefs(kind, freq, q, gain_db)
	var x1 := 0.0; var x2 := 0.0; var y1 := 0.0; var y2 := 0.0
	var c0: float = c[0]; var c1: float = c[1]; var c2: float = c[2]; var c3: float = c[3]; var c4: float = c[4]
	for i in b.size():
		var x := b[i]
		var y := c0 * x + c1 * x1 + c2 * x2 - c3 * y1 - c4 * y2
		x2 = x1; x1 = x; y2 = y1; y1 = y
		b[i] = y
	return b

## Filter met een frequentie die meeloopt met een functie f(t in s) -> Hz (coëfficiënten per blok van 64).
static func filt_sweep(b: PackedFloat32Array, kind: String, freq_fn: Callable, q := 0.707) -> PackedFloat32Array:
	var x1 := 0.0; var x2 := 0.0; var y1 := 0.0; var y2 := 0.0
	var c: Array = []
	for i in b.size():
		if i % 64 == 0:
			c = _coefs(kind, freq_fn.call(float(i) / SR), q)
		var x := b[i]
		var y: float = c[0] * x + c[1] * x1 + c[2] * x2 - c[3] * y1 - c[4] * y2
		x2 = x1; x1 = x; y2 = y1; y1 = y
		b[i] = y
	return b

## Eenpolig laagdoorlaat (zacht, voor ver weg).
static func onepole(b: PackedFloat32Array, freq: float) -> PackedFloat32Array:
	var a := exp(-TAU * freq / SR)
	var y := 0.0
	for i in b.size():
		y = b[i] * (1.0 - a) + y * a
		b[i] = y
	return b

# ------------------------------------------------------------------ bouwstenen

## Gedempte sinus (modus van een resonerend voorwerp), opgeteld bij `b` vanaf sample `at`.
static func mode(b: PackedFloat32Array, at: int, freq: float, decay: float, amp: float, phase := 0.0) -> void:
	var n := mini(b.size() - at, int(decay * 7.0 * SR))
	var k := exp(-1.0 / (decay * SR))
	var e := amp
	var w := TAU * freq / SR
	for i in n:
		b[at + i] += sin(w * i + phase) * e
		e *= k

## Kort ruisstootje (aanslag), met exponentieel verval.
func burst(b: PackedFloat32Array, at: int, decay: float, amp: float) -> void:
	var n := mini(b.size() - at, int(decay * 7.0 * SR))
	var k := exp(-1.0 / (decay * SR))
	var e := amp
	for i in n:
		b[at + i] += (rng.randf() * 2.0 - 1.0) * e
		e *= k

## Envelope: lineair aanzwellen, dan exponentieel weg.
static func env_ad(b: PackedFloat32Array, attack: float, decay: float) -> PackedFloat32Array:
	var na := maxi(1, int(attack * SR))
	for i in b.size():
		var t := float(i) / SR
		var g := float(i) / na if i < na else exp(-(t - attack) / decay)
		b[i] *= g
	return b

## Halve sinus-envelope over de hele buffer, met kracht `p` (>1 = puntiger).
static func env_hump(b: PackedFloat32Array, p := 1.0, peak_at := 0.5) -> PackedFloat32Array:
	var n := b.size()
	for i in n:
		var x := float(i) / n
		var u := x / peak_at if x < peak_at else 1.0 - (x - peak_at) / (1.0 - peak_at)
		b[i] *= pow(sin(clampf(u, 0.0, 1.0) * PI * 0.5), p)
	return b

static func mix_into(dst: PackedFloat32Array, src: PackedFloat32Array, at: int, gain := 1.0) -> void:
	var n := mini(src.size(), dst.size() - at)
	for i in n:
		if at + i >= 0:
			dst[at + i] += src[i] * gain

static func scale(b: PackedFloat32Array, g: float) -> PackedFloat32Array:
	for i in b.size():
		b[i] *= g
	return b

static func normalize(b: PackedFloat32Array, peak_db := -1.0) -> PackedFloat32Array:
	var m := 0.0
	for v in b:
		m = maxf(m, absf(v))
	if m > 0.0:
		scale(b, db_to_linear(peak_db) / m)
	return b

static func fade(b: PackedFloat32Array, fin: float, fout: float) -> PackedFloat32Array:
	var ni := int(fin * SR)
	var no := int(fout * SR)
	var n := b.size()
	for i in mini(ni, n):
		b[i] *= float(i) / ni
	for i in mini(no, n):
		b[n - 1 - i] *= float(i) / no
	return b

## Maakt een naadloze loop: de laatste `xf` seconden worden over het begin gekruist en afgeknipt.
static func make_loop(b: PackedFloat32Array, xf: float) -> PackedFloat32Array:
	var nx := int(xf * SR)
	var n := b.size() - nx
	var out := b.slice(0, n)
	for i in nx:
		var w := float(i) / nx
		out[i] = b[n + i] * sqrt(1.0 - w) + b[i] * sqrt(w)
	return out

## Eenvoudige galm (Freeverb-achtig: 8 kamfilters + 4 allpass), geeft alleen het natte signaal.
static func reverb(b: PackedFloat32Array, room := 0.82, damp := 0.3, offset := 0) -> PackedFloat32Array:
	var combs := [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617]
	var aps := [556, 441, 341, 225]
	var n := b.size()
	var out := PackedFloat32Array()
	out.resize(n)
	for c in combs:
		var L: int = c + offset
		var line := PackedFloat32Array()
		line.resize(L)
		var idx := 0
		var store := 0.0
		for i in n:
			var y := line[idx]
			store = y * (1.0 - damp) + store * damp
			line[idx] = b[i] * 0.015 + store * room
			idx += 1
			if idx >= L:
				idx = 0
			out[i] += y
	for a in aps:
		var L2: int = a + offset
		var line2 := PackedFloat32Array()
		line2.resize(L2)
		var j := 0
		for i in n:
			var bo := line2[j]
			var x := out[i]
			line2[j] = x + bo * 0.5
			out[i] = bo - x
			j += 1
			if j >= L2:
				j = 0
	return out

# ------------------------------------------------------------------ WAV

## Schrijft 16-bit PCM. `channels` = [mono] of [links, rechts].
static func write_wav(path: String, channels: Array, decim := 1) -> int:
	if decim > 1:
		var dch: Array = []
		for ch in channels:
			var c: PackedFloat32Array = filt(filt(ch.duplicate(), "lp", SR * 0.42 / decim), "lp", SR * 0.42 / decim)
			var o2 := PackedFloat32Array()
			o2.resize(c.size() / decim)
			for i in o2.size():
				o2[i] = c[i * decim]
			dch.append(o2)
		channels = dch
	var rate: int = SR / decim
	var nch := channels.size()
	var n: int = channels[0].size()
	var data := PackedByteArray()
	data.resize(n * nch * 2)
	var o := 0
	for i in n:
		for ch in nch:
			var v := int(clampf(channels[ch][i], -1.0, 1.0) * 32767.0)
			data.encode_s16(o, v)
			o += 2
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_buffer("RIFF".to_ascii_buffer())
	f.store_32(36 + data.size())
	f.store_buffer("WAVEfmt ".to_ascii_buffer())
	f.store_32(16)
	f.store_16(1)
	f.store_16(nch)
	f.store_32(rate)
	f.store_32(rate * nch * 2)
	f.store_16(nch * 2)
	f.store_16(16)
	f.store_buffer("data".to_ascii_buffer())
	f.store_32(data.size())
	f.store_buffer(data)
	f.close()
	return OK
