extends SceneTree
## Rendert alle geluiden en de muziek van Velvet Table naar assets/audio/*.wav. Volledig eigen synthese
## (geen samples van derden). Draaien vanuit mod\:
##   godot_console --headless --path . --script tools/make_audio.gd [-- --only naam1,naam2]
## Daarna: godot_console --headless --path . --import

const Synth = preload("res://tools/audio/synth.gd")
const SR := 44100
const OUT := "res://assets/audio/"

var only: PackedStringArray = []

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var oi := args.find("--only")
	if oi >= 0 and oi + 1 < args.size():
		only = args[oi + 1].split(",")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var t0 := Time.get_ticks_msec()
	for v in 4:
		_out("chip_click_%d" % v, func(): return [_chip_click(100 + v)])
	for v in 3:
		_out("chip_stack_%d" % v, func(): return [_chip_stack(200 + v)])
	_out("chip_slide", func(): return [_chip_slide(300)])
	_out("chip_collect", func(): return [_chip_collect(310)])
	for v in 3:
		_out("card_deal_%d" % v, func(): return [_card_deal(400 + v)])
	for v in 2:
		_out("card_flip_%d" % v, func(): return [_card_flip(450 + v)])
	_out("card_slide", func(): return [_card_slide(470)])
	for v in 3:
		_out("shuffle_%d" % v, func(): return [_shuffle(480 + v * 7)])
	# --- geluidslagen (branch audio-layers): fiches-foley, kaarten, beurt-cue, ambience-lagen
	for v in 3:
		_out("chip_bet_%d" % v, func(): return [_chip_bet(1100 + v)])
	for v in 2:
		_out("chip_call_%d" % v, func(): return [_chip_call(1120 + v)])
	_out("chip_push", func(): return [_chip_push(1140)])
	for v in 3:
		_out("chips_land_%d" % v, func(): return [_chips_land(1150 + v)])
	for v in 2:
		_out("chip_pile_%d" % v, func(): return [_chip_pile(1170 + v)])
	for v in 2:
		_out("card_muck_%d" % v, func(): return [_card_muck(1180 + v)])
	_out("turn_cue", func(): return [_turn_cue(1200)])
	_out("time_warn", func(): return [_time_warn(1210)])
	_out("time_tick", func(): return [_time_tick(1220)])
	_out("amb_hull", func(): return _hull(1300))
	_out("amb_rigging", func(): return _rigging(1310))
	_out("amb_lounge", func(): return _lounge(1320))
	for v in 3:
		_out("knock_%d" % v, func(): return [_knock(490 + v)])
	_out("ui_hover", func(): return [_ui_hover()])
	_out("ui_click", func(): return [_ui_click(510)])
	_out("ui_turn", func(): return [_bells([880.0, 1318.5], 0.13, 1.4, 520)])
	_out("ui_win", func(): return [_bells([698.5, 880.0, 1046.5, 1396.9], 0.085, 1.8, 530)])
	_out("allin", func(): return [_allin(540)])
	_out("amb_sea", func(): return _sea(600))
	_out("amb_wind", func(): return _wind(610))
	for v in 3:
		_out("gull_%d" % v, func(): return [_gull(700 + v)])
	for v in 3:
		_out("creak_%d" % v, func(): return [_creak(800 + v)])
	_out("lantern", func(): return [_lantern(900)])
	_out("tension_drone", func(): return _tension_drone(1400))
	_out("tension_heart", func(): return [_tension_heart(1410)])
	_out("win_glow", func(): return _win_glow(1420))
	_out("music_lounge", func(): return _music(1000))
	# PKR-geluidstabel (WP6a): eigen procedurele klanken voor peek-tik, chat-tik, emote, showdown-klap en vogels
	_out("peek_tick", func(): return [_peek_tick(1430)])
	_out("chat_tick", func(): return [_chat_tick(1440)])
	_out("emote", func(): return [_emote(1450)])
	_out("showdown", func(): return [_showdown(1460)])
	_out("amb_birds", func(): return _amb_birds(1470))
	print("klaar in %.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0))
	quit()

func _out(name: String, fn: Callable) -> void:
	if not only.is_empty() and not only.has(name):
		return
	var t := Time.get_ticks_msec()
	var chans: Array = fn.call()
	var decim := 2 if name.begins_with("amb_") or name == "lantern" else 1
	var err := Synth.write_wav(ProjectSettings.globalize_path(OUT + name + ".wav"), chans, decim)
	print("%-16s %5.2fs %s %dms err=%d" % [name, chans[0].size() / float(SR), "stereo" if chans.size() == 2 else "mono", Time.get_ticks_msec() - t, err])

# ------------------------------------------------------------------ spanning (game/tension.gd)

## Lage toon onder een spannende hand: een open kwint (A en E) met trage zweving en wat donkere lucht. Lus van 12 s:
## alle frequenties passen een heel aantal keer in de lus, dus hij sluit zonder tik.
func _tension_drone(seed_v: int) -> Array:
	var n := 12 * SR
	var out: Array = []
	for ch in 2:
		var b := Synth.buf(12.0)
		var parts := [[55.0, 0.5], [55.25 + ch * 0.08333333, 0.4], [82.5, 0.26], [82.66666667, 0.2], [110.0, 0.16], [164.91666667, 0.06], [220.08333333, 0.03]]
		for p in parts:
			var f: float = round(float(p[0]) * 12.0) / 12.0
			for i in n:
				b[i] += float(p[1]) * sin(TAU * f * i / SR + ch * 0.7) * (0.8 + 0.2 * sin(TAU * i / n + f))
		var s := Synth.new(seed_v + ch)
		var air := Synth.make_loop(Synth.filt(s.brown(13 * SR), "lp", 240.0), 1.0)
		Synth.normalize(air, -20.0)
		Synth.mix_into(b, air, 0)
		out.append(Synth.normalize(b, -9.0))
	return out

## Rustige hartslag (58 per minuut), twee doffe slagen per keer. Op kleine luidsprekers hoorbaar door wat boventoon.
func _tension_heart(seed_v: int) -> PackedFloat32Array:
	var beat := 60.0 / 58.0
	var b := Synth.buf(beat * 8.0)
	var s := Synth.new(seed_v)
	for k in 8:
		for hit in [[0.04, 1.0, 58.0], [0.33, 0.62, 70.0]]:
			var at := int((k * beat + float(hit[0])) * SR)
			var amp: float = float(hit[1]) * s.rng.randf_range(0.92, 1.06)
			for i in int(0.26 * SR):
				if at + i >= b.size():
					break
				var t := float(i) / SR
				var env := (1.0 - exp(-t / 0.006)) * exp(-t / 0.055)
				var f: float = float(hit[2]) * (1.0 + 0.5 * exp(-t / 0.02))
				b[at + i] += amp * env * (sin(TAU * f * t) + 0.32 * sin(TAU * f * 2.02 * t) + 0.12 * sin(TAU * f * 3.1 * t))
	return Synth.normalize(b, -8.0)

## De ontlading bij een grote winst: een zacht, warm akkoord dat opkomt en lang uitsterft (A-groot met none).
func _win_glow(_seed_v: int) -> Array:
	var out: Array = []
	for ch in 2:
		var b := Synth.buf(4.2)
		for p in [[110.0, 0.5], [164.81, 0.34], [220.0, 0.3], [277.18, 0.24], [329.63, 0.18], [493.88, 0.1]]:
			for k in 2:
				var f: float = float(p[0]) * (1.0 + (k * 2 - 1) * (0.0012 + ch * 0.0004))
				for i in b.size():
					var t := float(i) / SR
					b[i] += float(p[1]) * 0.5 * sin(TAU * f * t + ch) * (1.0 - exp(-t / 0.22)) * exp(-t / 1.15)
		out.append(Synth.normalize(Synth.fade(b, 0.01, 0.6), -9.0))
	return out

# ------------------------------------------------------------------ fiches

func _click_into(s: Synth, b: PackedFloat32Array, at: int, amp: float) -> void:
	# klei-fiches: korte heldere tik met een paar inharmonische modi
	var detune := s.rng.randf_range(0.93, 1.07)
	s.burst(b, at, 0.0004, amp * 0.6)
	var freqs := [2650.0, 4120.0, 5870.0, 7650.0, 1480.0]
	var decs := [0.011, 0.008, 0.006, 0.004, 0.006]
	for k in freqs.size():
		Synth.mode(b, at, freqs[k] * detune * s.rng.randf_range(0.98, 1.02), decs[k], amp * s.rng.randf_range(0.25, 0.55), s.rng.randf() * TAU)

func _chip_click(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(0.16)
	_click_into(s, b, 0, 1.0)
	if s.rng.randf() < 0.7:
		_click_into(s, b, int(s.rng.randf_range(0.012, 0.03) * SR), 0.45)
	Synth.filt(b, "hp", 700.0)
	return Synth.normalize(b, -1.0)

func _felt_thud(s: Synth, b: PackedFloat32Array, at: int, amp: float) -> void:
	var t := s.white(int(0.05 * SR))
	Synth.filt(t, "lp", 380.0, 0.9)
	Synth.env_ad(t, 0.002, 0.012)
	Synth.mix_into(b, t, at, amp * 3.0)

func _chip_stack(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(0.42)
	_felt_thud(s, b, 0, 0.5)
	var at := int(0.004 * SR)
	var n := s.rng.randi_range(3, 6)
	var amp := 1.0
	for k in n:
		_click_into(s, b, at, amp)
		at += int(s.rng.randf_range(0.018, 0.05) * SR)
		amp *= s.rng.randf_range(0.6, 0.85)
	Synth.filt(b, "hp", 120.0)
	return Synth.normalize(Synth.fade(b, 0.0, 0.05), -1.0)

func _chip_slide(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(0.7)
	var scrape := s.pink(int(0.55 * SR))
	Synth.filt(scrape, "bp", 900.0, 0.6)
	Synth.filt(scrape, "lp", 2600.0)
	Synth.env_hump(scrape, 1.3, 0.35)
	Synth.mix_into(b, scrape, 0, 1.6)
	for k in 7:
		_click_into(s, b, int(s.rng.randf_range(0.03, 0.5) * SR), s.rng.randf_range(0.08, 0.25))
	_click_into(s, b, int(0.53 * SR), 0.35)
	_click_into(s, b, int(0.56 * SR), 0.2)
	return Synth.normalize(Synth.fade(b, 0.005, 0.08), -1.0)

func _chip_collect(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(1.1)
	var scrape := s.pink(int(0.8 * SR))
	Synth.filt(scrape, "bp", 800.0, 0.6)
	Synth.env_hump(scrape, 1.2, 0.3)
	Synth.mix_into(b, scrape, 0, 1.2)
	var at := int(0.05 * SR)
	while at < int(0.95 * SR):
		_click_into(s, b, at, s.rng.randf_range(0.12, 0.4) * (1.0 - float(at) / SR))
		at += int(s.rng.randf_range(0.015, 0.07) * SR)
	return Synth.normalize(Synth.fade(b, 0.005, 0.1), -1.0)

# ------------------------------------------------------------------ kaarten

func _card_deal(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(0.3)
	var fly := 0.1 + s.rng.randf_range(-0.015, 0.02)
	var sw := s.white(int(fly * SR))
	var f0 := s.rng.randf_range(5200.0, 6800.0)
	Synth.filt_sweep(sw, "bp", func(t): return lerpf(f0, 2400.0, t / fly), 1.1)
	Synth.env_hump(sw, 1.6, 0.25)
	Synth.mix_into(b, sw, 0, 1.0)
	# landen op het vilt: een zachte klap
	var land := int(fly * SR)
	var slap := s.white(int(0.04 * SR))
	Synth.filt(slap, "lp", 1700.0)
	Synth.env_ad(slap, 0.0005, 0.006)
	Synth.mix_into(b, slap, land, 0.9)
	Synth.mode(b, land, 420.0, 0.012, 0.12)
	return Synth.normalize(Synth.fade(b, 0.001, 0.04), -1.0)

func _card_flip(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(0.22)
	var sw := s.white(int(0.08 * SR))
	Synth.filt(sw, "bp", 3800.0, 0.9)
	Synth.env_hump(sw, 2.0, 0.7)
	Synth.mix_into(b, sw, 0, 0.5)
	var at := int(0.075 * SR)
	s.burst(b, at, 0.0012, 0.9)
	Synth.mode(b, at, 1850.0 * s.rng.randf_range(0.95, 1.05), 0.007, 0.35)
	Synth.mode(b, at, 640.0, 0.01, 0.15)
	Synth.filt(b, "hp", 250.0)
	return Synth.normalize(Synth.fade(b, 0.001, 0.04), -1.0)

func _card_slide(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := s.pink(int(0.32 * SR))
	Synth.filt(b, "bp", 1700.0, 0.7)
	Synth.env_hump(b, 1.4, 0.3)
	return Synth.normalize(Synth.fade(b, 0.002, 0.03), -1.0)

func _shuffle(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(1.7)
	# riffle: ~50 kaarten die snel na elkaar langs de duim knippen
	var t := 0.05
	var k := 0
	while t < 0.95:
		var x := (t - 0.05) / 0.9
		var at := int(t * SR)
		s.burst(b, at, 0.0007, 0.5 + 0.3 * sin(x * PI))
		Synth.mode(b, at, 3300.0 * s.rng.randf_range(0.9, 1.1), 0.0025, 0.25)
		t += lerpf(0.026, 0.013, sin(x * PI)) * s.rng.randf_range(0.8, 1.2)
		k += 1
	var rust := s.white(int(0.95 * SR))
	Synth.filt(rust, "bp", 4200.0, 0.8)
	Synth.env_hump(rust, 1.0, 0.5)
	Synth.mix_into(b, rust, int(0.04 * SR), 0.12)
	# brug: de kaarten vallen in elkaar
	var br := s.white(int(0.45 * SR))
	Synth.filt_sweep(br, "bp", func(tt): return lerpf(5000.0, 2000.0, tt / 0.45), 0.9)
	Synth.env_hump(br, 1.4, 0.2)
	Synth.mix_into(b, br, int(1.05 * SR), 0.5)
	var tap := int(1.52 * SR)
	_felt_thud(s, b, tap, 0.6)
	Synth.filt(b, "hp", 200.0)
	return Synth.normalize(Synth.fade(b, 0.002, 0.05), -1.0)

## Knokkel op de houten tafelrand (check: twee keer afspelen).
func _knock(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(0.25)
	var tune := s.rng.randf_range(0.93, 1.07)
	for k in 1:
		var at := 0
		var a := 1.0
		var th := s.white(int(0.03 * SR))
		Synth.filt(th, "lp", 900.0)
		Synth.env_ad(th, 0.0005, 0.004)
		Synth.mix_into(b, th, at, a * 0.8)
		Synth.mode(b, at, 175.0 * tune, 0.03, a * 0.8)
		Synth.mode(b, at, 410.0 * tune, 0.022, a * 0.5)
		Synth.mode(b, at, 730.0 * tune, 0.012, a * 0.3)
		Synth.mode(b, at, 1260.0 * tune, 0.006, a * 0.15)
	return Synth.normalize(Synth.fade(b, 0.0, 0.05), -1.0)

# ------------------------------------------------------------------ interface

func _ui_hover() -> PackedFloat32Array:
	var b := Synth.buf(0.12)
	Synth.mode(b, 0, 3150.0, 0.014, 0.6)
	Synth.mode(b, 0, 4730.0, 0.007, 0.2)
	Synth.mode(b, 0, 1580.0, 0.02, 0.15)
	return Synth.normalize(Synth.fade(b, 0.0015, 0.03), -1.0)

func _ui_click(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(0.18)
	s.burst(b, 0, 0.0006, 0.4)
	Synth.mode(b, 0, 1240.0, 0.022, 0.7)
	Synth.mode(b, 0, 2110.0, 0.013, 0.35)
	Synth.mode(b, 0, 430.0, 0.03, 0.45)
	Synth.filt(b, "hp", 150.0)
	return Synth.normalize(Synth.fade(b, 0.0, 0.04), -1.0)

## Zachte glazen klokjes (FM), noten na elkaar.
func _bells(freqs: Array, gap: float, decay: float, seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var total := gap * freqs.size() + decay * 2.6
	var b := Synth.buf(total)
	for k in freqs.size():
		var f: float = freqs[k]
		var at := int(k * gap * SR)
		var n := b.size() - at
		var w := TAU * f / SR
		for i in n:
			var t := float(i) / SR
			var idx := 1.4 * exp(-t / 0.25) + 0.15
			var env := minf(1.0, t / 0.002) * exp(-t / decay)
			var v := sin(w * i + idx * sin(w * 3.5 * i)) * env
			v += sin(w * 2.0 * i) * env * 0.08 * exp(-t / 0.3)
			b[at + i] += v * (0.8 - 0.08 * k)
	var wet := Synth.reverb(b.duplicate(), 0.8, 0.4)
	for i in b.size():
		b[i] = b[i] * 0.8 + wet[i] * 0.6
	Synth.filt(b, "lp", 7000.0)
	return Synth.normalize(Synth.fade(b, 0.0, 0.4), -1.0)

func _allin(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(1.6)
	var ph := 0.0
	for i in b.size():
		var t := float(i) / SR
		var f := lerpf(62.0, 44.0, minf(1.0, t / 0.8))
		ph += TAU * f / SR
		b[i] = sin(ph) * minf(1.0, t / 0.012) * exp(-t / 0.45)
	var n := s.white(int(0.4 * SR))
	Synth.filt(n, "lp", 160.0)
	Synth.env_ad(n, 0.004, 0.08)
	Synth.mix_into(b, n, 0, 2.5)
	# glinstering erboven
	var sh := Synth.buf(1.6)
	for f in [1568.0, 2093.0, 2637.0]:
		Synth.mode(sh, int(0.05 * SR), f, 0.35, 0.08)
	var wet := Synth.reverb(sh, 0.85, 0.3)
	Synth.mix_into(b, wet, 0, 1.0)
	return Synth.normalize(Synth.fade(b, 0.0, 0.3), -1.0)

# ------------------------------------------------------------------ omgeving (loops)

func _swell(t: float, ph: float) -> float:
	var v := sin(TAU * t / 7.3 + ph) * 0.5 + sin(TAU * t / 11.1 + ph * 1.7) * 0.3 + sin(TAU * t / 4.9 + ph * 0.6) * 0.2
	return 0.5 + 0.5 * v

func _sea_channel(s: Synth, secs: float, ph: float) -> PackedFloat32Array:
	var n := int(secs * SR)
	var deep := s.brown(n)
	Synth.filt(deep, "lp", 420.0)
	var wash := s.pink(n)
	Synth.filt(wash, "hp", 700.0)
	Synth.filt(wash, "lp", 5200.0)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / SR
		var sw := _swell(t, ph)
		var foam := pow(maxf(0.0, _swell(t - 0.9, ph) - 0.35) / 0.65, 1.6)
		out[i] = deep[i] * (0.35 + 0.65 * sw) * 2.2 + wash[i] * (0.05 + 0.5 * foam)
	# klotsen tegen de romp: korte, lage golfslagen
	var t2 := 0.5
	while t2 < secs - 0.5:
		var slap := s.white(int(0.35 * SR))
		Synth.filt(slap, "lp", s.rng.randf_range(450.0, 800.0))
		Synth.env_hump(slap, 1.5, 0.2)
		Synth.mix_into(out, slap, int(t2 * SR), s.rng.randf_range(0.25, 0.6))
		t2 += s.rng.randf_range(1.1, 3.2)
	return out

func _sea(seed_v: int) -> Array:
	var secs := 48.0
	var l := _sea_channel(Synth.new(seed_v), secs + 4.0, 0.0)
	var r := _sea_channel(Synth.new(seed_v + 1), secs + 4.0, 0.9)
	l = Synth.make_loop(l, 4.0)
	r = Synth.make_loop(r, 4.0)
	return _norm_pair(l, r, -3.0)

func _wind(seed_v: int) -> Array:
	var secs := 40.0
	var chans: Array = []
	for c in 2:
		var s := Synth.new(seed_v + c)
		var b := s.pink(int((secs + 4.0) * SR))
		var p := c * 1.3
		Synth.filt_sweep(b, "bp", func(t): return 520.0 + 260.0 * sin(TAU * t / 13.0 + p) + 120.0 * sin(TAU * t / 5.3 + p * 2.0), 0.9)
		for i in b.size():
			var t := float(i) / SR
			var g := 0.55 + 0.3 * sin(TAU * t / 9.7 + p) + 0.15 * sin(TAU * t / 3.1 + p * 3.0)
			b[i] *= g * g
		chans.append(Synth.make_loop(b, 4.0))
	return _norm_pair(chans[0], chans[1], -3.0)

func _norm_pair(l: PackedFloat32Array, r: PackedFloat32Array, peak_db: float) -> Array:
	var m := 0.0
	for v in l:
		m = maxf(m, absf(v))
	for v in r:
		m = maxf(m, absf(v))
	var g := db_to_linear(peak_db) / maxf(m, 0.0001)
	return [Synth.scale(l, g), Synth.scale(r, g)]

## Verre meeuw: 2 tot 4 roepjes ("kjauw") met een dalende toon, gedempt en met galm (ver weg).
func _gull(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(2.8)
	var calls := s.rng.randi_range(2, 4)
	var at := 0.05
	var base := s.rng.randf_range(0.9, 1.1)
	for k in calls:
		var dur := s.rng.randf_range(0.22, 0.34)
		var n := int(dur * SR)
		var ph := 0.0
		var start := int(at * SR)
		for i in n:
			var x := float(i) / n
			var f := (1350.0 + 650.0 * sin(minf(x / 0.25, 1.0) * PI * 0.5) - 900.0 * maxf(0.0, x - 0.25)) * base * (1.0 - 0.05 * k)
			f *= 1.0 + 0.012 * sin(TAU * 38.0 * i / SR)
			ph += TAU * f / SR
			var v := sin(ph) + 0.55 * sin(2.0 * ph + 0.3) + 0.3 * sin(3.0 * ph) + 0.12 * sin(4.0 * ph)
			var env := pow(sin(PI * minf(x / 0.15, 1.0) * 0.5), 2.0) * pow(1.0 - x, 0.8)
			if start + i < b.size():
				b[start + i] += v * env * (1.0 - 0.15 * k)
		at += dur + s.rng.randf_range(0.12, 0.3)
	Synth.filt(b, "bp", 2100.0, 0.7)
	Synth.onepole(b, 2600.0)
	var wet := Synth.reverb(b.duplicate(), 0.84, 0.45)
	for i in b.size():
		b[i] = b[i] * 0.55 + wet[i] * 0.9
	return Synth.normalize(Synth.fade(b, 0.0, 0.5), -1.0)

## Kraken van hout: stick-slip-impulsen door een paar houtresonanties.
func _creak(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var dur := s.rng.randf_range(0.7, 1.2)
	var b := Synth.buf(dur + 0.3)
	var t := 0.0
	var f0 := s.rng.randf_range(35.0, 55.0)
	var f1 := s.rng.randf_range(80.0, 140.0)
	while t < dur:
		var x := t / dur
		var rate := lerpf(f0, f1, sin(x * PI))
		var amp := sin(x * PI) * s.rng.randf_range(0.6, 1.0)
		var i := int(t * SR)
		if i < b.size():
			b[i] += amp
			if i + 1 < b.size():
				b[i + 1] -= amp * 0.5
		t += 1.0 / rate * s.rng.randf_range(0.85, 1.15)
	var out := PackedFloat32Array()
	out.resize(b.size())
	var res := [[s.rng.randf_range(300.0, 380.0), 9.0, 1.0], [s.rng.randf_range(580.0, 700.0), 8.0, 0.7], [s.rng.randf_range(1050.0, 1300.0), 7.0, 0.4], [2300.0, 4.0, 0.15]]
	for r in res:
		var c := b.duplicate()
		Synth.filt(c, "bp", r[0], r[1])
		Synth.mix_into(out, c, 0, r[2])
	Synth.filt(out, "hp", 150.0)
	return Synth.normalize(Synth.fade(out, 0.01, 0.1), -1.0)

## Lantaarn: heel zacht knisperen en een warm, laag geruis (loop).
func _lantern(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var secs := 8.0
	var b := s.brown(int((secs + 1.0) * SR))
	Synth.filt(b, "lp", 220.0)
	Synth.scale(b, 0.5)
	var t := 0.1
	while t < secs + 0.8:
		var at := int(t * SR)
		s.burst(b, at, s.rng.randf_range(0.0003, 0.0012), s.rng.randf_range(0.05, 0.35))
		t += -log(maxf(s.rng.randf(), 0.001)) / 5.0
	Synth.filt(b, "hp", 60.0)
	return Synth.normalize(Synth.make_loop(b, 1.0), -1.0)

# ------------------------------------------------------------------ geluidslagen (audio-layers)

## Inzet: twee tot vier fiches die zacht op de stapel schuiven (lichter dan chip_stack).
func _chip_bet(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(0.4)
	var sl := s.pink(int(0.1 * SR))
	Synth.filt(sl, "bp", 1100.0, 0.7)
	Synth.env_hump(sl, 1.4, 0.4)
	Synth.mix_into(b, sl, 0, 0.5)
	var at := int(0.06 * SR)
	var amp := 1.0
	for k in s.rng.randi_range(2, 4):
		_click_into(s, b, at, amp)
		at += int(s.rng.randf_range(0.03, 0.07) * SR)
		amp *= s.rng.randf_range(0.55, 0.8)
	_felt_thud(s, b, int(0.05 * SR), 0.3)
	Synth.filt(b, "hp", 150.0)
	return Synth.normalize(Synth.fade(b, 0.0, 0.05), -1.0)

## Callen: twee korte tikken, de ene fiche valt precies op de ander (rustiger dan een inzet).
func _chip_call(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(0.3)
	_click_into(s, b, 0, 0.9)
	_click_into(s, b, int(s.rng.randf_range(0.075, 0.11) * SR), 0.7)
	_felt_thud(s, b, int(0.002 * SR), 0.25)
	Synth.filt(b, "hp", 200.0)
	return Synth.normalize(Synth.fade(b, 0.0, 0.05), -1.0)

## All-in: een hele stapel (een grote schuif) die over het vilt naar voren wordt geduwd, met een zware landing.
func _chip_push(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(1.5)
	var scrape := s.pink(int(0.9 * SR))
	Synth.filt(scrape, "bp", 750.0, 0.5)
	Synth.filt(scrape, "lp", 2400.0)
	Synth.env_hump(scrape, 1.1, 0.45)
	Synth.mix_into(b, scrape, 0, 2.0)
	var at := int(0.04 * SR)
	while at < int(0.95 * SR):
		var x := float(at) / (0.95 * SR)
		_click_into(s, b, at, s.rng.randf_range(0.1, 0.4) * (0.5 + 0.5 * sin(x * PI)))
		at += int(s.rng.randf_range(0.012, 0.045) * SR)
	# aankomst: de stapel valt tegen elkaar aan
	var land := int(0.95 * SR)
	_felt_thud(s, b, land, 0.9)
	for k in 9:
		_click_into(s, b, land + int(s.rng.randf_range(0.0, 0.3) * SR), s.rng.randf_range(0.2, 0.7) * (1.0 - k * 0.07))
	Synth.filt(b, "hp", 100.0)
	return Synth.normalize(Synth.fade(b, 0.004, 0.2), -1.0)

## Fiches die op een stapel landen (pot naar de winnaar, "chips_land").
func _chips_land(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(0.9)
	_felt_thud(s, b, 0, 0.55)
	var at := int(0.005 * SR)
	var n := s.rng.randi_range(8, 13)
	for k in n:
		_click_into(s, b, at, s.rng.randf_range(0.25, 0.8) * (1.0 - 0.6 * float(k) / n))
		at += int(s.rng.randf_range(0.02, 0.075) * SR)
	Synth.filt(b, "hp", 120.0)
	return Synth.normalize(Synth.fade(b, 0.0, 0.12), -1.0)

## Stapelen: vier tot zes fiches die vlot op elkaar gezet worden, ritmisch en zacht.
func _chip_pile(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(0.6)
	var at := 0
	var gap := s.rng.randf_range(0.07, 0.1)
	for k in s.rng.randi_range(4, 6):
		_click_into(s, b, at, 0.55 + 0.1 * k)
		at += int((gap + s.rng.randf_range(-0.012, 0.012)) * SR)
	Synth.filt(b, "hp", 300.0)
	return Synth.normalize(Synth.fade(b, 0.0, 0.08), -1.0)

## Mucken: de kaarten schuiven dichtgeklapt naar de dealer, een lichte trilling erachteraan.
func _card_muck(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := s.pink(int(0.38 * SR))
	var f0 := s.rng.randf_range(1400.0, 2000.0)
	Synth.filt_sweep(b, "bp", func(t): return lerpf(f0, f0 * 0.6, t / 0.38), 0.8)
	Synth.env_hump(b, 1.3, 0.3)
	var out := Synth.buf(0.5)
	Synth.mix_into(out, b, 0, 1.0)
	var at := int(0.3 * SR)
	for k in 3:
		s.burst(out, at + int(k * 0.018 * SR), 0.0009, 0.3 - 0.08 * k)
	Synth.filt(out, "hp", 300.0)
	return Synth.normalize(Synth.fade(out, 0.003, 0.06), -1.0)

## Jouw beurt: warme houten tik met twee zachte klokjes erbovenop; duidelijk, niet schel.
func _turn_cue(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var bell := _bells([659.3, 987.8], 0.14, 0.9, seed_v)
	var b := Synth.buf(bell.size() / float(SR) + 0.05)
	Synth.mix_into(b, bell, int(0.03 * SR), 0.9)
	var th := s.white(int(0.04 * SR))
	Synth.filt(th, "lp", 700.0)
	Synth.env_ad(th, 0.001, 0.01)
	Synth.mix_into(b, th, 0, 1.2)
	Synth.mode(b, 0, 196.0, 0.06, 0.8)
	Synth.mode(b, 0, 392.0, 0.04, 0.35)
	return Synth.normalize(Synth.fade(b, 0.0, 0.3), -1.0)

## Tijd bijna op: twee lage, zachte houten tikken (geen alarm).
func _time_warn(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(0.75)
	for k in 2:
		var at := int(k * 0.22 * SR)
		var th := s.white(int(0.03 * SR))
		Synth.filt(th, "lp", 800.0)
		Synth.env_ad(th, 0.0008, 0.006)
		Synth.mix_into(b, th, at, 1.0)
		Synth.mode(b, at, 330.0, 0.045, 0.7)
		Synth.mode(b, at, 495.0, 0.03, 0.3)
		Synth.mode(b, at, 880.0, 0.02, 0.1)
	var wet := Synth.reverb(b.duplicate(), 0.6, 0.5)
	Synth.mix_into(b, wet, 0, 0.35)
	return Synth.normalize(Synth.fade(b, 0.0, 0.2), -1.0)

func _time_tick(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(0.18)
	Synth.mode(b, 0, 440.0, 0.03, 0.6)
	Synth.mode(b, 0, 1100.0, 0.012, 0.2)
	s.burst(b, 0, 0.0006, 0.25)
	Synth.filt(b, "hp", 200.0)
	return Synth.normalize(Synth.fade(b, 0.0, 0.05), -1.0)

## Golven die tegen de romp kabbelen: holle, lage klotsen met borrelend water ertussen (loop).
func _hull_channel(s: Synth, secs: float) -> PackedFloat32Array:
	var n := int(secs * SR)
	var out := Synth.buf(secs)
	var body := s.brown(n)
	Synth.filt(body, "lp", 260.0)
	for i in n:
		out[i] = body[i] * (0.5 + 0.5 * _swell(float(i) / SR, 1.3)) * 1.4
	var t := 0.4
	while t < secs - 1.0:
		var f := s.rng.randf_range(85.0, 170.0)
		var amp := s.rng.randf_range(0.35, 1.0)
		var slap := s.white(int(0.5 * SR))
		Synth.filt(slap, "bp", s.rng.randf_range(300.0, 700.0), 1.2)
		Synth.env_hump(slap, 1.8, 0.12)
		Synth.mix_into(out, slap, int(t * SR), amp * 0.55)
		Synth.mode(out, int(t * SR), f, s.rng.randf_range(0.09, 0.2), amp * 0.9)
		# borrelend water erachteraan
		var g := s.white(int(0.6 * SR))
		Synth.filt_sweep(g, "bp", func(tt): return 500.0 + 1200.0 * tt * tt + 150.0 * sin(tt * 40.0), 2.0)
		Synth.env_hump(g, 1.5, 0.25)
		Synth.mix_into(out, g, int((t + 0.08) * SR), amp * 0.2)
		t += s.rng.randf_range(1.6, 4.2)
	return out

func _hull(seed_v: int) -> Array:
	var secs := 36.0
	var l := Synth.make_loop(_hull_channel(Synth.new(seed_v), secs + 4.0), 4.0)
	var r := Synth.make_loop(_hull_channel(Synth.new(seed_v + 1), secs + 4.0), 4.0)
	return _norm_pair(l, r, -3.0)

## Tuigage: af en toe een tikje van een val tegen de mast, zacht touwkraken en een heel lichte ruis (loop).
func _rigging_channel(s: Synth, secs: float) -> PackedFloat32Array:
	var n := int(secs * SR)
	var out := Synth.buf(secs)
	var hiss := s.pink(n)
	Synth.filt(hiss, "bp", 2400.0, 0.6)
	for i in n:
		out[i] = hiss[i] * (0.03 + 0.05 * _swell(float(i) / SR, 2.1))
	var t := s.rng.randf_range(0.5, 2.0)
	while t < secs - 1.5:
		var base := s.rng.randf_range(0.8, 1.25)
		var at := t
		for k in s.rng.randi_range(1, 3):
			var ai := int(at * SR)
			var amp := s.rng.randf_range(0.4, 1.0) * (1.0 - 0.25 * k)
			s.burst(out, ai, 0.0004, amp * 0.3)
			Synth.mode(out, ai, 2900.0 * base, 0.05, amp * 0.5)
			Synth.mode(out, ai, 4450.0 * base, 0.035, amp * 0.3)
			Synth.mode(out, ai, 1450.0 * base, 0.07, amp * 0.25)
			at += s.rng.randf_range(0.13, 0.4)
		t += s.rng.randf_range(2.5, 6.0)
	# een enkel zacht touwkrakend geluid
	var ct := s.rng.randf_range(6.0, 12.0)
	while ct < secs - 3.0:
		var cr := _creak(s.rng.randi())
		Synth.scale(cr, 0.35)
		Synth.filt(cr, "lp", 1800.0)
		Synth.mix_into(out, cr, int(ct * SR), 1.0)
		ct += s.rng.randf_range(12.0, 22.0)
	return out

func _rigging(seed_v: int) -> Array:
	var secs := 40.0
	var l := Synth.make_loop(_rigging_channel(Synth.new(seed_v), secs + 4.0), 4.0)
	var r := Synth.make_loop(_rigging_channel(Synth.new(seed_v + 1), secs + 4.0), 4.0)
	return _norm_pair(l, r, -3.0)

## Lounge: gedempt gemurmel van gesprekken in de verte, een laag kamertoontje en af en toe glas (loop).
func _lounge_channel(s: Synth, secs: float) -> PackedFloat32Array:
	var n := int(secs * SR)
	var out := Synth.buf(secs)
	for v in 4:
		# elke "stem" is ruis door twee formanten, in lettergreepritme aan en uit
		var src := s.pink(n)
		var a := src.duplicate()
		Synth.filt(a, "bp", s.rng.randf_range(450.0, 750.0), 2.0)
		var b2 := src.duplicate()
		Synth.filt(b2, "bp", s.rng.randf_range(1300.0, 2100.0), 2.5)
		var gate := s.brown(n)
		Synth.filt(gate, "lp", 3.0, 0.7)
		var gm := 0.0001
		for i in n:
			gm = maxf(gm, absf(gate[i]))
		var per := s.rng.randf_range(0.0, 6.0)
		for i in n:
			var g := clampf(gate[i] / gm * 1.6 + 0.3, 0.0, 1.0)
			var syl := 0.5 + 0.5 * sin(TAU * (3.2 + v * 0.4) * i / SR + per)
			out[i] += (a[i] + b2[i] * 0.5) * g * g * (0.25 + 0.75 * syl)
	var hum := s.brown(n)
	Synth.filt(hum, "lp", 140.0)
	for i in n:
		out[i] += hum[i] * 0.9
	Synth.filt(out, "lp", 3200.0)
	# glas dat aanstoot, ver weg
	var t := s.rng.randf_range(2.0, 6.0)
	while t < secs - 2.0:
		var ai := int(t * SR)
		var f := s.rng.randf_range(2300.0, 3600.0)
		Synth.mode(out, ai, f, 0.35, 0.07)
		Synth.mode(out, ai, f * 2.76, 0.18, 0.03)
		t += s.rng.randf_range(7.0, 16.0)
	return out

func _lounge(seed_v: int) -> Array:
	var secs := 36.0
	var l := Synth.make_loop(_lounge_channel(Synth.new(seed_v), secs + 4.0), 4.0)
	var r := Synth.make_loop(_lounge_channel(Synth.new(seed_v + 1), secs + 4.0), 4.0)
	return _norm_pair(l, r, -3.0)

# ------------------------------------------------------------------ muziek

const BPM := 72.0
const CHORDS := [
	# [bas (midi), voicing (midi)] per maat; twee akkoorden in een maat als array van twee
	[41, [57, 60, 64, 67]], [41, [57, 60, 64, 69]], [38, [53, 57, 60, 64]], [38, [53, 57, 60, 65]],
	[43, [58, 62, 65, 69]], [36, [58, 62, 64, 69]], [41, [57, 60, 64, 67]], [38, [54, 57, 60, 64]],
	[43, [58, 62, 65, 69]], [36, [58, 62, 64, 69]], [45, [55, 60, 64, 67]], [38, [54, 57, 60, 64]],
	[46, [57, 60, 62, 65]], [39, [55, 58, 61, 65]], [43, [58, 62, 65, 69]], [36, [58, 62, 64, 69]],
]

static func _hz(m: float) -> float:
	return 440.0 * pow(2.0, (m - 69.0) / 12.0)

## Elektrische piano (FM, Rhodes-achtig) in `b` vanaf sample `at`.
func _ep_note(b: PackedFloat32Array, at: int, midi: float, vel: float, dur: float) -> void:
	var f := _hz(midi)
	var w := TAU * f / SR
	var decay := lerpf(2.6, 1.3, clampf((midi - 48.0) / 30.0, 0.0, 1.0))
	var n := mini(b.size() - at, int((dur + 0.25) * SR))
	var nrel := int(dur * SR)
	for i in n:
		var t := float(i) / SR
		var idx := (0.9 * vel + 0.25) * exp(-t / 0.3) + 0.18
		var env := minf(1.0, t / 0.003) * exp(-t / decay)
		if i > nrel:
			env *= exp(-float(i - nrel) / (0.07 * SR))
		var v := sin(w * i + idx * sin(w * i))
		v += sin(w * 14.0 * i) * 0.05 * vel * exp(-t / 0.025)
		b[at + i] += v * env * vel

func _bass_note(b: PackedFloat32Array, at: int, midi: float, vel: float, dur: float) -> void:
	var f := _hz(midi)
	var w := TAU * f / SR
	var n := mini(b.size() - at, int((dur + 0.15) * SR))
	var nrel := int(dur * SR)
	for i in n:
		var t := float(i) / SR
		var env := minf(1.0, t / 0.006) * exp(-t / 1.1)
		if i > nrel:
			env *= exp(-float(i - nrel) / (0.05 * SR))
		var v := sin(w * i) + 0.42 * sin(2.0 * w * i) * exp(-t / 0.5) + 0.16 * sin(3.0 * w * i) * exp(-t / 0.25) + 0.06 * sin(4.0 * w * i) * exp(-t / 0.12)
		b[at + i] += v * env * vel

func _music(seed_v: int) -> Array:
	var s := Synth.new(seed_v)
	var beat := 60.0 / BPM
	var bars := CHORDS.size()
	var loop_secs := bars * 4.0 * beat
	var tail := 4.0
	var n := int((loop_secs + tail) * SR)
	var ep := PackedFloat32Array(); ep.resize(n)
	var bass := PackedFloat32Array(); bass.resize(n)
	var brush := PackedFloat32Array(); brush.resize(n)
	var pad := PackedFloat32Array(); pad.resize(n)
	var swing := beat * 0.66     # "en" van de tel, geswingd
	for bar in bars:
		var bt := bar * 4.0 * beat
		var root: int = CHORDS[bar][0]
		var voicing: Array = CHORDS[bar][1]
		var next_root: int = CHORDS[(bar + 1) % bars][0]
		# comping: rustig, met wat variatie in ritme en aanslag
		var pattern := bar % 4
		var hits: Array = []
		match pattern:
			0: hits = [[0.0, 1.6, 0.62], [2.0 + 0.66, 1.2, 0.45]]
			1: hits = [[0.66, 2.2, 0.55], [3.0, 0.9, 0.4]]
			2: hits = [[0.0, 3.4, 0.6]]
			3: hits = [[0.0, 1.4, 0.55], [1.66, 1.0, 0.42], [3.0, 0.9, 0.38]]
		for h in hits:
			var start: float = bt + h[0] * beat + s.rng.randf_range(-0.01, 0.015)
			for k in voicing.size():
				var strum := k * s.rng.randf_range(0.006, 0.014)
				_ep_note(ep, int((start + strum) * SR), voicing[k], h[2] * s.rng.randf_range(0.85, 1.05), h[1] * beat)
		# kleine melodische frase op het eind van elke 4 maten
		if bar % 4 == 3:
			var top: int = voicing[voicing.size() - 1]
			var line := [top + 3, top + 5, top + 2] if bar % 8 == 3 else [top + 7, top + 5, top + 3, top]
			for k in line.size():
				_ep_note(ep, int((bt + (2.0 + k * 0.66) * beat) * SR), line[k], 0.42, 0.6 * beat)
		# bas: tweevoelig (1 en 3), soms een naderingstoon op 4
		_bass_note(bass, int(bt * SR), root, 0.9, 1.9 * beat)
		if s.rng.randf() < 0.5:
			_bass_note(bass, int((bt + 2.0 * beat) * SR), root + 7 if root + 7 <= 50 else root - 5, 0.75, 0.95 * beat)
			_bass_note(bass, int((bt + 3.0 * beat) * SR), next_root + (1 if s.rng.randf() < 0.5 else -1), 0.65, 0.9 * beat)
		else:
			_bass_note(bass, int((bt + 2.0 * beat) * SR), root + 7 if root + 7 <= 50 else root - 5, 0.75, 1.9 * beat)
		# pad: zachte strijkers-achtige laag (twee iets ontstemde zaagtanden per noot)
		for m in voicing:
			var f := _hz(m - 12.0 if m > 62 else m)
			var a0 := int(bt * SR)
			var plen := int(4.0 * beat * SR)
			var p1 := s.rng.randf()
			var p2 := s.rng.randf()
			for i in plen + int(0.6 * SR):
				if a0 + i >= n:
					break
				var t := float(i) / SR
				var env := minf(1.0, t / 1.2) * (1.0 if i < plen else exp(-float(i - plen) / (0.25 * SR)))
				p1 = fmod(p1 + f * 1.003 / SR, 1.0)
				p2 = fmod(p2 + f * 0.997 / SR, 1.0)
				pad[a0 + i] += (p1 + p2 - 1.0) * env * 0.5
		# brushes: veeg op 2 en 4, zachte tik op 1 en 3, met swing-achtig "en"
		for k in 4:
			var tb := bt + k * beat
			var len2 := 0.22 if k % 2 == 1 else 0.08
			var sw := s.pink(int(len2 * SR))
			Synth.filt(sw, "bp", 4200.0 if k % 2 == 1 else 3000.0, 0.6)
			Synth.env_hump(sw, 1.2, 0.3 if k % 2 == 1 else 0.1)
			Synth.mix_into(brush, sw, int(tb * SR), 0.5 if k % 2 == 1 else 0.25)
			var sw2 := s.pink(int(0.06 * SR))
			Synth.filt(sw2, "bp", 5000.0, 0.7)
			Synth.env_hump(sw2, 1.0, 0.2)
			Synth.mix_into(brush, sw2, int((tb + swing) * SR), 0.18)
	Synth.filt(pad, "lp", 850.0)
	Synth.filt(pad, "lp", 1100.0)
	Synth.filt(bass, "lp", 900.0)
	Synth.filt(brush, "hp", 1500.0)
	# mix naar stereo, met een lichte tremolo-pan op de piano en galm
	var L := PackedFloat32Array(); L.resize(n)
	var R := PackedFloat32Array(); R.resize(n)
	for i in n:
		var t := float(i) / SR
		var pan := 0.5 + 0.12 * sin(TAU * 3.2 * t)
		var e := tanh(ep[i] * 0.9) * 0.55
		L[i] = e * (1.0 - pan) * 1.4 + bass[i] * 0.32 + brush[i] * 0.07 + pad[i] * 0.05
		R[i] = e * pan * 1.4 + bass[i] * 0.32 + brush[i] * 0.09 + pad[i] * 0.05
	var send_l := PackedFloat32Array(); send_l.resize(n)
	var send_r := PackedFloat32Array(); send_r.resize(n)
	for i in n:
		send_l[i] = L[i] - bass[i] * 0.27
		send_r[i] = R[i] - bass[i] * 0.27
	var wl := Synth.reverb(send_l, 0.84, 0.35, 0)
	var wr := Synth.reverb(send_r, 0.84, 0.35, 23)
	for i in n:
		L[i] += wl[i] * 0.55
		R[i] += wr[i] * 0.55
	Synth.filt(L, "lp", 9000.0)
	Synth.filt(R, "lp", 9000.0)
	# naadloze loop: alles wat na het einde doorklinkt, telt mee aan het begin
	var nl := int(loop_secs * SR)
	var outl := L.slice(0, nl)
	var outr := R.slice(0, nl)
	for i in n - nl:
		outl[i] += L[nl + i]
		outr[i] += R[nl + i]
	return _norm_pair(outl, outr, -4.0)

# ------------------------------------------------------------------ PKR-geluidstabel (WP6a, eigen synthese)

## Zachte tik als een kaarthoek wordt opgetild (peek). Kort, hoog, zacht.
func _peek_tick(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(0.12)
	var sw := s.white(int(0.035 * SR))
	Synth.filt(sw, "bp", 4200.0, 1.0)
	Synth.env_hump(sw, 1.8, 0.25)
	Synth.mix_into(b, sw, 0, 0.55)
	Synth.mode(b, 0, 2350.0 * s.rng.randf_range(0.96, 1.04), 0.008, 0.25)
	Synth.mode(b, int(0.012 * SR), 900.0, 0.01, 0.12)
	Synth.filt(b, "hp", 300.0)
	return Synth.normalize(Synth.fade(b, 0.001, 0.03), -1.0)

## Korte soft-pop voor een chatregel.
func _chat_tick(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(0.08)
	var f := 1320.0 * s.rng.randf_range(0.97, 1.03)
	Synth.mode(b, 0, f, 0.018, 0.55)
	Synth.mode(b, 0, f * 2.01, 0.012, 0.18)
	s.burst(b, 0, 0.0008, 0.12)
	Synth.filt(b, "hp", 400.0)
	return Synth.normalize(Synth.fade(b, 0.001, 0.025), -1.0)

## Twee zachte belletjes voor een emote (niet overheersend; onder de stem).
func _emote(seed_v: int) -> PackedFloat32Array:
	var b := Synth.buf(0.34)
	Synth.mode(b, 0, 880.0, 0.07, 0.5)
	Synth.mode(b, 0, 1760.0, 0.035, 0.12)
	Synth.mode(b, int(0.09 * SR), 1174.66, 0.09, 0.42)
	Synth.mode(b, int(0.09 * SR), 2349.32, 0.04, 0.09)
	Synth.filt(b, "lp", 5200.0)
	return Synth.normalize(Synth.fade(b, 0.003, 0.08), -1.0)

## Showdown-klap: twee doffe tikken op het vilt met een korte kaartruis eronder.
func _showdown(seed_v: int) -> PackedFloat32Array:
	var s := Synth.new(seed_v)
	var b := Synth.buf(0.38)
	for hit in [[0.0, 1.0], [0.115, 0.78]]:
		var at := int(float(hit[0]) * SR)
		var th := s.white(int(0.06 * SR))
		Synth.filt(th, "lp", 320.0, 0.9)
		Synth.env_ad(th, 0.001, 0.02)
		Synth.mix_into(b, th, at, float(hit[1]) * 2.6)
		Synth.mode(b, at, 180.0, 0.03, float(hit[1]) * 0.5)
		Synth.mode(b, at, 760.0, 0.014, float(hit[1]) * 0.16)
		s.burst(b, at, 0.0006, float(hit[1]) * 0.35)
	var rustle := s.pink(int(0.22 * SR))
	Synth.filt(rustle, "bp", 3200.0, 0.7)
	Synth.env_hump(rustle, 1.4, 0.3)
	Synth.mix_into(b, rustle, int(0.02 * SR), 0.25)
	return Synth.normalize(Synth.fade(b, 0.001, 0.06), -1.0)

## Terrace-omgeving: vage vogelgeluiden (losse korte tjilpjes, stereo, 8 s loop). Eigen synthese, geen opnames.
func _amb_birds(seed_v: int) -> Array:
	var out: Array = []
	for ch in 2:
		var b := Synth.buf(8.0)
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_v + ch * 37
		var t := 0.25 + ch * 0.21
		while t < 7.4:
			var f0 := rng.randf_range(2400.0, 4100.0)
			var dur := rng.randf_range(0.05, 0.13)
			var amp := rng.randf_range(0.18, 0.5)
			var n_rep := rng.randi_range(1, 3)
			var gap := rng.randf_range(0.05, 0.1)
			for rep in n_rep:
				var at := int((t + rep * (dur + gap)) * SR)
				var len_i := int(dur * SR)
				for i in len_i:
					if at + i >= b.size():
						break
					var u := float(i) / float(len_i)
					var env := sin(PI * u)
					env *= env
					var f := f0 * (1.0 + 0.28 * sin(u * PI * 2.0) + 0.06 * sin(u * PI * 8.0))
					b[at + i] += amp * env * sin(TAU * f * float(i) / SR)
			t += rng.randf_range(0.55, 1.7)
		Synth.filt(b, "hp", 1600.0)
		Synth.filt(b, "lp", 7000.0)
		out.append(Synth.normalize(Synth.make_loop(b, 0.45), -6.0))
	return out
