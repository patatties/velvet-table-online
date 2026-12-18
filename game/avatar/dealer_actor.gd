extends "avatar_actor.gd"
## DealerActor: de dealer aan tafel. Een gewoon zittend personage (mocap-basis, kijken, ademen, knipperen), met rustige
## idles (geen friemel-clips die bij een speler horen, handen gevouwen voor de fichebak) en eigen gebaren die bij het
## spelverloop horen: kaarten delen ("pitchen"), bordkaarten neerleggen, inzetten bijeenvegen, de pot naar de winnaar
## schuiven, de muck rechtleggen en schudden. Alle doelen in avatar-ruimte (-Z = naar de tafel).
## Het tempo volgt de spelsnelheid (`speed`, zie TableView.spd()), zodat de hand en de kaarten gelijk lopen.

## Rustige zit-idles en alleen rondkijken: een dealer zit stil en professioneel (geen "rollhead": hoofd achterover).
const CALM_BASES := ["breathe", "neutral1", "neutral2"]
const CALM_FIDGETS := ["look"]
const MeshKit = preload("res://game/avatar/mesh_kit.gd")

const THROW := 1.15          # m armbeweging per seconde worp bij het delen
const SWEEP_REACH := 0.2     # zo ver (m) van de pot gaan de handen de inzetten tegemoet

var speed := 1.0
var _free_at := 0                   # vanaf dan (ms) telt de terugweg van de handen niet meer als bezig
var deck_l := Vector3.ZERO          # waar de linkerhand het pak vasthoudt (avatar-ruimte), zie deck_point()

func setup(p_avatar: Node3D, p_seated := true, seed_value := 0) -> void:
	super(p_avatar, p_seated, seed_value)
	rest_kind = "fold"
	fold_spot = Vector2(-0.060, 0.95)  # handen gevouwen op de leren rand (net achter de rand, niet boven de fichebak)
	_rest_next = 1.0e9                # geen wissel van rusthouding: handen gevouwen op de rand
	set_temperament(Temperament.CONFIDENT)
	set_base_mood(Social.FOCUSED)
	elbow_pole = Vector3(0.95, -0.15, 0.3)     # ellebogen naar buiten en hoog: over de fichebak heen
	elbow_hold = 3.0                          # en dat blijven ze op de terugweg tot de hand bijna ligt
	_back_bias = 0.20                 # rechtop en alert: minder voorover dan een speler
	if mocap != null:
		mocap.restrict(CALM_BASES, CALM_FIDGETS)
		mocap.fidget_scale = 2.5
	_make_bowtie()
	_place_bowtie()
	# review 19-12: R2-059 nape-lokken eruit; de tubes stonden in de verkeerde ruimte (zwarte lattice/pluim op de kruin).

## Extra kinlift: de mocap-basishouding (iemand die aan tafel zit) kijkt met het hoofd omlaag naar de tafel; een
## dealer houdt zijn kin hoger en kijkt de spelers aan. De lift komt bovenop het hoofddraaien van de blik.
## Review VT-065: niet te ver omhoog (de kin wees te fors schuin omhoog); de ogen en het hoofd doen de rest.
const HEAD_LIFT := 0.055
const NECK_LIFT := 0.005

## Vlinderdas: klein zwart satijnen strikje op de kraag. Hangt aan de nekpunt (volgt de romp als de dealer beweegt),
## zodat hij niet in de textuur verstopt zit achter de hals van het hoofd.
var _bowtie: Node3D

## Rusthouding: de handen gevouwen op de leren rand. De bovenste (rechter)hand ligt ontspannen over de linker, met
## de vingers netjes bij elkaar (het standaard cup-handgebaar krult en spreidt ze te veel boven de fichebak).
func _rest_target(side: String) -> Array:
	var r: Array = super._rest_target(side)
	if rest_kind == "fold":
		r[2] = "rest"
	return r

func _make_bowtie() -> void:
	if _bowtie != null:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# vleugelhelft (rechterkant): kleiner dan eerst (review R2-062: de uiteinden liepen tegen de kaaklijn) en
	# vlakker langs de kraag; de linkervleugel is het spiegelbeeld.
	var wing := [Vector2(0.004, 0.006), Vector2(0.015, 0.010), Vector2(0.041, 0.017), Vector2(0.036, 0.000),
		Vector2(0.041, -0.017), Vector2(0.015, -0.010), Vector2(0.004, -0.006)]
	for sg in [1.0, -1.0]:
		for tri in [[0, 1, 2], [0, 2, 3], [0, 3, 4], [0, 4, 5], [0, 5, 6]]:
			for k in tri:
				var p: Vector2 = wing[k]
				var zz: float = -0.013 + 0.006 * clampf((absf(p.x) - 0.004) / 0.045, 0.0, 1.0)
				st.add_vertex(Vector3(p.x * sg, p.y, zz))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	# satijn: eigen, iets gladdere respons dan het vest (review R2-062)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.017, 0.017, 0.022)
	mat.roughness = 0.22
	mat.metallic = 0.08
	mat.metallic_specular = 0.75
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bowtie = Node3D.new()
	_bowtie.name = "BowTie"
	_bowtie.add_child(mi)
	# knoop in het midden: eigen materiaalrespons (strakker satijn dan de vleugels)
	var knot := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.012
	sm.height = 0.024
	sm.radial_segments = 12
	sm.rings = 6
	knot.mesh = sm
	knot.scale = Vector3(0.72, 1.02, 0.50)
	knot.position = Vector3(0.0, 0.0, -0.017)
	var kmat := mat.duplicate() as StandardMaterial3D
	kmat.roughness = 0.15
	kmat.metallic = 0.22
	knot.material_override = kmat
	knot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bowtie.add_child(knot)
	add_child(_bowtie)

func _place_bowtie() -> void:
	if _bowtie == null or rig == null or not is_inside_tree():
		return
	var neck: Node3D = rig.bone("Neck")
	if neck == null:
		return
	# bevestigd op het overhemd (kraag), onder de hals: iets lager dan de halsbasis, iets verder naar voren en
	# gekanteld zodat de vleugels op de kraag liggen; bij zijwaarts kijken volgt de das de romp, niet de kaak
	var gb: Basis = global_transform.basis.orthonormalized()
	var fwd: Vector3 = -gb.z
	var up: Vector3 = gb.y
	var bb: Basis = gb * Basis(Vector3.RIGHT, 0.16)
	_bowtie.global_transform = Transform3D(bb, neck.global_position + fwd * 0.086 - up * 0.004)

## review R2-059: de achterkant van het dealerkapsel had geen losse lokken (gladde bol met een paar stroken aan de
## kruin), terwijl van voren losse krullen bij de slaap staan. Hier komen dunne, gebogen lokken rond de nek en het
## achterhoofd (zelfde donkere haar), aan het hoofd bevestigd zodat ze met elke hoofdbeweging meegaan.
func _add_nape_locks() -> void:
	if rig == null or rig.head_holder == null or rig.head_holder.has_node("NapeLocks"):
		return
	var r: Vector3 = rig.dims.get("head_r", Vector3(0.09, 0.14, 0.11)) as Vector3
	var c: Vector3 = rig.dims.get("head_c_off", Vector3.ZERO) as Vector3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.045, 0.038, 0.034)
	mat.roughness = 0.9
	mat.metallic_specular = 0.2
	var mi := MeshInstance3D.new()
	mi.name = "NapeLocks"
	mi.mesh = _nape_locks_mesh(r, c)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.head_holder.add_child(mi)

static func _nape_locks_mesh(r: Vector3, c: Vector3) -> ArrayMesh:
	var acc := MeshKit.Acc.new()
	# 7 lokken over de achterkant van het hoofd, van net onder de kruin naar de nek; de lengte en zwaai wisselen
	for k in 7:
		var u := (float(k) / 6.0) * 2.0 - 1.0                      # -1..1 over de breedte
		var ang := u * 1.05
		var top := c + Vector3(sin(ang) * r.x * 0.86, r.y * 0.42, cos(ang) * r.z * 0.72 + r.z * 0.18)
		var mid := c + Vector3(sin(ang) * r.x * 0.92, -r.y * 0.10, cos(ang) * r.z * 0.92 + r.z * 0.20)
		var low := c + Vector3(sin(ang) * r.x * (0.78 + 0.08 * sin(float(k) * 1.7)), -r.y * (0.86 + 0.10 * cos(float(k) * 2.1)), cos(ang) * r.z * 0.80 + r.z * 0.26)
		var pts: Array = [top, top.lerp(mid, 0.55) + Vector3(sin(ang) * 0.006, 0.0, 0.004), mid, mid.lerp(low, 0.55) + Vector3(0.0, 0.0, 0.006), low]
		var rad: Array = [0.010, 0.011 - 0.001 * (k % 2), 0.0095, 0.007, 0.0025]
		acc.add("locks", MeshKit.tube(pts, rad, 6, false))
	return acc.commit({"locks": null})

func _update(dt: float) -> void:
	super._update(dt)
	if rig != null:
		rig.bones["Head"].basis = rig.bones["Head"].basis * Basis(Vector3.RIGHT, HEAD_LIFT)
		rig.bones["Neck"].basis = rig.bones["Neck"].basis * Basis(Vector3.RIGHT, NECK_LIFT)
		# review VT-065: de dealer draait vooral met het hoofd, niet met een scheve hals (ook niet bovenop
		# een mocap-basis die opzij kijkt); de nek blijft recht.
		var nb: Basis = rig.bones["Neck"].basis
		var yaw := atan2(nb.z.x, nb.z.z)
		var lim := 0.20
		if absf(yaw) > lim:
			rig.bones["Neck"].basis = Basis(Vector3.UP, -(yaw - clampf(yaw, -lim, lim))) * nb
	_place_bowtie()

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

## Waar de linkerhand het pak vasthoudt tijdens het delen: boven het echte pak op het vilt (review C72: de handen
## stonden naast het pak en sneden in de fichebak; Dealer zet `deck_local` vanuit TableView.DECK_POS).
var deck_local = null
func deck_point() -> Vector3:
	var d: Vector3 = deck_local if deck_local != null else Vector3(-0.08, FELT_TOP + 0.012, -(rim_at(0.0) + 0.2))
	return Vector3(d.x, maxf(d.y + 0.088, felt_y + 0.06), d.z + 0.045)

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
		# blik: de kaartbaan leidend (niet de verre doelstoel), zodat het hoofd niet ver opzij draait tijdens het
		# delen (VT-050). De ogen gaan vooruit; het hoofd volgt beperkt. De blik blijft tot de kaart los is.
		var look := Vector3(clampf(dk.x + (tgt.x - dk.x) * 0.15, -0.12, 0.12), dk.y + 0.12, dk.z - 0.08)
		var look_secs := maxf(gap, 0.45) + 0.3
		tw.tween_callback(func(): _ev("pitch"); _glance_local(look, look_secs))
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
	# verzamelpunten: binnen handbereik, ieder aan zijn eigen kant van de pot (review R2-055)
	r = p0 + (r - p0).limit_length(SWEEP_REACH)
	l = p0 + (l - p0).limit_length(SWEEP_REACH)
	r.y = felt_y
	l.y = felt_y
	sweep_gather["R"] = r + Vector3(0.0, 0.012, 0.0)
	sweep_gather["L"] = l + Vector3(0.0, 0.012, 0.0)
	var tw := _new_gesture("RL")
	if _w_tween != null:
		_w_tween.set_speed_scale(2.4 * speed)     # arm snel overnemen: anders haalt de hand aan het eind in met een ruk
	_glance_local((r + l) * 0.5, 1.0)
	tw.tween_callback(func(): rig.set_hand_pose("R", "rake"); rig.set_hand_pose("L", "rake"))
	# fase 1: zijwaarts verzamelen — de handen gaan naar de inzetten toe, nog open
	tw.tween_property(self, "hand_r", r + Vector3(0.02, 0.035, -0.04), 0.3)
	tw.parallel().tween_property(self, "hand_l", l + Vector3(-0.02, 0.035, -0.04), 0.3)
	tw.parallel().tween_property(self, "lean_add", 0.2, 0.3)
	tw.parallel().tween_property(self, "pron_r", 0.5, 0.3)
	tw.parallel().tween_property(self, "pron_l", 0.5, 0.3)
	# fase 2: contact — handen sluiten om de stapel die tussen de handen ligt, korte tel (sweep_gather)
	tw.tween_property(self, "hand_r", r, 0.12).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "hand_l", l, 0.12)
	tw.tween_callback(func(): rig.set_hand_pose("R", "cup"); rig.set_hand_pose("L", "cup"); _ev("sweep_gather"))
	tw.tween_interval(0.08)
	# fase 3: naar binnen — de verzamelde stapel beweegt tussen de handen mee naar de pot (sweep_pull)
	tw.tween_callback(func(): _ev("sweep_pull"))
	tw.tween_property(self, "hand_r", p0 + Vector3(0.07, 0.012, 0.06), 0.42).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(self, "hand_l", p0 + Vector3(-0.07, 0.012, 0.06), 0.42)
	tw.parallel().tween_property(self, "lean_add", 0.08, 0.42)
	tw.tween_interval(0.12)
	_finish_to_rest(tw, 0.4)

## Waar de handen de inzetten verzamelen (avatar-ruimte: x, z), zie TableView voor het verzamelen van de fiches.
var sweep_gather := {"R": Vector3.ZERO, "L": Vector3.ZERO}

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
	# review VT-071: zodra de laatste fiche de handen verlaat gaan de vingers open en zakken de handpalmen
	# naar het vilt (geen kom rond een lege bal); de duw bepaalt de baan van de fiches.
	var opened := [false]
	tw.tween_method(func(w: float):
		if w >= 0.42 and not opened[0]:
			opened[0] = true
			rig.set_hand_pose("R", "open"); rig.set_hand_pose("L", "open")
		var s := push_reach(w * dist)
		var lift := 0.010 + 0.014 * (1.0 - w)
		hand_r = behind + rs * 0.07 + dir * s + Vector3(0, lift, 0)
		hand_l = behind - rs * 0.07 + dir * s + Vector3(0, lift, 0), 0.0, 1.0, dur)
	tw.parallel().tween_property(self, "lean_add", 0.24, dur)
	tw.parallel().tween_property(self, "smile_add", 0.25, dur)
	tw.tween_callback(func(): rig.set_hand_pose("R", "open"); rig.set_hand_pose("L", "open"))
	tw.tween_property(self, "hand_r", Vector3(hand_r.x, felt_y - 0.022, hand_r.z), 0.20)
	tw.parallel().tween_property(self, "hand_l", Vector3(hand_l.x, felt_y - 0.022, hand_l.z), 0.20)
	tw.tween_interval(0.14)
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
