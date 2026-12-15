extends "avatar_actor.gd"
## DealerActor: de dealer aan tafel. Een gewoon zittend personage (mocap-basis, kijken, ademen, knipperen), met rustige
## idles (geen friemel-clips die bij een speler horen, handen gevouwen voor de fichebak) en eigen gebaren die bij het
## spelverloop horen: kaarten delen ("pitchen"), bordkaarten neerleggen, inzetten bijeenvegen, de pot naar de winnaar
## schuiven, de muck rechtleggen en schudden. Alle doelen in avatar-ruimte (-Z = naar de tafel).
## Het tempo volgt de spelsnelheid (`speed`, zie TableView.spd()), zodat de hand en de kaarten gelijk lopen.

## Rustige zit-idles en alleen rondkijken: een dealer zit stil en professioneel (geen "rollhead": hoofd achterover).
const CALM_BASES := ["breathe", "neutral1", "neutral2"]
const CALM_FIDGETS := ["look"]

const THROW := 1.15          # m armbeweging per seconde worp bij het delen
const SWEEP_REACH := 0.2     # zo ver (m) van de pot gaan de handen de inzetten tegemoet

var speed := 1.0
var _free_at := 0                   # vanaf dan (ms) telt de terugweg van de handen niet meer als bezig
var deck_l := Vector3.ZERO          # waar de linkerhand het pak vasthoudt (avatar-ruimte), zie deck_point()

func setup(p_avatar: Node3D, p_seated := true, seed_value := 0) -> void:
	super(p_avatar, p_seated, seed_value)
	rest_kind = "fold"
	fold_spot = Vector2(-0.004, 0.95)  # handen gevouwen op de leren rand, voor de fichebak (niet erin)
	_rest_next = 1.0e9                # geen wissel van rusthouding: handen gevouwen voor de fichebak
	set_temperament(Temperament.CONFIDENT)
	set_base_mood(Social.FOCUSED)
	elbow_pole = Vector3(0.95, -0.15, 0.3)     # ellebogen naar buiten en hoog: over de fichebak heen
	elbow_hold = 3.0                          # en dat blijven ze op de terugweg tot de hand bijna ligt
	_back_bias = -0.1                 # rechtop, iets naar voren
	if mocap != null:
		mocap.restrict(CALM_BASES, CALM_FIDGETS)
		mocap.fidget_scale = 2.5

func _new_gesture(arms := "R") -> Tween:
	var tw := super(arms)
	tw.set_speed_scale(speed)
	guard.tempo = maxf(speed, 1.0)
	_free_at = 0
	return tw

## Bezig met een gebaar? Het spel wacht hierop (TableView.presentation_busy). De handen gaan rustig terug, maar na de
## tijd uit _ease_to_rest() hoeft het spel daar niet meer op te wachten.
func busy() -> bool:
	return _g_tween != null and _g_tween.is_valid() and _g_tween.is_running() and (_free_at == 0 or Time.get_ticks_msec() < _free_at)

func _ease_to_rest(tw: Tween, dur: float, wait: float) -> void:
	tw.tween_callback(func(): _free_at = Time.get_ticks_msec() + int(wait * 1000.0 / maxf(speed, 0.1)))
	_finish_to_rest(tw, dur)

## Waar de linkerhand het pak vasthoudt tijdens het delen: boven het vilt, net voorbij de fichebak.
func deck_point() -> Vector3:
	return Vector3(-0.08, felt_y + 0.085, -(rim_at(0.0) + 0.2))

## Kaarten delen. `aims`: [[doel in avatar-ruimte, tijdstip in s], ...] (tijden oplopend, op spelsnelheid 1).
## De linkerhand houdt het pak, de rechterhand schuift telkens de bovenste kaart eraf en "pitcht" hem met een korte
## polsbeweging naar de stoel (gebeurtenis "pitch" op het moment dat de kaart de hand verlaat).
func gesture_deal(aims: Array) -> void:
	var tw := _new_gesture("RL")
	var dk := deck_point()
	deck_l = dk
	var home := dk + Vector3(0.075, 0.012, 0.005)
	tw.tween_callback(func(): rig.set_hand_pose("L", "grip"); rig.set_hand_pose("R", "grip"); _ev("deck_up"))
	tw.tween_property(self, "hand_l", dk, 0.24)
	tw.parallel().tween_property(self, "hand_r", home, 0.24)
	tw.parallel().tween_property(self, "pron_l", 0.35, 0.24)
	tw.parallel().tween_property(self, "pron_r", 0.85, 0.24)
	tw.parallel().tween_property(self, "lean_add", 0.06, 0.24)
	var t := 0.24
	for n in aims.size():
		var a: Array = aims[n]
		var tgt: Vector3 = a[0]
		var when: float = a[1]
		var dir := Vector3(tgt.x - home.x, 0.0, tgt.z - home.z)
		dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
		# kleine, vloeiende worp: hoe sneller er gedeeld wordt, hoe meer uit de pols en hoe minder uit de arm
		var gap: float = (aims[n + 1][1] - when) if n + 1 < aims.size() else 0.4
		var out := clampf(gap * 0.5, 0.05, 0.17)
		var flick := home + dir * (out * THROW) + Vector3(0.0, -0.01, 0.0)
		var yaw := clampf(atan2(-dir.x, -dir.z) * 0.22, -0.3, 0.3)
		var back := maxf(when - 0.17 - t, 0.0)
		if back > 0.0:
			tw.tween_interval(back)
			t += back
		var d1 := maxf(when - t, 0.04)
		tw.tween_property(self, "hand_r", home, d1)
		tw.parallel().tween_property(self, "spine_yaw_add", yaw, d1)
		tw.parallel().tween_property(self, "flex_r", 0.0, d1)
		t += d1
		var look := tgt + Vector3(0.0, 0.35, 0.0)
		tw.tween_callback(func(): _ev("pitch"); _glance_local(look, 0.5))
		tw.tween_property(self, "hand_r", flick, out)
		tw.parallel().tween_property(self, "flex_r", -0.22, out * 0.6)
		t += out
	tw.tween_interval(0.05)
	tw.tween_callback(func(): _ev("deck_down"))
	_ease_to_rest(tw, 0.55, 0.52)

## Bordkaarten: eerst een kaart "branden" (dicht naar de muck), dan de kaarten één voor één op het bord leggen.
## `dests`: [[doel in avatar-ruimte, tijdstip], ...]; `muck`: plek van de muck (avatar-ruimte).
func gesture_board(dests: Array, muck: Vector3) -> void:
	var tw := _new_gesture("RL")
	var dk := deck_point()
	deck_l = dk
	var home := dk + Vector3(0.075, 0.012, 0.005)
	var m := Vector3(muck.x, felt_y + 0.02, muck.z + 0.04)
	tw.tween_callback(func(): rig.set_hand_pose("L", "grip"); rig.set_hand_pose("R", "grip"); _ev("deck_up"))
	tw.tween_property(self, "hand_l", dk, 0.2)
	tw.parallel().tween_property(self, "hand_r", home, 0.2)
	tw.parallel().tween_property(self, "pron_l", 0.35, 0.2)
	tw.parallel().tween_property(self, "lean_add", 0.07, 0.2)
	# branden: bovenste kaart dicht naar de muck
	tw.tween_callback(func(): _ev("burn"))
	tw.tween_property(self, "hand_r", home.lerp(m, 0.6), 0.16)     # de kaart glijdt het laatste stuk zelf
	tw.tween_property(self, "hand_r", home, 0.14)
	var t := 0.5
	for n in dests.size():
		var a: Array = dests[n]
		var tgt: Vector3 = a[0]
		var when: float = a[1]
		var wait := maxf(when - t, 0.0)
		if wait > 0.0:
			tw.tween_interval(wait)
			t += wait
		tw.tween_callback(func(): _ev("pitch"))
		# hand gaat mee tot halverwege het bord (de kaart glijdt verder), en terug naar het pak
		var mid := home.lerp(Vector3(tgt.x, home.y, tgt.z + 0.06), 0.45) + Vector3(0.0, 0.045, 0.0)      # op hoogte: over de pot heen
		tw.tween_property(self, "hand_r", mid, 0.16)
		tw.parallel().tween_property(self, "lean_add", 0.12, 0.16)
		if n + 1 < dests.size():
			tw.tween_property(self, "hand_r", home, 0.14)
		else:
			tw.tween_interval(0.14)              # laatste kaart: vanaf hier rustig terug, niet eerst langs het pak
		t += 0.3
	tw.tween_interval(0.1)
	tw.tween_callback(func(): _ev("deck_down"))
	_ease_to_rest(tw, 0.55, 0.6)

## Inzetten bijeenvegen: beide handen naar de inzetten (rechts wat rechts ligt, links wat links ligt), dan met
## gebogen handen naar de pot halen ("sweep_pull" als de fiches gaan schuiven).
func gesture_sweep(points: Array, pot: Vector3) -> void:
	var r := Vector3.ZERO
	var l := Vector3.ZERO
	var nr := 0
	var nl := 0
	for p in points:
		if p.x >= 0.0:
			r += p
			nr += 1
		else:
			l += p
			nl += 1
	var p0 := Vector3(pot.x, felt_y, pot.z)
	r = (r / nr) if nr > 0 else p0 + Vector3(0.14, 0, -0.08)
	l = (l / nl) if nl > 0 else p0 + Vector3(-0.14, 0, -0.08)
	# niet verder dan nodig: de fiches komen de handen tegemoet
	r = p0 + (r - p0).limit_length(SWEEP_REACH)
	l = p0 + (l - p0).limit_length(SWEEP_REACH)
	r.y = felt_y
	l.y = felt_y
	var tw := _new_gesture("RL")
	if _w_tween != null:
		_w_tween.set_speed_scale(2.4 * speed)     # arm snel overnemen: anders haalt de hand aan het eind in met een ruk
	_glance_local((r + l) * 0.5, 1.0)
	tw.tween_callback(func(): rig.set_hand_pose("R", "rake"); rig.set_hand_pose("L", "rake"))
	tw.tween_property(self, "hand_r", r + Vector3(0.02, 0.035, -0.04), 0.3)
	tw.parallel().tween_property(self, "hand_l", l + Vector3(-0.02, 0.035, -0.04), 0.3)
	tw.parallel().tween_property(self, "lean_add", 0.2, 0.3)
	tw.parallel().tween_property(self, "pron_r", 0.5, 0.3)
	tw.parallel().tween_property(self, "pron_l", 0.5, 0.3)
	tw.tween_callback(func(): rig.set_hand_pose("R", "cup"); rig.set_hand_pose("L", "cup"); _ev("sweep_pull"))
	tw.tween_property(self, "hand_r", p0 + Vector3(0.07, 0.012, 0.06), 0.42).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(self, "hand_l", p0 + Vector3(-0.07, 0.012, 0.06), 0.42)
	tw.parallel().tween_property(self, "lean_add", 0.08, 0.42)
	tw.tween_interval(0.12)
	_finish_to_rest(tw, 0.4)

## Pot naar de winnaar schuiven: handen achter de pot, dan in de richting van de winnaar duwen ("push"). De fiches
## schuiven in `dur` s over de hele afstand (WinChips._slide, zelfde verloop); de handen gaan zo ver mee als ze reiken.
func gesture_push(pot: Vector3, toward: Vector3, dur := 0.5) -> void:
	var p0 := Vector3(pot.x, felt_y, pot.z)
	var dir := Vector3(toward.x - p0.x, 0.0, toward.z - p0.z)
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	var rs := Vector3(-dir.z, 0.0, dir.x)
	if rs.x < 0.0:
		rs = -rs                       # rechterhand rechts (+x)
	var behind := p0 - dir * 0.08
	var dist := Vector2(toward.x - p0.x, toward.z - p0.z).length()
	var tw := _new_gesture("RL")
	if _w_tween != null:
		_w_tween.set_speed_scale(1.6 * speed)      # de handen zijn er als de fiches gaan schuiven
	_glance_local(p0, 0.8)
	create_tween().tween_callback(func(): _glance_local(toward + Vector3(0, 0.45, 0), 1.6)).set_delay(0.45 / maxf(speed, 0.1))
	tw.tween_callback(func(): rig.set_hand_pose("R", "cup"); rig.set_hand_pose("L", "cup"))
	tw.tween_property(self, "hand_r", behind + rs * 0.07 + Vector3(0, 0.03, 0), 0.18)
	tw.parallel().tween_property(self, "hand_l", behind - rs * 0.07 + Vector3(0, 0.03, 0), 0.18)
	tw.parallel().tween_property(self, "lean_add", 0.12, 0.18)
	tw.tween_callback(func(): _ev("push"))
	tw.tween_method(func(w: float):
		var s := push_reach(w * dist)
		hand_r = behind + rs * 0.07 + dir * s + Vector3(0, 0.012 + 0.018 * (1.0 - w), 0)
		hand_l = behind - rs * 0.07 + dir * s + Vector3(0, 0.012 + 0.018 * (1.0 - w), 0), 0.0, 1.0, dur)
	tw.parallel().tween_property(self, "lean_add", 0.24, dur)
	tw.parallel().tween_property(self, "smile_add", 0.25, dur)
	tw.tween_callback(func(): rig.set_hand_pose("R", "open"); rig.set_hand_pose("L", "open"))
	tw.tween_interval(0.25)
	_finish_to_rest(tw, 0.5)

## Hoe ver de handen meegaan als de pot `s` m geschoven is: eerst gelijk op, dan blijven ze zacht achter.
static func push_reach(s: float) -> float:
	return s if s < 0.2 else 0.2 + 0.12 * (1.0 - exp(-(s - 0.2) / 0.12))

## Gefolde kaarten rechtleggen op de muck: rechterhand er plat overheen, kort aandrukken.
func gesture_muck(muck: Vector3) -> void:
	if busy():
		return
	var m := Vector3(muck.x, felt_y, muck.z + 0.05)
	var tw := _new_gesture("R")
	tw.tween_callback(func(): rig.set_hand_pose("R", "flat"))
	tw.tween_property(self, "hand_r", m + Vector3(0.0, 0.03, 0.0), 0.45)
	tw.parallel().tween_property(self, "pron_r", 0.95, 0.45)
	tw.tween_property(self, "hand_r", m + Vector3(0.0, 0.004, -0.01), 0.16)
	tw.tween_property(self, "hand_r", m + Vector3(0.0, 0.004, 0.01), 0.12)
	tw.tween_interval(0.1)
	_ease_to_rest(tw, 0.5, 0.28)

const SHUFFLE_SECS := 0.3 + 3 * (0.16 + 0.22) + 0.6     # duur van gesture_shuffle (s), terug naar rust inbegrepen

## Schudden: beide handen bij elkaar voor het lichaam, een paar keer de helften in elkaar laten ritselen.
func gesture_shuffle() -> void:
	if busy():
		return
	var c := Vector3(0.0, felt_y + 0.03, -(rim_at(0.0) + 0.13))
	var tw := _new_gesture("RL")
	tw.tween_callback(func(): rig.set_hand_pose("R", "grip"); rig.set_hand_pose("L", "grip"); _ev("shuffle_start"))
	tw.tween_property(self, "hand_r", c + Vector3(0.07, 0.0, 0.0), 0.3)
	tw.parallel().tween_property(self, "hand_l", c + Vector3(-0.07, 0.0, 0.0), 0.3)
	tw.parallel().tween_property(self, "pron_r", 0.55, 0.3)
	tw.parallel().tween_property(self, "pron_l", 0.55, 0.3)
	tw.parallel().tween_property(self, "lean_add", 0.06, 0.3)
	for k in 3:
		tw.tween_property(self, "hand_r", c + Vector3(0.055, 0.025, 0.0), 0.16)
		tw.parallel().tween_property(self, "hand_l", c + Vector3(-0.055, 0.025, 0.0), 0.16)
		tw.parallel().tween_property(self, "flex_r", -0.35, 0.16)
		tw.parallel().tween_property(self, "flex_l", -0.35, 0.16)
		tw.tween_property(self, "hand_r", c + Vector3(0.035, 0.0, 0.0), 0.22)
		tw.parallel().tween_property(self, "hand_l", c + Vector3(-0.035, 0.0, 0.0), 0.22)
		tw.parallel().tween_property(self, "flex_r", 0.0, 0.22)
		tw.parallel().tween_property(self, "flex_l", 0.0, 0.22)
	tw.tween_callback(func(): _ev("shuffle_end"))
	_finish_to_rest(tw, 0.4)
