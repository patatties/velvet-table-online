extends Node3D
## Aankleding van het achterdek: loungehoeken, bar, planten, lantaarns, lichtsnoeren, trossen en kikkers,
## vlaggenstok, trap naar het zwemplatform, de salon met warm verlicht interieur en de opbouw erboven.
## Poly Haven-modellen (CC0) waar ze bestaan, de rest eigen modellen met foto-PBR-materialen.
## Hangt onder `ship` (schommelt mee). Coordinaten: dek y = 0, tafel in de oorsprong, achtersteven naar -z.

const P = preload("res://game/env/env_props.gd")
const EM = preload("res://game/env/env_mats.gd")
const MeshUtil = preload("res://game/mesh_util.gd")

const DECK_X := 7.0
const STERN_Z := -5.2
const SALON_Z := 4.63          # glazen achterwand van de salon
const ROOF_Y := 3.4
const HARDTOP_Z := -1.75       # voorrand van de hardtop (steekt over de tafel)

var lights: Array = []         # [OmniLight3D, basisenergie, flikkert?]
var lantern_lights: Array = [] # OmniLight3D van de lantaarns (ook voor ambience.gd)
var flame_mat: StandardMaterial3D
var bulb_mat: StandardMaterial3D
var led_mat: StandardMaterial3D
var interior_mats: Array = []  # [materiaal, energie]
var interior_lights: Array = []
var sways: Array = []          # [Node3D, basisrotatie, fase, sterkte]
## Vlaggenstok: in de vrije strook rechts en hoger, zodat mast en vlag nooit samenvallen met een hoofd op de hoekstoel
## en de vlaggenlijn boven de hoofden blijft (review VT-085).
const FLAG_X := 5.4
const FLAG_TOP_Y := 2.55
const SIGNAL_TOP_Y := 2.15
var flag_mat: ShaderMaterial
var _flick: Array = []
var _dusk := 0.0
var _low := false

func build(low_quality := false) -> void:
	_low = low_quality
	flame_mat = EM.emissive(Color(1.0, 0.62, 0.25), 3.0, "flame")
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.albedo_color = Color(1.0, 0.7, 0.35, 0.9)
	flame_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	bulb_mat = EM.emissive(Color(1.0, 0.72, 0.42), 0.4, "bulb")
	led_mat = EM.emissive(Color(1.0, 0.78, 0.55), 0.2, "led")
	_build_salon()
	_build_upper_works()
	_build_starboard_lounge()
	_build_port_lounge()
	_build_bar_cart()
	_build_plants()
	_build_lanterns()
	_build_stern()
	_build_festoons()
	_build_deck_hardware()
	_build_extra_details()

# ------------------------------------------------------------------ salon (glazen achterwand + interieur)

func _build_salon() -> void:
	var paint: StandardMaterial3D = preload("res://game/materials.gd").white_paint()
	var steel := EM.steel()
	var depth := 3.6
	var zb := SALON_Z + depth          # achterwand van het interieur
	var glass_w := 5.4                 # halve breedte van het glas
	# buitenwanden naast het glas
	for sx in [-1.0, 1.0]:
		var w := DECK_X - glass_w
		P.mi(self, P.box(Vector3(w, ROOF_Y, 0.25)), paint, Vector3(sx * (glass_w + w * 0.5), ROOF_Y * 0.5, SALON_Z + 0.12))
		P.mi(self, P.box(Vector3(0.25, ROOF_Y, depth)), paint, Vector3(sx * (DECK_X - 0.12), ROOF_Y * 0.5, SALON_Z + depth * 0.5))
	# boven het glas
	P.mi(self, P.box(Vector3(glass_w * 2.0, ROOF_Y - 2.55, 0.25)), paint, Vector3(0, 2.55 + (ROOF_Y - 2.55) * 0.5, SALON_Z + 0.12))
	# hardtop: het dak van de salon loopt door tot over de pokertafel (zoals bij de meeste jachten het bovendek
	# over het achterdek steekt); daaronder een teakplafond, inbouwspots en de hanglamp boven de tafel (yacht.gd).
	var roof_len := zb - HARDTOP_Z
	P.mi(self, MeshUtil.rounded_box(Vector3(DECK_X * 2.0 + 0.2, 0.2, roof_len), 0.06, 3), paint, Vector3(0, ROOF_Y + 0.1, HARDTOP_Z + roof_len * 0.5))
	var ceil_len := SALON_Z - HARDTOP_Z - 0.1
	var ceiling := P.mi(self, P.box(Vector3(DECK_X * 2.0 - 0.1, 0.012, ceil_len)), EM.teak(1.1), Vector3(0, ROOF_Y - 0.006, HARDTOP_Z + 0.05 + ceil_len * 0.5), Vector3.ZERO, Vector3.ONE, false)
	ceiling.name = "TeakCeiling"
	# twee slanke RVS-staanders aan de voorrand, in de lijn van de zijrelingen
	for sx in [-1.0, 1.0]:
		P.mi(self, P.cyl(0.045, ROOF_Y, 20), steel, Vector3(sx * (DECK_X - 0.08), ROOF_Y * 0.5, HARDTOP_Z + 0.2))
		P.mi(self, P.cyl(0.075, 0.02, 20), steel, Vector3(sx * (DECK_X - 0.08), 0.01, HARDTOP_Z + 0.2))
	# ledstrip langs de voorrand
	P.mi(self, P.box(Vector3(DECK_X * 2.0 - 0.2, 0.012, 0.03)), led_mat, Vector3(0, ROOF_Y - 0.014, HARDTOP_Z + 0.12), Vector3.ZERO, Vector3.ONE, false)
	# inbouwspots in het plafond (twee rijen, niet boven de tafel zelf)
	for z in [HARDTOP_Z + 0.7, SALON_Z - 0.5]:
		for i in 8:
			var x := lerpf(-DECK_X + 1.0, DECK_X - 1.0, i / 7.0)
			P.mi(self, P.cyl(0.04, 0.01, 16), bulb_mat, Vector3(x, ROOF_Y - 0.014, z), Vector3.ZERO, Vector3.ONE, false)
	# glazen schuifdeuren met dunne RVS-profielen
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.08, 0.1, 0.11, 0.28)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.02
	glass.metallic = 0.3
	glass.metallic_specular = 1.0
	var gl := P.mi(self, P.box(Vector3(glass_w * 2.0, 2.55, 0.02)), glass, Vector3(0, 1.275, SALON_Z), Vector3.ZERO, Vector3.ONE, false)
	gl.name = "SalonGlass"
	for i in 5:
		var x := lerpf(-glass_w, glass_w, i / 4.0)
		P.mi(self, P.box(Vector3(0.05, 2.55, 0.06)), steel, Vector3(x, 1.275, SALON_Z))
	P.mi(self, P.box(Vector3(glass_w * 2.0, 0.05, 0.08)), steel, Vector3(0, 0.025, SALON_Z))
	P.mi(self, P.box(Vector3(glass_w * 2.0, 0.05, 0.08)), steel, Vector3(0, 2.55, SALON_Z))
	# interieur
	var floor_m := EM.pbr("teak_veneer", Color(0.62, 0.44, 0.3), 1.2, -0.2, true, "salon_floor")
	P.mi(self, P.box(Vector3(glass_w * 2.0 + 1.0, 0.02, depth)), floor_m, Vector3(0, 0.0, SALON_Z + depth * 0.5))
	var carpet := EM.linen(Color(0.62, 0.55, 0.47), 3.0)
	P.mi(self, P.box(Vector3(5.0, 0.015, 2.2)), carpet, Vector3(0.6, 0.012, SALON_Z + 1.9))
	var wall := EM.linen(Color(0.78, 0.7, 0.6), 1.5)
	P.mi(self, P.box(Vector3(glass_w * 2.0 + 1.0, 2.6, 0.05)), wall, Vector3(0, 1.3, zb))
	var ceil := EM.plain(Color(0.86, 0.82, 0.76), 0.8, 0.0, "salon_ceiling")
	P.mi(self, P.box(Vector3(glass_w * 2.0 + 1.0, 0.04, depth)), ceil, Vector3(0, 2.62, SALON_Z + depth * 0.5))
	var maho := EM.mahogany(1.0)
	# wandpanelen met mahonie lijsten
	for i in 6:
		var x := lerpf(-glass_w + 0.4, glass_w - 0.4, i / 5.0)
		P.mi(self, P.box(Vector3(0.06, 2.6, 0.06)), maho, Vector3(x, 1.3, zb - 0.04))
	P.mi(self, P.box(Vector3(glass_w * 2.0, 0.12, 0.05)), maho, Vector3(0, 0.06, zb - 0.04))
	# bar met verlichte flessenwand (links achter)
	var bar_x := -3.2
	P.mi(self, MeshUtil.rounded_box(Vector3(2.6, 1.05, 0.6), 0.03, 3), maho, Vector3(bar_x, 0.525, zb - 1.0))
	P.mi(self, P.box(Vector3(2.7, 0.04, 0.68)), EM.plain(Color(0.08, 0.07, 0.07), 0.15, 0.0, "bar_top"), Vector3(bar_x, 1.07, zb - 1.0))
	var shelf_glow := EM.emissive(Color(1.0, 0.7, 0.4), 1.4, "shelf_glow")
	interior_mats.append([shelf_glow, 1.4])
	for k in 3:
		var y := 1.25 + k * 0.42
		P.mi(self, P.box(Vector3(2.4, 0.025, 0.25)), shelf_glow, Vector3(bar_x, y, zb - 0.15), Vector3.ZERO, Vector3.ONE, false)
		for b in 9:
			var bk: String = ["spirit", "decanter", "spirit", "champagne"][(b + k) % 4]
			var col: Color = [Color(0.35, 0.18, 0.05, 0.85), Color(0.12, 0.25, 0.1, 0.85), Color(0.9, 0.9, 0.85, 0.5), Color(0.5, 0.25, 0.08, 0.85)][(b * 3 + k) % 4]
			var bm := EM.liquid(col, 0.6)
			P.mi(self, P.bottle_mesh(bk), bm, Vector3(bar_x - 1.05 + b * 0.26, y + 0.013, zb - 0.16), Vector3.ZERO, Vector3.ONE * (0.85 if bk == "decanter" else 1.0), false)
	# bank, salontafel, lampen
	var sofa_fab := EM.linen(Color(0.85, 0.8, 0.72), 2.0)
	P.mi(self, MeshUtil.rounded_box(Vector3(3.2, 0.42, 0.95), 0.08, 4), sofa_fab, Vector3(1.6, 0.21, zb - 0.55))
	P.mi(self, MeshUtil.rounded_box(Vector3(3.2, 0.5, 0.22), 0.08, 4), sofa_fab, Vector3(1.6, 0.62, zb - 0.16))
	for i in 3:
		P.mi(self, MeshUtil.rounded_box(Vector3(0.45, 0.42, 0.14), 0.06, 4), EM.velvet(Color(0.55, 0.36, 0.2)), Vector3(0.6 + i * 1.0, 0.62, zb - 0.32), Vector3(-12, (i - 1) * 8.0, 0))
	P.mi(self, MeshUtil.rounded_box(Vector3(1.4, 0.36, 0.7), 0.03, 3), maho, Vector3(1.6, 0.18, zb - 1.7))
	var shade := EM.emissive(Color(1.0, 0.82, 0.6), 2.2, "lamp_shade")
	interior_mats.append([shade, 2.2])
	for lx in [-0.2, 3.4]:
		P.mi(self, P.cyl(0.18, 0.5, 20), EM.plain(Color(0.2, 0.16, 0.12), 0.4, 0.0, "lamp_base"), Vector3(lx, 0.25, zb - 0.4))
		P.mi(self, P.cyl(0.22, 0.3, 24, 0.16), shade, Vector3(lx, 0.8, zb - 0.4), Vector3.ZERO, Vector3.ONE, false)
	# schilderij
	P.mi(self, P.box(Vector3(1.6, 0.9, 0.04)), maho, Vector3(1.6, 1.75, zb - 0.05))
	var art := ShaderMaterial.new()
	art.shader = load("res://game/shaders/env_art.gdshader")
	P.mi(self, P.box(Vector3(1.48, 0.78, 0.01)), art, Vector3(1.6, 1.75, zb - 0.075), Vector3.ZERO, Vector3.ONE, false)
	# plafondspots
	var spot_m := EM.emissive(Color(1.0, 0.86, 0.7), 3.0, "salon_spot")
	interior_mats.append([spot_m, 3.0])
	for ix in 5:
		for iz in 2:
			P.mi(self, P.cyl(0.04, 0.01, 12), spot_m, Vector3(lerpf(-4.4, 4.4, ix / 4.0), 2.597, SALON_Z + 0.9 + iz * 1.6), Vector3.ZERO, Vector3.ONE, false)
	# warm licht binnen
	for lx in [-3.0, 1.6]:
		var l := OmniLight3D.new()
		l.position = Vector3(lx, 1.9, SALON_Z + 1.8)
		l.light_color = Color(1.0, 0.74, 0.48)
		l.omni_range = 4.5
		l.omni_attenuation = 1.2
		l.shadow_enabled = false
		l.light_specular = 0.3
		add_child(l)
		interior_lights.append(l)

# ------------------------------------------------------------------ opbouw boven de salon (bovendek, hardtop)

func _build_upper_works() -> void:
	var paint: StandardMaterial3D = preload("res://game/materials.gd").white_paint()
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.03, 0.04, 0.05)
	dark.roughness = 0.05
	dark.metallic = 0.6
	dark.metallic_specular = 1.0
	var steel := EM.steel()
	# glazen balustrade aan de achterkant van het bovendek
	var bal := StandardMaterial3D.new()
	bal.albedo_color = Color(0.5, 0.6, 0.62, 0.18)
	bal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bal.roughness = 0.03
	bal.metallic_specular = 1.0
	P.mi(self, P.box(Vector3(DECK_X * 2.0 - 0.4, 0.95, 0.02)), bal, Vector3(0, ROOF_Y + 0.68, HARDTOP_Z + 0.05), Vector3.ZERO, Vector3.ONE, false)
	P.mi(self, MeshUtil.rounded_box(Vector3(DECK_X * 2.0 - 0.3, 0.05, 0.08), 0.02, 2), steel, Vector3(0, ROOF_Y + 1.17, HARDTOP_Z + 0.05))
	# bovensalon (teruggezet), donkere ramen
	P.mi(self, MeshUtil.rounded_box(Vector3(10.0, 2.4, 7.0), 0.25, 3), paint, Vector3(0, ROOF_Y + 1.4, 9.3))
	P.mi(self, P.box(Vector3(8.6, 1.3, 0.04)), dark, Vector3(0, ROOF_Y + 1.5, 5.79))
	for sx in [-1.0, 1.0]:
		P.mi(self, P.box(Vector3(0.04, 1.2, 5.6)), dark, Vector3(sx * 5.01, ROOF_Y + 1.5, 9.3))
	# hardtop met radarboog
	P.mi(self, MeshUtil.rounded_box(Vector3(11.0, 0.18, 8.5), 0.08, 3), paint, Vector3(0, ROOF_Y + 2.7, 8.8))
	for sx in [-1.0, 1.0]:
		P.mi(self, MeshUtil.rounded_box(Vector3(0.35, 2.0, 1.2), 0.12, 3), paint, Vector3(sx * 3.2, ROOF_Y + 3.7, 10.5), Vector3(0, 0, sx * 12.0))
	P.mi(self, MeshUtil.rounded_box(Vector3(7.4, 0.3, 1.3), 0.12, 3), paint, Vector3(0, ROOF_Y + 4.65, 10.5))
	P.mi(self, P.cyl(0.02, 1.6, 8), steel, Vector3(1.2, ROOF_Y + 5.6, 10.5))
	P.mi(self, P.cyl(0.02, 1.2, 8), steel, Vector3(-1.4, ROOF_Y + 5.4, 10.5))
	var radar := P.mi(self, P.box(Vector3(1.4, 0.12, 0.2)), EM.plain(Color(0.9, 0.9, 0.9), 0.4, 0.0, "radar"), Vector3(0, ROOF_Y + 5.0, 10.5))
	radar.name = "Radar"
	# ankerlicht (top) en hekverlichting
	var white_l := EM.emissive(Color(1, 1, 1), 0.0, "masthead")
	interior_mats.append([white_l, 6.0])
	P.mi(self, SphereMesh.new(), white_l, Vector3(1.2, ROOF_Y + 6.42, 10.5), Vector3.ZERO, Vector3.ONE * 0.06, false)
	# romp naar voren (silhouet voor de filmische shots)
	var hull := preload("res://game/materials.gd").white_paint()
	P.mi(self, P.box(Vector3(DECK_X * 2.0 + 0.4, 2.6, 18.0)), hull, Vector3(0, -1.31, 14.4))
	P.mi(self, P.box(Vector3(DECK_X * 2.0, ROOF_Y, 11.0)), paint, Vector3(0, ROOF_Y * 0.5, 13.8))
	for sx in [-1.0, 1.0]:
		P.mi(self, P.box(Vector3(0.04, 1.0, 9.0)), dark, Vector3(sx * (DECK_X + 0.005), 1.6, 13.0))

# ------------------------------------------------------------------ loungehoek stuurboord (bank langs de reling)

func _build_starboard_lounge() -> void:
	var root := Node3D.new()
	root.name = "StarboardLounge"
	root.position = Vector3(DECK_X - 0.62, 0, -2.3)
	add_child(root)
	var teak := EM.teak(1.4)
	var cushion := EM.linen(Color(0.80, 0.77, 0.71), 2.2)
	var length := 3.9
	# plint en zitting (lengte langs z)
	P.mi(root, MeshUtil.rounded_box(Vector3(0.9, 0.3, length), 0.03, 3), teak, Vector3(0, 0.15, 0))
	P.mi(root, P.box(Vector3(0.86, 0.04, length - 0.05)), EM.plain(Color(0.05, 0.04, 0.03), 0.6, 0.0, "plinth_dark"), Vector3(0.02, 0.02, 0))
	var n := 3
	var cl := (length - 0.1) / n
	for i in n:
		var z := -length * 0.5 + 0.05 + cl * (i + 0.5)
		# zitkussens strak naast elkaar, rugkussens licht achterover (geen scheve blokken)
		P.mi(root, MeshUtil.rounded_box(Vector3(0.8, 0.15, cl - 0.015), 0.06, 5), cushion, Vector3(-0.03, 0.375, z))
		P.mi(root, MeshUtil.rounded_box(Vector3(0.18, 0.48, cl - 0.02), 0.08, 5), cushion, Vector3(0.34, 0.68, z), Vector3(0, 0, -9.0))
	# sierkussens (Poly Haven) tegen de rugleuning en een los, effen kussen in de kleur van de vlagstreep
	var pil := P.model("throw_pillows_01")
	P.place(root, pil, Vector3(0.2, 0.47, -1.15), -90.0, 0.85)
	pil.rotation_degrees = Vector3(0, -90, 6)
	P.mi(root, MeshUtil.rounded_box(Vector3(0.12, 0.4, 0.4), 0.06, 4), EM.velvet(Color(0.12, 0.17, 0.27)), Vector3(0.21, 0.66, 1.25), Vector3(0, 0, -12))
	# netjes opgevouwen plaid op het uiteinde van de zitting
	var plaid := EM.linen(Color(0.30, 0.34, 0.40), 5.0)
	P.mi(root, MeshUtil.rounded_box(Vector3(0.44, 0.05, 0.32), 0.022, 3), plaid, Vector3(-0.08, 0.475, 1.6), Vector3(0, 4, 0))
	# salontafel ervoor
	var t := Node3D.new()
	t.position = Vector3(DECK_X - 1.95, 0, -2.2)
	add_child(t)
	P.mi(t, MeshUtil.rounded_box(Vector3(0.75, 0.05, 1.5), 0.02, 3), teak, Vector3(0, 0.42, 0))
	for lz in [-0.6, 0.6]:
		P.mi(t, P.box(Vector3(0.6, 0.38, 0.04)), EM.steel(), Vector3(0, 0.2, lz))
	P.mi(t, P.box(Vector3(0.7, 0.02, 1.4)), teak, Vector3(0, 0.1, 0))
	_champagne(t, Vector3(0.05, 0.445, -0.35))
	for k in 2:
		_glass(t, "coupe", Vector3(-0.18 + k * 0.33, 0.445, 0.12 + k * 0.05), Color(0.95, 0.85, 0.5, 0.55), 0.7)
	_cigar_box(t, Vector3(0.05, 0.445, 0.45), 12.0)
	_ashtray(t, Vector3(-0.2, 0.445, 0.52))
	var pl := P.model("potted_plant_04")
	P.place(t, pl, Vector3(0.2, 0.445, 0.55), 30.0, 0.9)
	_hurricane(t, Vector3(-0.2, 0.445, -0.55))

# ------------------------------------------------------------------ loungehoek bakboord (fauteuils)

func _build_port_lounge() -> void:
	var c1 := P.place(self, P.model("mid_century_lounge_chair"), Vector3(-5.7, 0, -3.1), 125.0)
	var c2 := P.place(self, P.model("mid_century_lounge_chair"), Vector3(-5.9, 0, -1.2), 70.0)
	c1.name = "LoungeChairA"
	c2.name = "LoungeChairB"
	P.place(self, P.model("Ottoman_01"), Vector3(-4.75, 0, -3.6), 30.0, 0.8)
	# plaid over de armleuning
	var plaid := EM.linen(Color(0.32, 0.36, 0.4), 5.0)
	P.mi(c2, MeshUtil.rounded_box(Vector3(0.12, 0.05, 0.55), 0.02, 3), plaid, Vector3(0.44, 0.62, 0.05), Vector3(0, 0, -20))
	# ronde bijzettafel ertussen
	var t := Node3D.new()
	t.position = Vector3(-6.15, 0, -2.15)
	add_child(t)
	var prof := PackedVector2Array([Vector2(0, 0), Vector2(0.2, 0), Vector2(0.2, 0.015), Vector2(0.03, 0.04), Vector2(0.025, 0.52), Vector2(0.0, 0.52)])
	P.mi(t, MeshUtil.lathe(prof, 32), EM.brass_polished())
	P.mi(t, P.cyl(0.32, 0.035, 40), EM.teak(1.2), Vector3(0, 0.535, 0))
	var top := 0.553
	_decanter(t, Vector3(-0.1, top, -0.08))
	_glass(t, "tumbler", Vector3(0.12, top, -0.05), Color(0.55, 0.26, 0.05, 0.75), 0.45, true)
	_glass(t, "tumbler", Vector3(0.05, top, 0.15), Color(0.55, 0.26, 0.05, 0.75), 0.3, true)
	P.place(t, P.model("vintage_lighter"), Vector3(0.18, top + 0.028, 0.12), 40.0)
	P.place(t, P.model("cigarette_case"), Vector3(-0.12, top, 0.17), -20.0, 0.75)
	# verrekijker en kompas op de opbergkist bij de reling
	var chest := _deck_chest(Vector3(-6.25, 0, -4.4), 90.0)
	P.place(chest, P.model("binoculars"), Vector3(-0.1, 0.56, 0.0), 30.0)
	P.place(chest, P.model("seadogs_compass"), Vector3(0.2, 0.56, 0.05), -60.0, 1.2)
	P.place(chest, P.model("lambis_shell"), Vector3(0.0, 0.56, -0.35), 75.0, 1.2)

# ------------------------------------------------------------------ barwagen

func _build_bar_cart() -> void:
	var root := Node3D.new()
	root.name = "BarCart"
	root.position = Vector3(-6.0, 0, 1.55)
	root.rotation_degrees.y = 90.0
	add_child(root)
	var brass := EM.brass_polished()
	var w := 0.95
	var d := 0.48
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			P.mi(root, P.cyl(0.012, 0.86, 10), brass, Vector3(sx * w * 0.5, 0.48, sz * d * 0.5))
		P.mi(root, P.cyl(0.05, 0.025, 20), EM.plain(Color(0.05, 0.05, 0.05), 0.5, 0.0, "wheel"), Vector3(sx * w * 0.5, 0.05, d * 0.5), Vector3(90, 0, 0))
	# handgreep
	P.mi(root, P.cyl(0.01, d, 10), brass, Vector3(w * 0.5 + 0.06, 0.88, 0), Vector3(90, 0, 0))
	var shelf_glass := EM.clear_glass(Color(0.85, 0.9, 0.88, 0.3))
	for y in [0.3, 0.84]:
		P.mi(root, P.box(Vector3(w, 0.012, d)), shelf_glass, Vector3(0, y, 0), Vector3.ZERO, Vector3.ONE, false)
		P.mi(root, P.box(Vector3(w + 0.02, 0.03, 0.015)), brass, Vector3(0, y + 0.015, d * 0.5))
		P.mi(root, P.box(Vector3(w + 0.02, 0.03, 0.015)), brass, Vector3(0, y + 0.015, -d * 0.5))
	var top := 0.85
	P.place(root, P.model("wine_bottles_01", ["_bordeaux"]), Vector3(-0.35, top, -0.1), 0.0)
	P.place(root, P.model("wine_bottles_01", ["_burgundy"]), Vector3(-0.25, top, 0.08), 40.0)
	_decanter(root, Vector3(-0.05, top, -0.1))
	_ice_bucket(root, Vector3(0.22, top, 0.02), false)
	for k in 3:
		_glass(root, "tumbler", Vector3(0.3 + (k % 2) * 0.09, top, -0.15 + k * 0.08), Color(0, 0, 0, 0), 0.0)
	for k in 2:
		_glass(root, "wine", Vector3(-0.38 + k * 0.1, top, 0.15), Color(0, 0, 0, 0), 0.0)
	P.place(root, P.model("wine_bottles_01", ["_alsace"]), Vector3(-0.3, 0.31, 0.0), 0.0)
	P.place(root, P.model("wine_bottles_01", ["_champagne"]), Vector3(-0.15, 0.31, 0.05), 0.0)
	P.place(root, P.model("ceramic_vase_01"), Vector3(0.28, 0.31, 0.0), 0.0, 0.6)

# ------------------------------------------------------------------ planten

func _build_plants() -> void:
	var planter := EM.plain(Color(0.92, 0.91, 0.88), 0.35, 0.0, "planter")
	var soil := EM.plain(Color(0.08, 0.06, 0.05), 1.0, 0.0, "soil")
	var prof := PackedVector2Array([Vector2(0, 0), Vector2(0.26, 0), Vector2(0.27, 0.02), Vector2(0.33, 0.58), Vector2(0.3, 0.6), Vector2(0.0, 0.6)])
	var pm := MeshUtil.lathe(prof, 40)
	for spot in [[Vector3(6.35, 0, 3.75), "_d", 1.05, 20.0], [Vector3(-6.35, 0, 3.8), "_c", 1.25, 160.0], [Vector3(6.3, 0, -4.7), "_c", 1.1, 70.0]]:
		var root := Node3D.new()
		root.position = spot[0]
		add_child(root)
		P.mi(root, pm, planter)
		P.mi(root, P.cyl(0.29, 0.01, 24), soil, Vector3(0, 0.585, 0), Vector3.ZERO, Vector3.ONE, false)
		var tree := P.model("pachira_aquatica_01", ["bark" + spot[1], "leaves" + spot[1]])
		P.place(root, tree, Vector3(0, 0.56, 0), spot[3], spot[2])
		sways.append([tree, tree.rotation, randf() * 10.0, 1.0])
	var p2 := P.place(self, P.model("potted_plant_02"), Vector3(4.4, 0, 3.85), 10.0, 1.2)
	sways.append([p2, p2.rotation, 3.0, 0.6])

# ------------------------------------------------------------------ lantaarns en kaarsen

func _build_lanterns() -> void:
	# op de dekhoeken en bij de salon; niet meer naast de trapopening op de achterreling (vanaf de tafel lazen ze
	# daar als houten kistjes met een rooster, precies achter de speler tegenover je)
	for s in [[Vector3(6.5, 0, -0.05), 45.0], [Vector3(-6.45, 0, -3.85), 10.0], [Vector3(-4.6, 0, 3.95), 0.0], [Vector3(3.0, 0, 4.0), 30.0]]:
		var root := P.place(self, P.model("wooden_lantern_01"), s[0], s[1], 1.15)
		_flame(root, Vector3(0, 0.16, 0), 0.6, 3.6)

func _flame(parent: Node3D, pos: Vector3, energy: float, rng: float) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(0.018, 0.04)
	var f := P.mi(parent, q, flame_mat, pos, Vector3.ZERO, Vector3.ONE, false)
	f.name = "Flame"
	var l := OmniLight3D.new()
	l.position = pos + Vector3(0, 0.03, 0)
	l.light_color = Color(1.0, 0.62, 0.3)
	l.omni_range = rng
	l.omni_attenuation = 1.5
	l.shadow_enabled = false
	l.light_specular = 0.5
	parent.add_child(l)
	lights.append([l, energy, true])
	lantern_lights.append(l)
	_flick.append(randf() * 100.0)

## Kaars in een glazen windlicht.
func _hurricane(parent: Node3D, pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	var wax := EM.plain(Color(0.95, 0.92, 0.85), 0.5, 0.0, "wax")
	wax.subsurf_scatter_enabled = false
	P.mi(root, P.cyl(0.03, 0.09, 20), wax, Vector3(0, 0.045, 0))
	var prof := PackedVector2Array([Vector2(0, 0), Vector2(0.06, 0), Vector2(0.065, 0.006), Vector2(0.075, 0.12), Vector2(0.06, 0.22), Vector2(0.058, 0.22), Vector2(0.072, 0.12), Vector2(0.062, 0.008), Vector2(0.0, 0.008)])
	P.mi(root, MeshUtil.lathe(prof, 28), EM.clear_glass(), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
	_flame(root, Vector3(0, 0.11, 0), 0.25, 2.0)

# ------------------------------------------------------------------ achtersteven: vlag, trap, zwemplatform, reddingsboei

func _build_stern() -> void:
	var teak := EM.teak(1.4)
	var steel := EM.steel()
	# zwemplatform
	var plat := P.mi(self, MeshUtil.rounded_box(Vector3(7.6, 0.14, 2.3), 0.04, 3), teak, Vector3(0, -1.32, STERN_Z - 0.2 - 1.15))
	plat.name = "SwimPlatform"
	P.mi(self, P.box(Vector3(7.6, 0.5, 2.3)), preload("res://game/materials.gd").white_paint(), Vector3(0, -1.64, STERN_Z - 1.35))
	# trap van het dek naar het platform
	var steps := 7
	for i in steps:
		var y := -0.18 * (i + 1)
		var z := STERN_Z - 0.12 - 0.22 * i
		P.mi(self, MeshUtil.rounded_box(Vector3(1.3, 0.05, 0.26), 0.015, 2), teak, Vector3(0, y + 0.02, z))
		P.mi(self, P.box(Vector3(1.3, 0.18, 0.02)), preload("res://game/materials.gd").white_paint(), Vector3(0, y + 0.1, z + 0.12))
	for sx in [-0.7, 0.7]:
		var pts := PackedVector3Array()
		for k in 9:
			var t := k / 8.0
			pts.append(Vector3(sx, 0.95 - 1.28 * t + 0.0, STERN_Z - 0.05 - 1.55 * t))
		P.mi(self, P.tube(pts, 0.018, 10), steel)
		P.mi(self, P.cyl(0.018, 0.95, 10), steel, Vector3(sx, -1.25 + 0.95 * 0.5 + 0.05, STERN_Z - 1.6))
	# zwemtrap aan het eind van het platform
	for sx in [-0.22, 0.22]:
		var pts2 := PackedVector3Array([Vector3(sx, -1.25, STERN_Z - 2.3), Vector3(sx, -0.75, STERN_Z - 2.45), Vector3(sx, -0.8, STERN_Z - 2.62), Vector3(sx, -2.2, STERN_Z - 2.62)])
		P.mi(self, P.tube(pts2, 0.016, 8), steel)
	for k in 3:
		P.mi(self, P.cyl(0.012, 0.44, 8), steel, Vector3(0, -1.5 - k * 0.25, STERN_Z - 2.62), Vector3(0, 0, 90))
	# vlaggenstok met vlag (golvend door de wind)
	var pole := Node3D.new()
	pole.name = "Flagpole"
	pole.position = Vector3(FLAG_X, 0.0, STERN_Z - 0.05)
	pole.rotation_degrees.x = -18.0
	add_child(pole)
	P.mi(pole, P.cyl(0.05, 0.08, 16), EM.chrome(), Vector3(0, 0.04, 0))
	P.mi(pole, P.cyl(0.02, FLAG_TOP_Y - 0.04, 12, 0.014), EM.mahogany(2.0), Vector3(0, FLAG_TOP_Y * 0.5, 0))
	P.mi(pole, SphereMesh.new(), EM.brass_polished(), Vector3(0, FLAG_TOP_Y + 0.02, 0), Vector3.ZERO, Vector3.ONE * 0.05)
	flag_mat = ShaderMaterial.new()
	flag_mat.shader = load("res://game/shaders/flag.gdshader")
	var fm := PlaneMesh.new()
	fm.size = Vector2(0.66, 0.44)
	fm.subdivide_width = 24
	fm.subdivide_depth = 12
	fm.orientation = PlaneMesh.FACE_X
	var flag := P.mi(self, fm, flag_mat, Vector3(FLAG_X - 0.34, FLAG_TOP_Y - 0.52, STERN_Z - 0.72), Vector3(0, 90, 0), Vector3.ONE, false)
	flag.name = "Flag"
	# reddingsboei aan de buitenzijde van de hekreling (los van de hoofdgroep), de tweede buiten beeld aan de andere kant
	# (review VT-086): in de standaardcamera staan ze niet meer achter hoofden/schouders maar aan de uiterste randen.
	var buoy_l := P.place(self, P.model("lifebuoy"), Vector3(-5.75, 0.62, STERN_Z + 0.04), 180.0, 0.82)
	buoy_l.name = "LifebuoyPort"
	var buoy_r := P.place(self, P.model("lifebuoy"), Vector3(6.95, 0.58, STERN_Z + 0.04), 180.0, 0.82)
	buoy_r.name = "LifebuoyStarboard"

# ------------------------------------------------------------------ lichtsnoeren

func _build_festoons() -> void:
	var wire := EM.plain(Color(0.03, 0.03, 0.03), 0.6, 0.0, "wire")
	var bulb := SphereMesh.new()
	bulb.radius = 0.019
	bulb.height = 0.046
	bulb.radial_segments = 10
	bulb.rings = 5
	var strings := [
		[Vector3(-6.75, ROOF_Y - 0.1, HARDTOP_Z + 0.2), Vector3(-6.85, 1.0, STERN_Z + 0.15), 0.3],
		[Vector3(6.75, ROOF_Y - 0.1, HARDTOP_Z + 0.2), Vector3(6.85, 1.0, STERN_Z + 0.15), 0.3],
	]
	var xforms: Array = []
	for s in strings:
		var pts := P.catenary(s[0], s[1], s[2], 40)
		var w := P.mi(self, P.tube(pts, 0.004, 4), wire, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
		w.name = "Festoon"
		var total := 0.0
		for i in range(1, pts.size()):
			total += pts[i].distance_to(pts[i - 1])
		var nb := int(total / 0.55)
		for b in nb:
			var t := (b + 0.5) / nb
			var fi := t * (pts.size() - 1)
			var i0 := int(fi)
			var p: Vector3 = pts[i0].lerp(pts[mini(i0 + 1, pts.size() - 1)], fi - i0)
			xforms.append(Transform3D(Basis.IDENTITY, p + Vector3(0, -0.04, 0)))
		# twee lampjes per snoer geven echt licht
		for t2 in [0.3, 0.72]:
			var l := OmniLight3D.new()
			l.position = pts[int(t2 * (pts.size() - 1))] + Vector3(0, -0.1, 0)
			l.light_color = Color(1.0, 0.72, 0.45)
			l.omni_range = 4.0
			l.omni_attenuation = 1.3
			l.shadow_enabled = false
			l.light_specular = 0.35
			add_child(l)
			lights.append([l, 0.55, false])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bulb
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = bulb_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

# ------------------------------------------------------------------ kikkers, trossen, kist

func _build_deck_hardware() -> void:
	var steel := EM.steel()
	var rope := EM.linen(Color(0.86, 0.82, 0.74), 9.0)
	for s in [[Vector3(6.72, 0, -4.4), 90.0], [Vector3(-6.72, 0, -4.4), -90.0], [Vector3(6.72, 0, 0.9), 90.0], [Vector3(-6.72, 0, 0.9), -90.0]]:
		var c := Node3D.new()
		c.position = s[0]
		c.rotation_degrees.y = s[1]
		add_child(c)
		_cleat(c, steel)
		# platte opgerolde tros (Flemish coil) naast de kikker
		_coil(c, Vector3(0.0, 0.0, -0.42), rope)

func _cleat(root: Node3D, steel: Material) -> void:
	P.mi(root, MeshUtil.rounded_box(Vector3(0.12, 0.03, 0.08), 0.012, 2), steel, Vector3(0, 0.015, 0))
	for sx in [-1.0, 1.0]:
		P.mi(root, P.cyl(0.016, 0.07, 10), steel, Vector3(sx * 0.03, 0.05, 0))
	P.mi(root, MeshUtil.rounded_box(Vector3(0.3, 0.03, 0.045), 0.014, 2), steel, Vector3(0, 0.095, 0))

func _coil(root: Node3D, pos: Vector3, mat: Material) -> void:
	var pts := PackedVector3Array()
	var turns := 6.5
	var n := 220
	for i in n + 1:
		var t := float(i) / n
		var a := t * turns * TAU
		var r := lerpf(0.04, 0.24, t)
		pts.append(pos + Vector3(cos(a) * r, 0.013, sin(a) * r))
	# losse eind naar de kikker
	pts.append(pos + Vector3(0.2, 0.02, 0.25))
	pts.append(Vector3(0.0, 0.09, 0.0))
	P.mi(root, P.tube(pts, 0.012, 7, 30.0), mat)

func _deck_chest(pos: Vector3, yaw: float) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = yaw
	add_child(root)
	var teak := EM.teak(1.4)
	P.mi(root, MeshUtil.rounded_box(Vector3(1.2, 0.5, 0.55), 0.03, 3), teak, Vector3(0, 0.25, 0))
	P.mi(root, MeshUtil.rounded_box(Vector3(1.24, 0.06, 0.59), 0.025, 3), teak, Vector3(0, 0.53, 0))
	for sx in [-0.4, 0.4]:
		P.mi(root, P.box(Vector3(0.12, 0.02, 0.03)), EM.chrome(), Vector3(sx, 0.4, 0.29))
	return root

# ------------------------------------------------------------------ extra leven en details (2027)

func _build_extra_details() -> void:
	var brass := EM.brass_polished()
	var teak := EM.teak(1.4)
	# 1. hangende glazen lantaarns onder de hardtoprand (warm licht langs de zijkanten)
	var globe := MeshUtil.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.075, 0), Vector2(0.105, 0.05), Vector2(0.11, 0.12), Vector2(0.085, 0.19), Vector2(0.03, 0.22), Vector2(0, 0.225)]), 24)
	for lx in [-4.3, -1.7, 1.7, 4.3]:
		var root := Node3D.new()
		root.position = Vector3(lx, 2.46, -1.55)
		add_child(root)
		P.mi(root, P.cyl(0.012, 0.72, 8), brass, Vector3(0, 0.62, 0))
		P.mi(root, P.cyl(0.045, 0.025, 16), brass, Vector3(0, 0.27, 0))
		P.mi(root, P.cyl(0.04, 0.02, 16), brass, Vector3(0, 0.0, 0))
		P.mi(root, globe, EM.clear_glass(Color(0.95, 0.88, 0.72, 0.28)), Vector3(0, 0.01, 0), Vector3.ZERO, Vector3.ONE, false)
		P.mi(root, P.cyl(0.014, 0.07, 8), EM.plain(Color(0.95, 0.92, 0.85), 0.5, 0.0, "wax"), Vector3(0, 0.045, 0), Vector3.ZERO, Vector3.ONE, false)
		_flame(root, Vector3(0, 0.085, 0), 0.34, 3.4)
	# 2. vlaggenlijn met kleine signaalvlaggen tussen twee stokken op de achtersteven (boven de hoofden)
	var pole_x := 2.8
	var left_pole := Node3D.new()
	left_pole.position = Vector3(-pole_x, 0.0, STERN_Z - 0.05)
	left_pole.rotation_degrees.x = -14.0
	add_child(left_pole)
	P.mi(left_pole, P.cyl(0.05, 0.08, 16), EM.chrome(), Vector3(0, 0.04, 0))
	P.mi(left_pole, P.cyl(0.018, SIGNAL_TOP_Y - 0.06, 12, 0.013), EM.mahogany(2.0), Vector3(0, SIGNAL_TOP_Y * 0.5, 0))
	P.mi(left_pole, SphereMesh.new(), brass, Vector3(0, SIGNAL_TOP_Y - 0.01, 0), Vector3.ZERO, Vector3.ONE * 0.045)
	var line_a := Vector3(-pole_x, SIGNAL_TOP_Y, STERN_Z - 0.47)
	var line_b := Vector3(FLAG_X, FLAG_TOP_Y - 0.04, STERN_Z - 0.47)
	var pts := P.catenary(line_a, line_b, 0.16, 32)
	P.mi(self, P.tube(pts, 0.005, 5), EM.linen(Color(0.86, 0.82, 0.74), 9.0), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
	var tri := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.065, 0.0, 0), Vector3(0.065, 0.0, 0), Vector3(0.0, -0.17, 0)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1)])
	tri.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var cols := [Color(0.08, 0.17, 0.38), Color(0.9, 0.9, 0.86), Color(0.62, 0.09, 0.13), Color(0.85, 0.68, 0.3)]
	for k in 12:
		var t := (k + 0.5) / 12.0
		var fi := t * (pts.size() - 1)
		var i0 := int(fi)
		var p: Vector3 = pts[i0].lerp(pts[mini(i0 + 1, pts.size() - 1)], fi - i0)
		var flag := Node3D.new()
		flag.position = p + Vector3(0, -0.005, 0)
		add_child(flag)
		var m := StandardMaterial3D.new()
		m.albedo_color = cols[k % cols.size()]
		m.roughness = 0.85
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.backlight_enabled = true
		m.backlight = cols[k % cols.size()] * 0.45
		P.mi(flag, tri, m, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
		sways.append([flag, flag.rotation, 1.3 + k * 0.7, 1.6])
	# 3. trossen langs de reling (van kikker naar kikker, met wat doorhang)
	var rope := EM.linen(Color(0.86, 0.82, 0.74), 9.0)
	for sx in [-1.0, 1.0]:
		var a := Vector3(sx * 6.72, 0.95, -4.4)
		var b2 := Vector3(sx * 6.72, 0.95, 0.9)
		P.mi(self, P.tube(P.catenary(a, b2, 0.16, 22), 0.014, 7, 30.0), rope)
	# 4. extra windlichten en glaswerk op de loungetafels
	_hurricane(self, Vector3(DECK_X - 1.95 + 0.14, 0.445, -2.2 - 0.42))
	_hurricane(self, Vector3(-6.15 - 0.06, 0.553, -2.15 + 0.16))
	var bc := Node3D.new()
	bc.position = Vector3(-6.0, 0, 1.55)
	add_child(bc)
	_hurricane(bc, Vector3(0.0, 0.85, 0.22))
	# 5. cocktailsalon-tafeltje voor de loungetafel aan stuurboord
	var ct := Node3D.new()
	ct.position = Vector3(5.55, 0, -0.75)
	add_child(ct)
	var tprof := PackedVector2Array([Vector2(0, 0), Vector2(0.2, 0), Vector2(0.2, 0.015), Vector2(0.03, 0.04), Vector2(0.025, 0.5), Vector2(0.0, 0.5)])
	P.mi(ct, MeshUtil.lathe(tprof, 28), brass)
	P.mi(ct, P.cyl(0.32, 0.03, 36), teak, Vector3(0, 0.515, 0))
	_champagne(ct, Vector3(-0.08, 0.53, -0.05))
	_glass(ct, "coupe", Vector3(0.13, 0.532, -0.08), Color(0.95, 0.85, 0.5, 0.55), 0.75)
	_glass(ct, "coupe", Vector3(0.06, 0.532, 0.12), Color(0.95, 0.85, 0.5, 0.55), 0.6)
	_hurricane(ct, Vector3(0.18, 0.53, 0.1))
	P.place(ct, P.model("vintage_lighter"), Vector3(-0.15, 0.558, 0.15), 30.0)
	# 6. koperen verrekijker-telescoop op statief bij de bakboordreling
	var tel := Node3D.new()
	tel.position = Vector3(-6.25, 0, 0.55)
	tel.rotation_degrees.y = 70.0
	add_child(tel)
	var darkwood := EM.pbr("teak_veneer", Color(0.36, 0.29, 0.22), 1.8, 0.0, true, "tel_wood")
	for k in 3:
		var a := TAU * k / 3.0
		P.mi(tel, P.cyl(0.012, 0.85, 8), darkwood, Vector3(cos(a) * 0.1, 0.4, sin(a) * 0.1), Vector3(sin(a) * 12.0, 0, -cos(a) * 12.0))
	P.mi(tel, P.cyl(0.05, 0.08, 14), brass, Vector3(0, 0.78, 0))
	P.mi(tel, P.cyl(0.035, 0.5, 16, 0.05), brass, Vector3(0, 0.98, 0.0), Vector3(62, 0, 0))
	P.mi(tel, P.cyl(0.058, 0.22, 16, 0.07), brass, Vector3(0, 1.2, 0.3), Vector3(62, 0, 0))
	# 7. opgerolde zonneluif (canvas) op de hardtoprand met lederen banden
	var canvas := EM.linen(Color(0.88, 0.85, 0.78), 4.0)
	P.mi(self, P.cyl(0.12, 11.6, 20), canvas, Vector3(0, ROOF_Y + 0.46, -1.78), Vector3(0, 0, 90))
	for sx in [-4.4, -1.5, 1.5, 4.4]:
		P.mi(self, P.cyl(0.128, 0.07, 20), EM.plain(Color(0.24, 0.15, 0.1), 0.7, 0.0, "strap"), Vector3(sx, ROOF_Y + 0.46, -1.78), Vector3(0, 0, 90))
	# 8. vazen en bloemen erbij, en een plant bij de bakboordsalondeur
	P.place(self, P.model("ceramic_vase_01"), Vector3(DECK_X - 1.95 + 0.2, 0.445, -2.2 - 0.05), 40.0, 0.85)
	P.place(self, P.model("potted_plant_02"), Vector3(-4.35, 0, 3.85), 160.0, 1.1)
	# 9. salon: warme hanglampen boven de bar (alleen emissief, geen extra schaduwlicht)
	var zb := SALON_Z + 3.6
	for k in 3:
		var sx2 := -3.2 - k * 0.45
		var shade := EM.emissive(Color(1.0, 0.8, 0.55), 2.4, "salon_globe")
		P.mi(self, SphereMesh.new(), shade, Vector3(sx2, 2.05, zb - 1.0), Vector3.ZERO, Vector3.ONE * 0.16, false)
		P.mi(self, P.cyl(0.006, 0.55, 6), EM.plain(Color(0.2, 0.16, 0.12), 0.4, 0.0, "lamp_base"), Vector3(sx2, 2.38, zb - 1.0))

# ------------------------------------------------------------------ drankjes en tafeldingen

func _glass(parent: Node3D, kind: String, pos: Vector3, drink: Color, level: float, ice := false) -> void:
	var g := P.mi(parent, P.glass_mesh(kind), EM.clear_glass(), pos, Vector3.ZERO, Vector3.ONE, false)
	g.name = "Glass"
	# review R2-052: dunne lichte rand boven op het glas, zodat de rand te volgen is als het glas meegaat
	P.mi(parent, P.rim_mesh(kind), EM.clear_glass(Color(0.94, 0.97, 1.0, 0.42)), pos, Vector3.ZERO, Vector3.ONE, false)
	if level > 0.0 and drink.a > 0.0:
		P.mi(parent, P.fill_mesh(kind, level), EM.liquid(drink), pos, Vector3.ZERO, Vector3.ONE, false)
		if ice:
			var cube := P.cached("ice", func(): return MeshUtil.rounded_box(Vector3(0.026, 0.026, 0.026), 0.005, 2))
			var ice_m := EM.clear_glass(Color(0.9, 0.95, 1.0, 0.35))
			for k in 2:
				P.mi(parent, cube, ice_m, pos + Vector3(-0.01 + k * 0.02, 0.016 + 0.07 * level - 0.008, 0.005 - k * 0.01), Vector3(20 * k, 30 + 25 * k, 10), Vector3.ONE, false)

func _decanter(parent: Node3D, pos: Vector3) -> void:
	P.mi(parent, P.bottle_mesh("decanter"), EM.clear_glass(Color(0.9, 0.93, 0.95, 0.22)), pos, Vector3.ZERO, Vector3.ONE * 0.8, false)
	var liq := MeshUtil.lathe(PackedVector2Array([Vector2(0, 0.012), Vector2(0.074, 0.012), Vector2(0.076, 0.1), Vector2(0.0, 0.1)]), 28)
	P.mi(parent, liq, EM.liquid(Color(0.5, 0.22, 0.04, 0.85), 0.35), pos, Vector3.ZERO, Vector3.ONE * 0.8, false)
	P.mi(parent, P.bottle_mesh("stopper"), EM.clear_glass(Color(0.9, 0.93, 0.95, 0.35)), pos, Vector3.ZERO, Vector3.ONE * 0.8, false)

func _ice_bucket(parent: Node3D, pos: Vector3, with_bottle := true) -> void:
	var prof := PackedVector2Array([Vector2(0, 0), Vector2(0.09, 0), Vector2(0.1, 0.01), Vector2(0.115, 0.22), Vector2(0.122, 0.225), Vector2(0.112, 0.225), Vector2(0.105, 0.03), Vector2(0.0, 0.03)])
	P.mi(parent, MeshUtil.lathe(prof, 36), EM.steel(), pos)
	# ijsblokjes
	P.mi(parent, P.cyl(0.108, 0.01, 24), EM.clear_glass(Color(0.85, 0.92, 1.0, 0.55)), pos + Vector3(0, 0.19, 0), Vector3.ZERO, Vector3.ONE, false)
	if with_bottle:
		var b := P.model("wine_bottles_01", ["_champagne"])
		P.place(parent, b, pos + Vector3(0.0, 0.05, 0.0), 30.0)
		b.rotation_degrees = Vector3(14, 30, 8)

func _champagne(parent: Node3D, pos: Vector3) -> void:
	_ice_bucket(parent, pos, true)

func _cigar_box(parent: Node3D, pos: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = yaw
	parent.add_child(root)
	var wood := EM.mahogany(4.0)
	P.mi(root, MeshUtil.rounded_box(Vector3(0.24, 0.06, 0.16), 0.006, 2), wood, Vector3(0, 0.03, 0))
	var lid := P.mi(root, MeshUtil.rounded_box(Vector3(0.24, 0.01, 0.16), 0.004, 2), wood, Vector3(0, 0.07, -0.13), Vector3(-75, 0, 0))
	lid.position = Vector3(0, 0.135, -0.085)
	var cigar := EM.plain(Color(0.28, 0.16, 0.08), 0.85, 0.0, "cigar")
	var band := EM.plain(Color(0.6, 0.12, 0.08), 0.4, 0.0, "cigar_band")
	for k in 5:
		P.mi(root, P.cyl(0.0095, 0.2, 10), cigar, Vector3(-0.08 + k * 0.04, 0.066, 0.0), Vector3(90, 0, 0), Vector3.ONE, false)
		P.mi(root, P.cyl(0.0098, 0.015, 10), band, Vector3(-0.08 + k * 0.04, 0.066, 0.06), Vector3(90, 0, 0), Vector3.ONE, false)

func _ashtray(parent: Node3D, pos: Vector3) -> void:
	var prof := PackedVector2Array([Vector2(0, 0), Vector2(0.07, 0), Vector2(0.075, 0.03), Vector2(0.07, 0.035), Vector2(0.055, 0.035), Vector2(0.05, 0.012), Vector2(0.0, 0.012)])
	P.mi(parent, MeshUtil.lathe(prof, 32), EM.clear_glass(Color(0.75, 0.8, 0.78, 0.45)), pos, Vector3.ZERO, Vector3.ONE, false)
	var cigar := EM.plain(Color(0.28, 0.16, 0.08), 0.85, 0.0, "cigar")
	P.mi(parent, P.cyl(0.0095, 0.12, 10), cigar, pos + Vector3(0.04, 0.035, 0.0), Vector3(90, 70, 8), Vector3.ONE, false)
	P.mi(parent, P.cyl(0.0098, 0.006, 10), EM.plain(Color(0.6, 0.6, 0.58), 1.0, 0.0, "ash"), pos + Vector3(-0.015, 0.034, 0.02), Vector3(90, 70, 8), Vector3.ONE, false)

## Bijzettafeltje naast een spelersstoel met onderzetter en een drankje (aangeroepen door table_view).
func add_seat_side(chair_root: Node3D, idx: int) -> void:
	var root := Node3D.new()
	root.name = "SeatSide"
	# review C64: iets verder opzij en achter de stoel, buiten het armbereik over de rail
	root.position = Vector3(0.68, 0, 0.22)
	chair_root.add_child(root)
	var prof := PackedVector2Array([Vector2(0, 0), Vector2(0.15, 0), Vector2(0.15, 0.012), Vector2(0.02, 0.03), Vector2(0.016, 0.6), Vector2(0.0, 0.6)])
	P.mi(root, P.cached("seat_side_base", func(): return MeshUtil.lathe(prof, 28)), EM.brass_polished())
	P.mi(root, P.cyl(0.19, 0.025, 32), EM.teak(1.2), Vector3(0, 0.612, 0))
	var top := 0.625
	P.mi(root, P.cyl(0.05, 0.006, 24), EM.plain(Color(0.1, 0.06, 0.04), 0.55, 0.0, "coaster"), Vector3(0.02, top + 0.003, 0.0), Vector3.ZERO, Vector3.ONE, false)
	var drinks := [
		["tumbler", Color(0.55, 0.26, 0.05, 0.75), 0.4, true],
		["coupe", Color(0.95, 0.85, 0.5, 0.55), 0.8, false],
		["highball", Color(0.85, 0.9, 0.8, 0.35), 0.7, true],
		["wine", Color(0.35, 0.03, 0.06, 0.9), 0.6, false],
		["flute", Color(0.95, 0.86, 0.5, 0.5), 0.75, false],
		["tumbler", Color(0.6, 0.3, 0.06, 0.75), 0.3, true],
	]
	var d: Array = drinks[idx % drinks.size()]
	_glass(root, d[0], Vector3(0.02, top + 0.006, 0.0), d[1], d[2], d[3])

# ------------------------------------------------------------------ tijd en wind

## k: 0 overdag .. 1 donker.
func set_dusk(k: float) -> void:
	_dusk = k
	# review C79/C80: achtergrondlampen en lampjes zijn gedempt (minder druk/fel achter de hoofden en langs de rail)
	flame_mat.emission_energy_multiplier = lerpf(1.0, 2.8, k)
	bulb_mat.emission_energy_multiplier = lerpf(0.35, 5.2, k)
	led_mat.emission_energy_multiplier = lerpf(0.2, 2.2, k)
	for m in interior_mats:
		(m[0] as StandardMaterial3D).emission_energy_multiplier = m[1] * lerpf(0.3, 0.75, k)
	for l in interior_lights:
		(l as OmniLight3D).light_energy = lerpf(0.45, 1.1, k)
	for e in lights:
		(e[0] as OmniLight3D).visible = k > 0.03
		if not e[2]:
			(e[0] as OmniLight3D).light_energy = e[1] * k

func tick(clock: float) -> void:
	for i in lights.size():
		var e: Array = lights[i]
		if e[2]:
			var s: float = _flick[lantern_lights.find(e[0])] if lantern_lights.has(e[0]) else 0.0
			var fl := 1.0 + 0.07 * sin(clock * 9.3 + s) + 0.04 * sin(clock * 17.1 + s * 2.0) + 0.03 * sin(clock * 31.0 + s)
			(e[0] as OmniLight3D).light_energy = e[1] * _dusk * fl * 1.15 + 0.04
	for s in sways:
		var n: Node3D = s[0]
		var ph: float = s[2]
		var a: float = s[3]
		var gust := 0.6 + 0.4 * sin(clock * 0.31 + ph)
		n.rotation = s[1] + Vector3(sin(clock * 1.7 + ph) * 0.012 * a * gust, 0.0, sin(clock * 1.3 + ph * 1.7) * 0.018 * a * gust)
	if flag_mat != null:
		flag_mat.set_shader_parameter("t", clock)

## Grafische preset (0 = Laag .. 3 = Ultra). Op Laag alleen de lantaarns als echte lampen;
## lichtsnoeren en salon gloeien dan alleen via hun emissieve materialen.
func set_quality(q: int) -> void:
	_low = q <= 0
	for e in lights:
		if not e[2]:
			(e[0] as OmniLight3D).light_cull_mask = 0 if _low else 0xFFFFF
	for l in interior_lights:
		(l as OmniLight3D).light_cull_mask = 0 if _low else 0xFFFFF
