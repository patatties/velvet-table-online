extends Node3D
## AvatarActor: geeft een gebouwd personage (Node3D + AvatarRig) leven. Alles procedureel, geen animatiebestanden:
## ademen, kleine bewegingen, knipperen, kijken (met limieten), armen via two-bone IK naar handdoelen,
## gebaren (kaarten bekijken, fold, inzetten, all-in, check), stemmingen en emotes.
## Werkt met elke rig die de AvatarRig-methoden heeft (procedureel nu, later glTF).

const Social = preload("avatar_social.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const MocapLayer = preload("mocap_layer.gd")
const Temperament = preload("avatar_temperament.gd")
const Posture = preload("posture.gd")
const HandGuard = preload("hand_guard.gd")
const ContactSolver = preload("contact_solver.gd")
const AvatarLeave = preload("avatar_leave.gd")
const Graphics = preload("res://game/graphics.gd")

## Tafelmaten (avatar-ruimte = stoelruimte, vloer op y=0): leren rand (buis rond de middellijn, zie table_view.gd)
const Dims = preload("res://game/table_dims.gd")
const RAIL_Y := Dims.RAIL_Y
const RAIL_R := Dims.RAIL_R
const RAIL_FLAT := Dims.RAIL_FLAT
const FELT_TOP := Dims.TOP_Y
const TABLE_UNDER := Dims.TABLE_UNDER
const WRIST_CLEAR := 0.032       # pols boven het oppervlak als de hand plat ligt
const WRIST_BEND_MAX := 0.95     # rad: hooguit zoveel buigt de pols t.o.v. de onderarm (hand klapt niet om)
const REST_WRIST_H := 0.2         # polshoogte boven het bekken bij handen op tafel in de mocap-opname (gemeten)
const SETTLE_H := 0.11            # handen tot zo hoog boven de rand zakken er zacht op (contact)
const ARM_EXT_MAX := 0.93         # arm strekt hooguit zover (elleboog houdt altijd wat buiging, review VT-061)
const REST_POSE_VARIANTS := ["rest", "rest_flat", "rest_loose", "rest_curl", "rest_pinky"]

signal gesture_event(kind: String)      # "chips_grab", "chips_release", "peek_lift", "peek_drop", "fold_push", ...

# stemmingsparameters: lean (romp voorover), hp (kop-pitch), hr (kop-roll), smile, asym, press, lid, bi (brauw binnen),
# br (brauw omhoog), sh (schouder), br_amp/br_rate (ademhaling), fid (friemelen), blink (seconden), ped (kop-yaw)
const MOODS := [
	{"lean": 0.0, "hp": 0.0, "hr": 0.0, "smile": 0.28, "asym": 0.0, "press": 0.0, "lid": 0.90, "bi": 0.0, "br": 0.0, "sh": 0.0, "amp": 1.0, "rate": 0.21, "fid": 0.0, "blink": 4.2, "loose": 0.0},
	{"lean": 0.09, "hp": -0.05, "hr": 0.0, "smile": 0.0, "asym": 0.0, "press": 0.45, "lid": 0.80, "bi": -0.3, "br": -0.15, "sh": 0.0, "amp": 0.7, "rate": 0.19, "fid": 0.0, "blink": 6.0, "loose": 0.0},
	{"lean": -0.09, "hp": 0.07, "hr": 0.05, "smile": 0.5, "asym": 1.0, "press": 0.0, "lid": 0.80, "bi": 0.0, "br": 0.25, "sh": 0.0, "amp": 1.0, "rate": 0.18, "fid": 0.0, "blink": 4.8, "loose": 1.0},
	{"lean": 0.05, "hp": -0.03, "hr": -0.03, "smile": -0.4, "asym": 0.0, "press": 0.85, "lid": 0.70, "bi": -0.85, "br": -0.3, "sh": 0.016, "amp": 1.5, "rate": 0.36, "fid": 1.0, "blink": 2.8, "loose": 0.0},
	{"lean": 0.08, "hp": -0.17, "hr": -0.05, "smile": -0.6, "asym": 0.0, "press": 0.1, "lid": 0.68, "bi": 0.75, "br": -0.1, "sh": -0.018, "amp": 0.6, "rate": 0.16, "fid": 0.0, "blink": 3.6, "loose": 0.0},
]

const SEAT_BASE_LEAN := 0.13
const RECLINE := -0.4            # romp bij `recline` = 1 (radialen, achterover)
## Mocap aan de pokertafel: polsen zoveel voorbij de middellijn van de rand, en de romp iets voorover (radialen,
## per geslacht: de vrouwelijke opnames houden de handen dichter bij het lichaam).
const TABLE_REACH := 0.05
const TABLE_LEAN := {"m": 0.04, "f": 0.1}
const SEAT_HIPS_Z := 0.075       # heupen t.o.v. het midden van de stoel (+ RocketboxRig.SEAT_FORWARD)
## Per stemming: tempo van de mocap-idles en hoeveel iemand achterover leunt (0..1, blend met een leun-idle).
const MOOD_TEMPO := [1.0, 0.85, 0.92, 1.3, 0.72]
const MOOD_BACK := [0.2, 0.0, 0.75, 0.0, 0.5]

var rig
var avatar: Node3D
var seated := true
var mood := 0
var reach := 0.5                 # afstand van de stoel tot de tafelrand (voor de rustpositie van de handen)
var table_y := Dims.RAIL_Y + Dims.RAIL_FLAT * Dims.RAIL_R + WRIST_CLEAR   # hoogte van de handpols op de rand van de tafel
var felt_y := Dims.TOP_Y + 0.038     # idem boven het vilt
var rng := RandomNumberGenerator.new()

# armdoelen in avatar-lokale ruimte (de handpols), gebaren verplaatsen deze met tweens
var hand_r := Vector3.ZERO
var hand_l := Vector3.ZERO
var pron_r := 0.9
var pron_l := 0.9
var flex_r := 0.0
var flex_l := 0.0
var arm_w_r := 1.0
var arm_w_l := 1.0
# extra bewegingen van gebaren
var head_nod := 0.0
var head_shake := 0.0
var lean_add := 0.0
var smile_add := 0.0
var spine_yaw_add := 0.0

var _t := 0.0
var _p := {}                      # huidige (gladgestreken) stemmingsparameters
var _blink_t := 0.0
var _blink_next := 3.0
var _blink_chain := 0             # dubbele/driedubbele knippering: hoeveel er nog direct volgen
var _blink_count := 0             # aantal knipperingen (meting)
var _noise := FastNoiseLite.new() # organische microbeweging: vloeiende ruis i.p.v. vaste sinusgolven
var _breath_jit := 1.0            # ademtempo per teug iets anders (geen metronoom)
var _foot_next := 0.0             # volgende keer dat een voet even tikt
var _foot_until := 0.0
var _foot_t0 := 0.0
var _foot_side := "R"
var _foot_cur := 0.0
var _gaze_target := Vector3.ZERO
var _gaze_on := false
var _gaze_until := 0.0
var _rest_gaze := Vector3.ZERO
var _rest_gaze_on := false
var _head_yaw := 0.0
var _head_pitch := 0.0
var _eye_yaw := 0.0
var _eye_pitch := 0.0
var _sacc_next := 1.0
var _sacc := Vector2.ZERO
var _brow_flick := 0.0          # kort brauwen optrekken bij een blikwissel
var _lip := 0.0                 # lipbeweging (0..1) van het huidige soort
var _lip_kind := 0              # 0 lippen persen, 1 onderlip op (MouthShrugLower), 2 mondhoek scheef
var _lip_next := 2.0
var _lip_until := 0.0
var _blink_dur := 0.17
var _blink_amp := 1.0
var jaw_add := 0.0              # mond open (zucht, uitademen)
var _g_tween: Tween
var _glow := 0.0
var _glow_target := 0.0
var _mood_until := -1.0
var _mood_base := 0
var _phase := 0.0
var _chip: MeshInstance3D = null
var _chip_t := -1.0
var _shoulder_base := {}
var _last_mouth_q := Vector3(99, 99, 99)
# motion capture (alleen Rocketbox-personages met de animatiebibliotheek)
var mocap: MocapLayer = null
var use_mocap := true            # uit te zetten voor tests van de zuiver procedurele houding
var rim := PackedFloat32Array()  # afstand tot de middellijn van de tafelrand langs -Z, voor x = -0.6 .. 0.6 (stap 0.1)
var gw_r := 0.0                  # gewicht van het gebaar per arm (0 = mocap, 1 = gebaardoel hand_r/hand_l)
var gw_l := 0.0
var _pose := {}
var _tempo_bias := 1.0           # persoonlijk tempo (niet iedereen even snel)
var _back_bias := 0.0            # persoonlijke neiging om achterover te zitten
var posture := ""                # gekozen zithouding (review VT-121 e.v.), "" = bestaand automatisch rustgedrag
var _pv := {}                    # vaste houdingvariant van dit personage (steunzijde, polshoek, beenstand, adem)
var _posture_from := {}          # houdingprofiel aan het begin van een wissel
var _posture_to := {}            # houdingprofiel waar de wissel naartoe gaat
var _posture_u := 1.0            # voortgang van de wissel (0..1)
var _posture_dur := 1.45         # duur van de wissel (seconden, schaalt met posture_speed)
var _posture_speed := 1.0        # 0,5 = halve snelheid (VT-127)
var _posture_anchor := {}        # kant -> [pols, Basis] van de steun/vrije hand bij de start van een wissel
var _reach_lean := 0.0           # extra voorover buigen om een gebaardoel te bereiken
var _eff :={"R": Vector3.ZERO, "L": Vector3.ZERO}   # waar de polsen nu echt zijn (voor de start van een gebaar)
# rusthoudingen van de handen (zie _update_rest)
var top_view := false             # bovenaanzicht: hoofd iets omhoog, minder diep over de tafel (review C66)
var neighbor_side := {"L": false, "R": false}   # zit er een buur aan die kant? (review R2-043: kleiner reikgebied aan die zijde)
var _arrival_hold := false        # aankomst/pre-deal: handen rusten op de rand, niet in kaarthouding (review C81)
var cards_local = null            # midden van de eigen kaarten op het vilt (avatar-ruimte); null = geen kaarten
var stack_cols: Array = []        # kolommen van die stapel: [[x, z, bovenkant], ...] (avatar-ruimte), zie HandGuard.aside
var guard := HandGuard.new(self)
## Eén contactlaag per beeld (harde capsules/volumes; zie contact_solver.gd).
var contact = ContactSolver.new(self)
var _must: Array = []             # gebeurtenissen die het lopende gebaar nog moet melden (zie finish_events)
var _chip_side := "R"             # hand waaraan de losse fiche hangt (chip-truc/roll)
var stack_local = null            # midden van de eigen fichesstapel (avatar-ruimte), zie AvatarDirector; null = onbekend
var rest_kind := "rail"
var fold_spot := Vector2(0.045, 1.0)   # gevouwen handen: afstand voorbij de middellijn van de rand (m), draai naar binnen (rad)
var _rest_w := 0.0                # 0 = armen van de mocap, 1 = rusthouding
var _rest_next := 0.0
var _rest_t := 1.0                # voortgang van een wissel (0..1)
var _rest_from := {}              # kant -> [pols, Basis] bij het begin van een wissel
var _rest_cur := {}               # kant -> [pols, Basis, vingerhouding]
var _rest_width := 0.0            # persoonlijk: handen iets breder of smaller
var _rest_turn := 0.0             # persoonlijk: handen meer of minder naar binnen gedraaid
var _rest_pose := {"R": "rest", "L": "rest"}   # persoonlijke rusthandvorm (review VT-069)
var _rest_lift := {"R": 0.0, "L": 0.0}
var _fidget_off := {"R": Vector3.ZERO, "L": Vector3.ZERO}   # hand bij hoofd/hals buiten het kapsel/de kraag (VT-066/067)
var _guard_side := "L"            # met welke hand iemand zijn kaarten afdekt
var _auto_pose := {}              # kant -> vingerhouding die de rusthouding zelf zette (andere laten we staan)
# temperament en levendigheid (zie avatar_temperament.gd en _update_life)
var temper := Temperament.RELAXED
var _tp: Dictionary = Temperament.profile(Temperament.RELAXED)
var _tilt := 0.0                  # vaste kanteling van het hoofd (ontspannen: iets scheef)
var _breath_ph := 0.0             # fase van de ademhaling (0..1 per ademhaling)
var _breath := 0.0                # -1 uitgeademd .. 1 ingeademd
var _sigh_next := 20.0
var _sigh := 0.0                  # 0..1: deze ademhaling is een diepe zucht
var _shift := Vector2.ZERO        # gewichtsverschuiving: (rol, draai) van de romp
var _shift_target := Vector2.ZERO
var _shift_next := 6.0
var _sacc_head := Vector2.ZERO    # het hoofd gaat een beetje mee met grote oogsprongen
var _sacc_head_t := Vector2.ZERO
var roll_add := 0.0               # romp opzij (gebaren, bv. naar het glas reiken); + = naar links
var _has_lift := false            # rig kan vingers optillen (tikken)
var _tap_next := 10.0
var _tap_until := 0.0
var _tap_t := 0.0
var _tap_side := "R"
var _tap_w := 0.0
var _reach_r := 0.0               # hoe ver een hand nu reikt (0..1): schouder naar voren, romp draait mee
var _reach_l := 0.0
# contactschaduwen (zachte decals onder onderarmen en stoel), zie _make_shadows
var _shadows := {}
static var _blob_tex: Texture2D = null
const AVATAR_LAYER := 1 << 10     # renderlaag van de personages: de eigen contactschaduw valt er niet op
# drinken uit het eigen glas (bijzettafeltje van de stoel, zie yacht_dressing.gd add_seat_side)
var _glass: Array = []            # [[node, oorspronkelijke transform], ...] (glas, drank, ijs)
var _glass_hold := false
var _glass_up := Basis.IDENTITY
var _glass_tilt := 0.0            # glas naar de mond kantelen (radialen), om de bovenrand
var _glass_h := 0.05               # hoogte van de handpalm op het glas (draaipunt van het kantelen)
var _glass_err := Vector3.ZERO
var _glass_t0 := 0.0
var _drink_aim := Vector3.INF     # gewenste plek van de handpalm t.o.v. de lippen (avatar-ruimte); INF = uit
var _drink_side := "R"
var _drinking := false            # het slokgebaar loopt (ook als het glas al zacht teruggezet wordt)
var _glass_tw: Tween              # zachte terugzetbeweging van het glas (VT-128)
var _glass_back_until := -1.0     # tot dan is het glas nog onderweg terug van de hand (contactlaag sluit het uit)
var _emote_gesture := false       # lopend legacy-emotegebaar (eigen vloeiende laag, geen harde correctie)
var _drink_corr := Vector3.ZERO   # bijsturing van het handdoel (lichaamsmaten verschillen, IK is niet exact)
# blik (zie look_at_point): prioriteit, uitgestelde blikken, hoofd volgt de ogen met een veer en een korte vertraging
var _gaze_prio := 0
var _gaze_body := 0.34            # hoeveel de romp meedraait met het hoofd
var _gaze_queue: Array = []       # [[tijdstip, wereldpunt, seconden, prio], ...]
var _head_hold := 0.0             # tot dit tijdstip blijft het hoofd staan (de ogen springen eerst)
var _gaze_switch := false         # er is net een nieuw blikdoel
var _head_goal := Vector2.ZERO    # (yaw, pitch) waar het hoofd heen wil
var _head_vel := Vector2.ZERO
var _head_share := 0.78           # persoonlijk: hoeveel van een blik het hoofd doet (de ogen doen de rest)
# tells (zie AvatarDirector en avatar_tells.gd)
var _next_speed := 1.0            # tempo van het eerstvolgende gebaar
var last_gesture_speed := 1.0     # tempo van het laatst gestarte gebaar
var _calm := 0.0                  # -1 onrustig .. 1 stil
var _calm_goal := 0.0
var _calm_until := 0.0
# gedrag per personage (VT-055) en gefold/rustig (VT-047/060)
var _person := ""
var _style: Dictionary = {}
var _folded := false
var _quiet := 0.0                 # 0..1: minder grote bewegingen (gefolde speler, dicht bij de camera)
var quiet_mode := false           # PKR-stille rust: alleen ademen, knipperen en blik (set_quiet)
var _qrng := RandomNumberGenerator.new()   # eigen RNG voor de stille laag: geen extra trekkingen in rng
var _turn_lean := 0.0             # eigen beurt: 6-8 gr naar voren leunen (set_turn_focus)
var _turn_focus := false
var _hand_pref := "R"             # voorkeurshand voor kleine gebaren (VT-045)
var _last_win_style := ""         # win-moment niet twee keer hetzelfde achter elkaar (VT-056)

func setup(p_avatar: Node3D, p_seated := true, seed_value := 0) -> void:
	avatar = p_avatar
	add_child(avatar)
	rig = avatar.get_meta("rig")
	rng.seed = seed_value if seed_value != 0 else randi()
	# eigen ruis-seed zonder de bestaande rng-reeks te verstoren (idle-fase en tempo blijven zoals voorheen)
	_noise.seed = (int(rng.seed) * 2654435761 + 17) & 0x7FFFFFFF
	_qrng.seed = (int(rng.seed) * 362437 + 73) & 0x7FFFFFFF
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0
	_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	_foot_next = rng.randf_range(8.0, 26.0)
	_breath_jit = rng.randf_range(0.9, 1.1)
	_phase = rng.randf() * 10.0
	_person = String(avatar.get_meta("person", ""))
	_style = Temperament.style_for(_person)
	# vaste houdingvariant (eigen deterministische trekking, los van de bestaande rng-reeks in setup)
	_pv = Posture.variant(int(rng.seed), _person)
	_tempo_bias = rng.randf_range(0.88, 1.12) * float(_style.get("tempo", 1.0))
	_hand_pref = "R" if rng.randf() < 0.62 else "L"
	_back_bias = rng.randf_range(-0.1, 0.15)
	_rest_width = rng.randf_range(-0.03, 0.03)
	_rest_turn = rng.randf_range(-0.12, 0.15)
	# eigen rng voor de rusthandvorm (review VT-069), zodat de bestaande trekkingen (temperament, rustkeuze, fase)
	# voor elke seed hetzelfde blijven als voorheen
	var rr := RandomNumberGenerator.new()
	rr.seed = (int(rng.seed) * 2246822519 + 31) & 0x7FFFFFFF
	# per persoon andere rusthandvormen (review R2-054): links en rechts altijd verschillend, en nooit twee
	# handen allebei dezelfde gekromde vingers over de rail
	var rpa: int = rr.randi() % REST_POSE_VARIANTS.size()
	var rpb: int = rr.randi() % (REST_POSE_VARIANTS.size() - 1)
	if rpb >= rpa:
		rpb += 1
	_rest_pose["R"] = REST_POSE_VARIANTS[rpa]
	_rest_pose["L"] = REST_POSE_VARIANTS[rpb]
	_rest_lift["R"] = rr.randf_range(0.0, 0.004)
	_rest_lift["L"] = rr.randf_range(0.0, 0.004)
	_head_share = rng.randf_range(0.62, 0.84)
	_guard_side = "L" if rng.randf() < 0.7 else "R"
	rest_kind = REST_KINDS[rng.randi() % 3]
	_rest_next = rng.randf_range(4.0, 14.0)
	set_temperament(Temperament.for_person(String(avatar.get_meta("person", "")), rng))
	_breath_ph = rng.randf()
	_sigh_next = rng.randf_range(12.0, 40.0)
	_shift_next = rng.randf_range(2.0, 8.0)
	_tap_next = rng.randf_range(3.0, 12.0)
	_set_layers(avatar)
	_has_lift = rig.has_method("set_finger_lift")
	seated = p_seated
	rig.set_stance(seated)
	for s in ["Left", "Right"]:
		var b: Node3D = rig.bone(s + "UpperArm")
		_shoulder_base[s] = b.position
	for k in MOODS[0]:
		_p[k] = MOODS[0][k]
	_blink_next = rng.randf_range(1.5, 4.5)
	if seated and use_mocap and rig.has_method("has_mocap") and MocapLayer.available():
		mocap = MocapLayer.new()
		if mocap.setup(String(avatar.get_meta("frame", "m")), rng.randi()):
			mocap.fidget_scale = _tp["fidget"]
			add_child(mocap)
		else:
			mocap.free()
			mocap = null
	if avatar.get_meta("creator_body", false):
		rig.measure_curl_rest()
		guard.fine = true
	_apply_rest()
	if seated:
		rig.set_hips(rig.dims["hips_seated"], SEAT_HIPS_Z)
	_update(0.0)
	# BoneAttachments (bv. de hoed) staan na het toevoegen aan de boom nog op de ruststand tot het volgende beeld;
	# zet ze meteen op de stand die de rig nu echt heeft.
	if rig.get("skel") != null and rig.get("_sg") != null:
		var sg = rig._sg
		for c in rig.skel.get_children():
			if c is BoneAttachment3D and c.bone_idx >= 0 and c.bone_idx < sg.size() and sg[c.bone_idx] != null:
				c.transform = sg[c.bone_idx]

## Zuiver procedureel (zonder mocap), bv. voor tests.
func disable_mocap() -> void:
	if mocap != null:
		mocap.queue_free()
		remove_child(mocap)
		mocap = null
	rig.mocap = {}
	_apply_rest()

## Temperament (Temperament.CONFIDENT/NERVOUS/RELAXED): tempo, houding, ademhaling, blik, friemelen.
func set_temperament(t: int) -> void:
	temper = clampi(t, 0, Temperament.PROFILES.size() - 1)
	_tp = Temperament.profile(temper)
	_tilt = float(_tp["tilt"]) * (1.0 if rng.randf() < 0.5 else -1.0)
	if mocap != null:
		mocap.fidget_scale = float(_tp["fidget"]) * (1.9 if _folded else 1.0)

## Gefold: de speler doet niet meer mee. Minder grote bewegingen (VT-060), alleen kleine blikken als friemel
## (VT-047): de hand gaat niet hoog naar keel/haar tijdens het openen van de flop.
func set_folded(on: bool) -> void:
	_folded = on
	_quiet = 1.0 if (on or quiet_mode) else 0.0
	if mocap != null:
		mocap.set_allowed(["look"] if (on and not quiet_mode) else [])
		mocap.fidget_scale = float(_tp["fidget"]) * (1.9 if on else 1.0)
	if on:
		hush_fidget(2.2)

## PKR-stille rust (WP3): wachten/meekijken = zitten, ademen (borst/schouders ±0,5 gr), knipperen en blik.
## Geen random idles, friemels, drinken, trucs of hoofdrollen: beweging alleen door events of een expliciete emote.
## De mocap-idle-planner staat uit; de Actor gebruikt voor de stille laag zijn eigen RNG (_qrng), zodat de
## bestaande seeds (rng-reeks) precies hetzelfde blijven.
func set_quiet(on: bool) -> void:
	if quiet_mode == on:
		return
	quiet_mode = on
	_quiet = 1.0 if (on or _folded) else 0.0
	if mocap != null:
		mocap.set_quiet(on)
	if on:
		# lopende random friemels stoppen; de rust gaat naar de vaste tafelrandhouding (tenzij een gekozen houding/)
		# aankomsthouding vastligt)
		interrupt_idle()
		if posture == "" and not _arrival_hold and rest_kind != "rail":
			_switch_rest("rail")
		_rest_next = 1.0e9
		_shift_target = Vector2.ZERO
		_foot_cur = 0.0
		_tap_w = 0.0
		if "leg_tap" in rig:
			rig.leg_tap["Left"] = 0.0
			rig.leg_tap["Right"] = 0.0
		if _has_lift and rig != null:
			rig.set_finger_lift("R", [0.0, 0.0, 0.0, 0.0])
			rig.set_finger_lift("L", [0.0, 0.0, 0.0, 0.0])
	else:
		_rest_next = _t + 12.0

## Eigen beurt (PKR): 6-8 gr naar voren leunen (doel 0,105 rad) tot de beurt weer voorbij is.
func set_turn_focus(on: bool) -> void:
	_turn_focus = on

func is_quiet() -> bool:
	return quiet_mode

func _rrange(lo: float, hi: float) -> float:
	return (_qrng if quiet_mode else rng).randf_range(lo, hi)

func _rfloat() -> float:
	return (_qrng if quiet_mode else rng).randf()

## Even geen nieuwe mocap-friemel (en een lopende grote clip stoppen): rond handstart, bordkaarten of winst.
func hush_fidget(secs: float) -> void:
	if mocap != null:
		mocap.hush(secs)

## Nieuwe hand: lopende friemel-clip onderbreken zodat de hand teruggaat naar de tafel (VT-046).
func interrupt_idle() -> void:
	if mocap != null:
		mocap.interrupt()

func temperament_name() -> String:
	return Temperament.NAMES[temper]

## Tijd tussen blikwisselingen (voor AvatarDirector): nerveus vaker, zelfverzekerd en ontspannen langer vasthouden.
func glance_scale() -> float:
	return _tp["glance"]

## Kans dat iemand na nieuwe boardkaarten zijn eigen kaarten opnieuw bekijkt.
func recheck_chance() -> float:
	return _tp["recheck"]

## Seconden tot het volgende slokje (voor AvatarDirector).
func drink_interval() -> float:
	var r: Array = _tp["drink"]
	return rng.randf_range(r[0], r[1])

func _tempo() -> float:
	return _tempo_bias * float(_tp["tempo"])

## Vloeiende ruis (-1..1) per kanaal: onregelmatig en nooit precies herhalend, anders dan een sinus.
func _n(rate: float, ch: int) -> float:
	return _noise.get_noise_2d(_t * rate + float(ch) * 13.7, float(ch) * 41.3 + 3.1)

## Personages op een eigen renderlaag (naast laag 1), zodat de contactschaduwen niet op henzelf vallen.
func _set_layers(n: Node) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = AVATAR_LAYER | int(n.get_meta("extra_layers", 0))
	for c in n.get_children():
		_set_layers(c)

## Tafelrand per stoel: afstanden langs -Z voor x = -0.6 .. 0.6 (13 waarden), zie table_view.gd.
func set_rim(samples: PackedFloat32Array) -> void:
	rim = samples
	if samples.size() > 6:
		reach = samples[6]
	_apply_rest()
	if seated and _shadows.is_empty():
		_make_shadows()

# ------------------------------------------------------------------ contactschaduwen

## Zachte ronde vlek (wit met alfa, de decal kleurt hem zwart).
static func _blob() -> Texture2D:
	if _blob_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_blob_tex = t
	return _blob_tex

## Contactschaduwen: onder de onderarmen/handen (op de rand en het vilt) en onder de stoel (op het dek). Echte
## schaduwen van de zon en lampen zijn te zacht of te ver weg om dat contact te tonen; zonder dit lijken armen en
## stoelen te zweven. Niet op Laag (Graphics.current 0).
func _make_shadows() -> void:
	if Graphics.current <= 0 or OS.get_environment("VT_NO_CONTACT") != "":
		return
	for k in ["R", "L", "chair"]:
		var d := Decal.new()
		d.name = "ContactShadow" + k
		d.texture_albedo = _blob()
		d.modulate = Color(0, 0, 0, 0.0)
		d.albedo_mix = 1.0
		d.cull_mask = 0xFFFFF & ~AVATAR_LAYER
		d.upper_fade = 0.35
		d.lower_fade = 0.35
		d.distance_fade_enabled = true
		d.distance_fade_begin = 9.0
		d.distance_fade_length = 3.0
		add_child(d)
		_shadows[k] = d
	var ch: Decal = _shadows["chair"]
	ch.size = Vector3(0.9, 0.04, 0.9)
	ch.position = Vector3(0.0, -0.009, 0.1)   # bovenkant 0,011: het dek en het kleed, niet de messing voetplaat
	ch.modulate = Color(0, 0, 0, 0.75)
	ch.lower_fade = 0.1
	ch.upper_fade = 1.0

## Volgt de onderarmen: een langwerpige vlek onder pols en onderarm, sterker naarmate de arm dichter op het
## oppervlak ligt.
func _update_shadows() -> void:
	if _shadows.is_empty():
		return
	for side in ["R", "L"]:
		var d: Decal = _shadows[side]
		var pre := "Left" if side == "L" else "Right"
		var wrist: Vector3 = local_xf(rig.bone(pre + "Hand")).origin
		var elbow: Vector3 = local_xf(rig.bone(pre + "LowerArm")).origin
		var dir := Vector3(wrist.x - elbow.x, 0.0, wrist.z - elbow.z)
		if dir.length() < 0.02:
			dir = Vector3.FORWARD
		dir = dir.normalized()
		# van halverwege de onderarm tot iets voorbij de pols (handpalm)
		var a := elbow.lerp(wrist, 0.45)
		var b := wrist + dir * 0.09
		var c := (a + b) * 0.5
		var surf := table_surface(c.x, -c.z)
		if surf < 0.0:
			surf = table_surface(b.x, -b.z)
		var h := minf(wrist.y, a.y) - surf
		var alpha := 0.0 if surf < 0.0 else 0.78 * (1.0 - smoothstep(0.04, 0.2, h))
		d.visible = alpha > 0.01
		if not d.visible:
			continue
		d.modulate = Color(0, 0, 0, alpha)
		var ln := maxf(Vector2(b.x - a.x, b.z - a.z).length(), 0.08) + 0.08
		d.size = Vector3(0.15 + h * 0.35, 0.24, ln + 0.04 + h * 0.35)
		d.basis = Basis(Vector3.UP, atan2(-dir.x, -dir.z))
		d.position = Vector3(c.x, surf + 0.02, c.z)

## Welke kanten een buur hebben (review R2-043): aan die zijde blijft de hand binnen de eigen speelzone.
func set_neighbor_sides(left: bool, right: bool) -> void:
	neighbor_side["L"] = left
	neighbor_side["R"] = right

## Begrens de zijdelingse reik van een hand: aan een kant met een buur niet voorbij de eigen zone, anders duikt de
## hand in de mouw van de buur (call/fold/bovenaanzicht, review R2-043).
func _reach_limit(side: String, p: Vector3) -> Vector3:
	if not neighbor_side.get(side, false):
		return p
	var lim := 0.20
	if side == "R":
		p.x = minf(p.x, lim)
	else:
		p.x = maxf(p.x, -lim)
	return p

func rim_at(x: float) -> float:
	if rim.size() < 2:
		return reach
	var f := clampf((x + 0.6) / 0.1, 0.0, rim.size() - 1.001)
	var i := int(f)
	return lerpf(rim[i], rim[i + 1], f - i)

## Hoogte van het tafeloppervlak (rand of vilt) op afstand d recht voor de stoel; -1 = buiten de tafel.
func table_surface(x: float, d: float) -> float:
	var u := d - rim_at(x)
	if u < -RAIL_R:
		return -1.0
	if u <= RAIL_R:
		return RAIL_Y + RAIL_FLAT * sqrt(maxf(RAIL_R * RAIL_R - u * u, 0.0))
	return FELT_TOP

## Verschuiving voor een mocap-arm ("tafelruimte"): de mocap is opgenomen met de onderarmen plat op een tafel die
## tegen het lichaam stond (polsen ~0,21 m boven het bekken en ~0,34 m ervoor, ellebogen ~0,13 m ervoor; vrouwen
## dichter bij het lichaam). Aan de pokertafel zit de speler ~20 cm van de rand; de bovenkant van de rand ligt
## ~0,22 m boven het bekken (dezelfde hoogte als in de opname) maar verder naar voren. Armen die in de opname op of
## boven het tafelblad bewogen (onderarmen op tafel, handen gevouwen, friemelen) schuiven daarom als geheel (pols en
## elleboog) naar voren tot de polsen net over de rand liggen: onderarmen op de rand, handen op het vilt.
## Handen op schoot, aan het gezicht of in het haar blijven zoals de mocap ze wil. Niet verder dan de arm
## reikt: dan schuift de arm minder ver (geen gestrekte "zombie-armen"); de romp leunt dan iets voorover (TABLE_LEAN).
func arm_offset(wrist: Vector3, elbow: Vector3, shoulder: Vector3) -> Vector3:
	var pel: Vector3 = rig.bone("Hips").position
	var hy := wrist.y - pel.y
	var w := smoothstep(0.05, 0.12, hy) * (1.0 - smoothstep(0.40, 0.52, hy)) * smoothstep(0.02, 0.12, pel.z - wrist.z)
	if w <= 0.001:
		return Vector3.ZERO
	var rail_top := RAIL_Y + RAIL_FLAT * RAIL_R
	var lift := maxf(rail_top + WRIST_CLEAR - pel.y - REST_WRIST_H, 0.0)
	var edge := rim_at(wrist.x) - RAIL_R
	var want_d := edge + RAIL_R + TABLE_REACH       # pols net over de bovenkant van de rand (stoelruimte, langs -Z)
	var fwd := maxf(want_d - (-wrist.z), 0.0) * (1.0 - smoothstep(0.3, 0.45, hy))
	lift *= 1.0 - smoothstep(0.3, 0.46, hy)
	var o := Vector3(0.0, lift, -fwd) * w
	# bereik: niet verder dan ~92% van de armlengte
	var arm: float = rig.dims["upper_len"] + rig.dims["fore_len"]
	var lim := arm * 0.92
	var d0 := shoulder.distance_to(wrist)
	var d1 := shoulder.distance_to(wrist + o)
	if d1 > lim and d1 > d0:
		o *= clampf((lim - d0) / maxf(d1 - d0, 0.001), 0.0, 1.0)
	return o

## Houdt een polsdoel uit de tafel: op de rand/het vilt leggen, of (hand op schoot) naar het lichaam halen.
## settle: een hand die net boven het oppervlak zweeft, komt erop te liggen (contact; voor rustende mocap-handen).
func table_safe(p: Vector3, settle := false) -> Vector3:
	var d := -p.z
	var u := d - rim_at(p.x)
	if u < -RAIL_R - 0.035:
		return p
	var surf := table_surface(p.x, maxf(d, rim_at(p.x) - RAIL_R))
	var need := surf + WRIST_CLEAR
	if p.y >= need:
		if settle and u > -RAIL_R + 0.01:
			var dy := p.y - need
			if dy < SETTLE_H:
				return Vector3(p.x, need + dy * dy / SETTLE_H, p.z)
		return p
	if p.y < TABLE_UNDER + 0.02:
		# hand onder tafelhoogte (schoot): niet onder de tafel door, maar voor de rand blijven
		return Vector3(p.x, p.y, -(rim_at(p.x) - RAIL_R - 0.04))
	# zacht optillen: tot de pols net boven het oppervlak ligt
	return Vector3(p.x, need, p.z)

func set_stance(sit: bool) -> void:
	seated = sit
	rig.set_stance(sit)
	if sit:
		rig.set_hips(rig.dims["hips_seated"], SEAT_HIPS_Z)
	_apply_rest()

## Stoelpositie: afstand tot de tafelrand bepaalt waar de handen rusten.
func set_reach(dist: float) -> void:
	reach = dist
	_apply_rest()

func rest_target(side: String) -> Vector3:
	var sg := -1.0 if side == "L" else 1.0
	if seated:
		var d := clampf(rim_at(sg * 0.19) + 0.03, 0.2, 0.6)
		return Vector3(sg * 0.19, table_surface(sg * 0.19, d) + WRIST_CLEAR, -d)
	# staand: armen langs het lichaam
	var sy: float = rig.dims["hips_standing"] + rig.dims["shoulder_y"]
	return Vector3(sg * (rig.dims["shoulder"] + rig.dims.get("stand_out", 0.035)), sy - rig.dims.get("stand_drop", 0.5), rig.dims.get("stand_z", 0.025))

func _apply_rest() -> void:
	if _g_tween != null:
		_g_tween.kill()
	hand_r = rest_target("R")
	hand_l = rest_target("L")
	var pr := 0.92 if seated else 0.1
	pron_r = pr
	pron_l = pr
	flex_r = 0.0
	flex_l = 0.0
	arm_w_r = 1.0
	arm_w_l = 1.0
	lean_add = 0.0
	roll_add = 0.0
	spine_yaw_add = 0.0
	head_nod = 0.0
	head_shake = 0.0
	smile_add = 0.0
	rig.set_hand_pose("R", "relaxed")
	rig.set_hand_pose("L", "relaxed")
	_remove_chip()
	if _glass_hold:
		_release_glass()

# ------------------------------------------------------------------ van tafel weglopen (zie avatar_leave.gd)

var leaving := false
var rise := 0.0                  # 0 zit, 1 staat
var stride := 0.0                # 0 stil, 1 loopt
var walked := 0.0                # gelopen afstand (m), bepaalt de passen
var leave_from := {}             # kant -> pols bij het begin
var leave_feet := {}             # "Left"/"Right" -> enkel bij het begin

func begin_leave() -> void:
	_apply_rest()
	finish_events()
	if _w_tween != null and _w_tween.is_valid():
		_w_tween.kill()
	if mocap != null:
		mocap.suspended = true
		mocap.stop_fidget()
	leave_from = _eff.duplicate()
	leave_feet = rig.ankles()
	rise = 0.0
	stride = 0.0
	walked = 0.0
	leaving = true
	rig.leg_solver = AvatarLeave.legs.bind(self)

func end_leave() -> void:
	leaving = false
	rise = 0.0
	stride = 0.0
	gw_r = 0.0
	gw_l = 0.0
	rig.leg_solver = Callable()
	if mocap != null:
		mocap.suspended = false
	set_stance(true)

# ------------------------------------------------------------------ stemming, blik, glow

func set_mood(m: int, hold_seconds := -1.0) -> void:
	if not Social.mood_ok(m):
		return
	mood = m
	_mood_until = _t + hold_seconds if hold_seconds > 0.0 else -1.0

## Stemming die na `secs` terugvalt op de basisstemming.
func set_temp_mood(m: int, secs: float) -> void:
	set_mood(m, secs)

func set_base_mood(m: int) -> void:
	_mood_base = m
	if _mood_until < 0.0:
		mood = m

## Ergens naar kijken, `secs` lang. prio: 0 rondkijken, 1 spelgebeurtenis (standaard), 2 winnaar/showdown,
## 3 eigen gebaar (kijken waar de hand heen gaat). Een lagere prioriteit onderbreekt een lopende hogere blik niet.
## body: hoeveel de romp meedraait (0,34 normaal; uitzicht verder).
func look_at_point(world_pos: Vector3, secs := 1.6, prio := 1, body := 0.34) -> void:
	if _gaze_on and _t < _gaze_until and prio < _gaze_prio:
		return
	# een grote blikwissel (zie _update): ogen springen eerst, het hoofd volgt iets later, vaak met een knipper
	_gaze_switch = true
	_gaze_target = world_pos
	_gaze_on = true
	_gaze_until = _t + secs
	_gaze_prio = prio
	_gaze_body = body

## Later ergens naar kijken (reactietijd: niet iedereen draait tegelijk zijn hoofd).
func look_later(world_pos: Vector3, secs: float, delay: float, prio := 1) -> void:
	if delay <= 0.0:
		look_at_point(world_pos, secs, prio)
		return
	_gaze_queue.append([_t + delay, world_pos, secs, prio])

func look_free() -> void:
	_gaze_on = false
	_gaze_queue.clear()

## Wat iemand nu bekijkt (wereldruimte), of null als hij vrij voor zich uit kijkt.
func gaze_target():
	return _gaze_target if _gaze_on else null

## Tell-tempo: het eerstvolgende gebaar (bv. inzetten) is zoveel sneller (>1) of bedachtzamer (<1).
func next_gesture_speed(s: float) -> void:
	_next_speed = clampf(s, 0.6, 1.6)

## Rust in het lijf (tell): -1 onrustig .. 1 stil, `secs` lang; zakt daarna terug naar 0. Stil = minder friemelen en
## tikken, trager knipperen; onrustig = vaker friemelen, sneller knipperen, iets sneller ademen.
func set_calm(v: float, secs: float) -> void:
	_calm_goal = clampf(v, -1.0, 1.0)
	_calm_until = _t + secs

func calm() -> float:
	return _calm

func set_rest_gaze(world_pos: Vector3) -> void:
	_rest_gaze = world_pos
	_rest_gaze_on = true

func set_active(on: bool) -> void:
	_glow_target = 0.5 if on else 0.0

# ------------------------------------------------------------------ gebaren (tweens op de handdoelen)

var _w_tween: Tween
var elbow_pole := Vector3(0.6, -0.8, 0.4)     # richting van de ellebogen tijdens een gebaar (x = naar buiten)
var elbow_hold := 1.0                          # > 1: die richting al (en nog) bij een klein gebaargewicht

## Nieuw gebaar. `arms`: welke armen het gebaar overneemt van de mocap ("R", "L" of "RL").
func _new_gesture(arms := "R") -> Tween:
	finish_events()
	Social.ended(self)
	_emote_gesture = false
	guard.chips_ok = false
	_remove_chip()
	if _g_tween != null and _g_tween.is_valid():
		_g_tween.kill()
	_drinking = false
	if _glass_hold:
		_release_glass(true)      # VT-128: een nieuwe actie zet het glas kort en zacht terug, zonder de beurt te blokkeren
	if mocap != null:
		mocap.suspended = true
		mocap.stop_fidget()
		# het gebaar begint waar de hand nu echt is en neemt de arm zacht over
		if _w_tween != null and _w_tween.is_valid():
			_w_tween.kill()
		# alleen een tween als er een arm over te nemen is: een lege tween geeft "Tween started with no Tweeners"
		# (gebaren zonder armen: knikken, hoofdschudden, verloren)
		_w_tween = null
		# je eigen andere arm was nog bezig (kaarten kijken): die gaat nu uit beeld in plaats van te blijven hangen
		var idle := ""
		if first_person:
			idle = ("R" if gw_r > 0.0 and not arms.contains("R") else "") + ("L" if gw_l > 0.0 and not arms.contains("L") else "")
		if arms + idle != "":
			_w_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT).set_parallel(true)
		if idle.contains("R"):
			_w_tween.tween_property(self, "gw_r", 0.0, 0.28)
		if idle.contains("L"):
			_w_tween.tween_property(self, "gw_l", 0.0, 0.28)
		if arms.contains("R"):
			if gw_r < 0.05:
				hand_r = _eff["R"]
			_w_tween.tween_property(self, "gw_r", 1.0, 0.28)
		if arms.contains("L"):
			if gw_l < 0.05:
				hand_l = _eff["L"]
			_w_tween.tween_property(self, "gw_l", 1.0, 0.28)
	_g_tween = create_tween()
	# stemming bepaalt het tempo: nerveus sneller, verveeld/teleurgesteld trager (half zo sterk als bij de idles);
	# een tell (AvatarDirector) kan het eerstvolgende gebaar sneller of bedachtzamer maken
	last_gesture_speed = lerpf(1.0, MOOD_TEMPO[clampi(mood, 0, MOOD_TEMPO.size() - 1)], 0.5) * sqrt(_tempo()) * _next_speed * own_speed
	_g_tween.set_speed_scale(last_gesture_speed)
	_next_speed = 1.0
	_g_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return _g_tween

func _ev(kind: String) -> void:
	_must.erase(kind)
	gesture_event.emit(kind)

## Wordt een gebaar afgebroken, dan toch melden wat er nog moest gebeuren (fiches loslaten, kaart neerleggen): anders
## blijven fiches en bedrag aan de hand hangen.
func finish_events() -> void:
	while not _must.is_empty():
		_ev(_must[0])

## Is dit personage met de handen bezig (gebaar of fiches vast)?
func hands_busy() -> bool:
	return maxf(gw_r, gw_l) > 0.01 or not _must.is_empty()

func _finish_to_rest(tw: Tween, dur := 0.4) -> void:
	tw.tween_callback(func(): rig.set_hand_pose("R", "relaxed"); rig.set_hand_pose("L", "relaxed"); _remove_chip())
	if first_person:
		dur *= 0.6      # je eigen arm gaat meteen weer uit beeld
	if mocap != null:
		# terug naar de mocap-houding: het gebaargewicht zakt weg, de hand glijdt naar waar de mocap hem wil
		dur *= 1.5
		tw.tween_property(self, "gw_r", 0.0, dur)
		tw.parallel().tween_property(self, "gw_l", 0.0, dur)
	else:
		tw.tween_property(self, "hand_r", rest_target("R"), dur)
		tw.parallel().tween_property(self, "hand_l", rest_target("L"), dur)
	tw.parallel().tween_property(self, "pron_r", 0.92 if seated else 0.1, dur)
	tw.parallel().tween_property(self, "pron_l", 0.92 if seated else 0.1, dur)
	tw.parallel().tween_property(self, "lean_add", 0.0, dur)
	tw.parallel().tween_property(self, "roll_add", 0.0, dur)
	tw.parallel().tween_property(self, "spine_yaw_add", 0.0, dur)
	tw.parallel().tween_property(self, "head_nod", 0.0, dur)
	tw.parallel().tween_property(self, "head_shake", 0.0, dur)
	tw.parallel().tween_property(self, "smile_add", 0.0, dur)
	tw.parallel().tween_property(self, "jaw_add", 0.0, dur)
	tw.parallel().tween_property(self, "flex_r", 0.0, dur)
	tw.parallel().tween_property(self, "flex_l", 0.0, dur)
	if mocap != null:
		tw.tween_callback(func(): mocap.suspended = false)

## Kaarten bekijken: rechterhand pakt de binnenhoek van het kaartpaar (duim en wijsvinger erop), tilt de hoek
## op, de andere hand schermt af (VT-043). card_local = midden van de kaarten in avatar-ruimte.
func gesture_peek(card_local: Vector3) -> void:
	var c := Vector3(card_local.x, felt_y, card_local.z)
	# binnenhoek van de rechterkaart, dicht bij de speler: daar ligt de vingertop op het contactpunt
	var corner := c + Vector3(0.028, 0.0, 0.044)
	var wr := corner + Vector3(0.032, 0.015, 0.16)
	var tw := _new_gesture("RL")
	_glance_local(c, 2.2)
	tw.tween_property(self, "hand_r", wr, 0.45)
	tw.parallel().tween_property(self, "hand_l", c + Vector3(-0.085, 0.06, 0.13), 0.5)
	tw.parallel().tween_property(self, "pron_l", 0.15, 0.5)
	tw.parallel().tween_property(self, "flex_l", -1.0, 0.5)
	tw.parallel().tween_property(self, "lean_add", 0.12, 0.5)
	tw.parallel().tween_property(self, "pron_r", 0.9, 0.45)
	tw.parallel().tween_property(self, "flex_r", -1.2, 0.45)
	tw.tween_callback(func(): rig.set_hand_pose("L", "open"); rig.set_hand_pose("R", "grip"); _must = ["peek_drop"]; _ev("peek_lift"))
	tw.tween_property(self, "hand_r", wr + Vector3(0.0, 0.02, -0.012), 0.35)
	tw.parallel().tween_property(self, "hand_l", c + Vector3(-0.075, 0.07, 0.12), 0.35)
	tw.parallel().tween_property(self, "pron_r", 0.85, 0.35)
	tw.parallel().tween_property(self, "flex_r", -1.25, 0.35)
	tw.parallel().tween_property(self, "head_nod", 0.12, 0.35)
	tw.tween_interval(0.9)
	tw.tween_callback(func(): _ev("peek_drop"))
	tw.tween_property(self, "hand_r", wr + Vector3(0.0, 0.012, 0.0), 0.3)
	tw.parallel().tween_property(self, "hand_l", c + Vector3(-0.09, 0.03, 0.14), 0.3)
	_finish_to_rest(tw, 0.45)

## Kleine vingerfriemel van een rustende hand: hand licht van tafel, vingers krullen/tikken even, dan terug.
## Geen spelgebaar (geen events of fiches); voor het idle-leven (avatar_idle.gd, soort "fingers").
func _set_fingers(side: String, v: float) -> void:
	if _has_lift:
		rig.set_finger_lift(side, [v, v, v, v])

func gesture_hand_fidget() -> bool:
	if quiet_mode:
		return false
	if not seated or mocap == null or maxf(gw_r, gw_l) > 0.01 or _glass_hold or not _has_lift:
		return false
	var side := _hand_pref if rng.randf() < 0.72 else ("L" if _hand_pref == "R" else "R")
	var hp := "hand_r" if side == "R" else "hand_l"
	var pp := "pron_r" if side == "R" else "pron_l"
	var base: Vector3 = _eff[side]
	var tw := _new_gesture(side)
	tw.tween_property(self, hp, base + Vector3(0.0, 0.022, 0.015), 0.34)
	tw.parallel().tween_property(self, pp, 0.74, 0.34)
	tw.tween_callback(func(): _set_fingers(side, 0.45))
	for k in 2:
		tw.tween_interval(0.17)
		tw.tween_callback(func(): _set_fingers(side, 0.0))
		tw.tween_interval(0.14)
		tw.tween_callback(func(): _set_fingers(side, 0.38))
	tw.tween_interval(0.12)
	tw.tween_callback(func(): _set_fingers(side, 0.0))
	tw.tween_property(self, hp, base, 0.32)
	tw.parallel().tween_property(self, pp, 0.92, 0.32)
	_finish_to_rest(tw, 0.35)
	return true

## Fold: kaarten naar de dealer schuiven en daarna achterover leunen. De officiële actie (fold_push) is voor
## iedereen gelijk; de reactie erna hangt af van stemming en karakter (VT-131): ontspannen opent de vingers
## losjes, geprikkeld trekt de hand kort terug, opgewekt knikt/glimlacht naar de buur, teleurgesteld zakt
## langzaam weg. Zo vertelt dezelfde fold iets over de speler.
func gesture_fold(card_local: Vector3) -> void:
	var c := Vector3(card_local.x, felt_y, card_local.z)
	var side := _arm_side("R")
	var hp := "hand_r" if side == "R" else "hand_l"
	var fp := "flex_r" if side == "R" else "flex_l"
	var pp := "pron_r" if side == "R" else "pron_l"
	# R2-073: de niet-spelende arm neemt het gebaar over ("RL") en blijft als steun op de rail liggen in plaats van
	# de mocap te volgen; anders komen bij een fold twee armen tegelijk los (VT-062). De speelarm schuift de kaarten
	# kort weg, de andere hand blijft op zijn eigen rustplek aan de buitenkant.
	var other := "L" if side == "R" else "R"
	var oh := "hand_l" if other == "L" else "hand_r"
	var op := "pron_l" if other == "L" else "pron_r"
	var of := "flex_l" if other == "L" else "flex_r"
	var other_rail: Vector3 = rest_target(other)      # altijd de rail, ook als de gekozen rustvorm 'lap' of 'cards' is
	var tw := _new_gesture("RL")
	rig.set_hand_pose(other, "rest")
	_must = ["fold_push"]
	_glance_local(c, 0.8)
	var fs := String(_style.get("fold", "still"))
	var push_dur := 0.35
	# de officiële fold-actie (kaarten wegschuiven) duurt voor iedereen even lang; de stemming/het karakter zit
	# in de uitloop erna, niet in het moment dat de kaarten de hand verlaten (VT-131)
	tw.set_speed_scale(sqrt(_tempo()) * own_speed)
	tw.tween_property(self, oh, other_rail, 0.35).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, op, 0.92, 0.35)
	tw.parallel().tween_property(self, of, 0.0, 0.35)
	# review C63/C84: hand en pols boven de kaarten (3-4 cm speling) en een korte duw die de kaarten raakt zonder
	# door het vilt of de kaartstapel te strijken
	tw.tween_property(self, hp, c + Vector3(0.0, 0.040, 0.09), push_dur)
	tw.parallel().tween_property(self, "lean_add", 0.08, push_dur)
	tw.tween_callback(func(): rig.set_hand_pose(side, "open"); _ev("fold_push"))
	tw.tween_property(self, hp, c + Vector3(0.0, 0.016, -0.02 if first_person else -0.07), 0.18).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, fp, -0.22, 0.10)
	tw.tween_property(self, fp, 0.0, 0.22)
	var back := 0.25 if first_person else (0.45 if fs == "quick" else (0.85 if fs == "slow" else 0.6))
	tw.tween_interval(back / 6.0)
	tw.tween_property(self, "lean_add", -0.1, back)
	tw.parallel().tween_property(self, hp, c + Vector3(0.02, 0.05, 0.12), back)
	tw.parallel().tween_property(self, pp, 0.92, back)
	# stemming/karakter na het wegschuiven (zelfde moment, verschillende uitloop)
	match mood:
		Social.RELAXED:
			tw.parallel().tween_property(self, "smile_add", 0.08, back)
			tw.parallel().tween_property(self, "head_nod", 0.05, back)
		Social.CONFIDENT:
			tw.parallel().tween_property(self, "smile_add", 0.22, back)
			tw.parallel().tween_property(self, "head_nod", -0.06, back)
			if not first_person and avatar.is_inside_tree():
				var look_side := 1.0 if rng.randf() < 0.5 else -1.0
				look_later(avatar.to_global(Vector3(look_side * 0.55, 1.18, -0.35)), 1.0, back * 0.5, 1)
		Social.IRRITATED:
			tw.parallel().tween_property(self, "smile_add", -0.3, back * 0.6)
			tw.parallel().tween_property(self, "head_shake", 0.12, back * 0.5)
		Social.DISAPPOINTED:
			tw.parallel().tween_property(self, "smile_add", -0.35, back)
			tw.parallel().tween_property(self, "head_nod", 0.1, back)
		_:
			tw.parallel().tween_property(self, "smile_add", -0.1, back)
	# na folden even ontspannen: schouders zakken, houding mag zo meteen een nieuwe rusthouding kiezen
	_rest_next = minf(_rest_next, _t + rng.randf_range(0.6, 1.6))
	_finish_to_rest(tw, 0.55)

## Inzetten: hand naar de stapel, fiches aftellen (duim laat ze klikken), naar voren schuiven.
## Per personage: Bruno/Henri lijnen eerst de stapel uit (VT-055); Isa telt kort en precies.
func gesture_bet(stack_local: Vector3, bet_local: Vector3) -> void:
	var s := Vector3(stack_local.x, felt_y, stack_local.z + 0.07)
	var b := Vector3(bet_local.x, felt_y, bet_local.z + 0.05)
	var side := _arm_side("R")
	var hp := "hand_r" if side == "R" else "hand_l"
	var pp := "pron_r" if side == "R" else "pron_l"
	var tw := _new_gesture(side)
	guard.chips_ok = true
	_must = ["chips_grab", "chips_release"]
	# review C62: de hand komt boven de bovenste fiche uit (niet erin); de stapelhoogte komt uit stack_cols
	var lift := _stack_top_lift() + 0.02
	var over := s + Vector3(0.0, lift, 0.0)
	_glance_local(s, 0.7)
	# tweede blik (naar de inzet) via de blikwachtrij, zodat hij netjes stopt als een nieuwe blik voorrang krijgt
	if avatar.is_inside_tree():
		look_later(avatar.to_global(b), 0.9, 0.45, 3)
	if bool(_style.get("bet_align", false)) and not first_person:
		# eerst de eigen stapel netjes uitlijnen: twee korte tikjes tegen de zijkant
		tw.tween_callback(func(): rig.set_hand_pose(side, "cup"))
		tw.tween_property(self, hp, over + Vector3(0.065, 0.045, 0.0), 0.26)
		tw.parallel().tween_property(self, pp, 0.4, 0.26)
		for k in 2:
			tw.tween_property(self, hp, over + Vector3(0.045, 0.035, 0.0), 0.1).set_ease(Tween.EASE_IN)
			tw.tween_callback(func(): _ev("chip_fiddle"))
			tw.tween_property(self, hp, over + Vector3(0.065, 0.04, 0.0), 0.13)
		tw.tween_property(self, hp, over + Vector3(0.0, 0.05, 0.0), 0.22)
		tw.parallel().tween_property(self, pp, 0.75, 0.22)
	else:
		tw.tween_property(self, hp, over + Vector3(0.0, 0.05, 0.0), 0.3)
		tw.parallel().tween_property(self, pp, 0.75, 0.3)
	tw.parallel().tween_property(self, "lean_add", 0.07, 0.3)
	tw.parallel().tween_property(self, "head_nod", 0.1, 0.3)
	var n_fid := 1 if String(_style.get("fold", "")) == "quick" else rng.randi_range(1, 2)
	for k in n_fid:
		tw.tween_property(self, hp, over + Vector3(0.0, 0.018, 0.0), 0.1).set_ease(Tween.EASE_IN)
		tw.tween_callback(func(): _ev("chip_fiddle"))
		tw.tween_property(self, hp, over + Vector3(0.0, 0.04, 0.0), 0.12)
	tw.tween_callback(func(): rig.set_hand_pose(side, "grip"); _ev("chips_grab"))
	tw.tween_property(self, hp, over, 0.1)
	tw.parallel().tween_property(self, pp, 0.92, 0.1)
	# fiches in de hand (zie TableView: ze volgen de hand), over het vilt naar voren en neerzetten
	tw.tween_property(self, hp, over + Vector3(0.0, 0.022, -0.04), 0.13).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, hp, b + Vector3(0.0, 0.035, 0.0), 0.3).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(self, "head_nod", 0.0, 0.3)
	tw.tween_property(self, hp, b + Vector3(0.0, 0.012, 0.0), 0.08).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): rig.set_hand_pose(side, "open"); _ev("chips_release"))
	tw.tween_property(self, hp, b + Vector3(0.0, 0.035, 0.05), 0.14).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.08)
	_finish_to_rest(tw, 0.4)

## Call: dezelfde fysieke chipbeweging als een inzet (van eigen stapel, naar voren duwen, hand terug).
## Eigen API zoals in het contract (WP3); bestaande test_r2_contact/rec_visual verwachten de bet-beweging.
func gesture_call(stack_local: Vector3, bet_local: Vector3) -> void:
	gesture_bet(stack_local, bet_local)

## Kijken naar een punt in avatar-ruimte, met `delay` s uitstel (blikvolgorde van win/reveal).
func _look_local_later(p: Vector3, secs: float, delay: float, prio := 2, body := 0.2) -> void:
	var wp: Vector3 = avatar.to_global(p) if avatar != null and avatar.is_inside_tree() else p
	if delay <= 0.0:
		look_at_point(wp, secs, prio, body)
	else:
		look_later(wp, secs, delay, prio)

## Win (PKR, gematigd): eerst naar de eigen kaarten, dan de pot, dan een tegenstander; kleine glimlach/nod.
## Geen grote show (daarvoor zijn de expliciete emote-varianten). Loopt naast het harken (gesture_collect):
## als de handen al met de pot bezig zijn, alleen de blik/reactie zonder de lopende armbeweging te onderbreken.
func gesture_win(cards_local = null, pot_local = null, opp_local = null) -> void:
	if cards_local != null:
		_look_local_later(cards_local, 0.75, 0.0, 2, 0.18)
	if pot_local != null:
		_look_local_later(pot_local, 1.2, 0.8, 2, 0.2)
	if opp_local != null:
		_look_local_later(opp_local, 1.0, 2.05, 2, 0.22)
	if hands_busy():
		# reactie zonder de armen over te nemen (collect/rake loopt door)
		create_tween().tween_property(self, "smile_add", 0.32, 0.4)
		create_tween().tween_property(self, "head_nod", 0.10, 0.3).set_ease(Tween.EASE_OUT)
		return
	var tw := _new_gesture("")
	tw.tween_property(self, "smile_add", 0.32, 0.45)
	tw.parallel().tween_property(self, "head_nod", 0.11, 0.3).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "head_nod", 0.0, 0.35)
	tw.tween_interval(1.0)
	_finish_to_rest(tw, 0.5)

## Reveal/showdown (PKR): kaarten tonen begint bij het kijken ernaar, dan naar de pot/tegenstander;
## gematigde reactie (knikje, lichte glimlach). De kaarten zelf draait de tafel (WP5); dit is de spelerskant.
func gesture_reveal(cards_local = null, pot_local = null, opp_local = null) -> void:
	if cards_local != null:
		_look_local_later(cards_local, 0.8, 0.0, 2, 0.2)
	if pot_local != null:
		_look_local_later(pot_local, 1.1, 0.85, 2, 0.2)
	if opp_local != null:
		_look_local_later(opp_local, 1.0, 2.0, 2, 0.22)
	if hands_busy():
		return
	var tw := _new_gesture("")
	tw.tween_property(self, "lean_add", 0.04, 0.4)
	tw.parallel().tween_property(self, "smile_add", 0.2, 0.4)
	tw.tween_property(self, "head_nod", 0.07, 0.25).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "head_nod", 0.0, 0.3)
	tw.tween_interval(1.0)
	_finish_to_rest(tw, 0.45)

## De vingers van een MetaHuman zijn langer en waaieren verder uit: twee handen naast elkaar staan iets verder uiteen.
func _hand_gap() -> float:
	return 0.035 if avatar.get_meta("creator_body", false) else 0.0

## Hoogte van de eigen fichesstapel boven de polshoogte op het vilt (m): de hand gaat over de bovenste fiche heen,
## niet erdoor (review C62/C74).
func _stack_top_lift() -> float:
	var top := 0.0
	for c in stack_cols:
		top = maxf(top, float(c[2]))
	return maxf(0.0, top - felt_y) if top > 0.0 else 0.0

## All-in: de hele stapel met twee handen naar voren duwen en dan achterover leunen.
func gesture_allin(stack_local: Vector3, bet_local: Vector3) -> void:
	var s := Vector3(stack_local.x, felt_y, stack_local.z + 0.08)
	var b := Vector3(bet_local.x, felt_y, bet_local.z + 0.05)
	var hw := 0.07 + _hand_gap()
	var tw := _new_gesture("RL")
	guard.chips_ok = true
	_must = ["chips_grab", "chips_release"]
	var lift := _stack_top_lift() + 0.015      # review C62: handen over de stapel, niet erdoor
	_glance_local(s, 0.6)
	if avatar.is_inside_tree():
		look_later(avatar.to_global(b), 1.2, 0.4, 3)
	tw.tween_property(self, "hand_r", s + Vector3(0.085, 0.035 + lift, 0.0), 0.35)
	tw.parallel().tween_property(self, "hand_l", s + Vector3(-0.085, 0.035 + lift, 0.0), 0.35)
	tw.parallel().tween_property(self, "lean_add", 0.18, 0.35)
	tw.tween_callback(func(): rig.set_hand_pose("R", "cup"); rig.set_hand_pose("L", "cup"); _ev("chips_grab"))
	tw.tween_interval(0.12)
	tw.tween_property(self, "hand_r", b + Vector3(0.085, 0.03, 0.0), 0.55).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(self, "hand_l", b + Vector3(-0.085, 0.03, 0.0), 0.55)
	tw.parallel().tween_property(self, "lean_add", 0.26, 0.55)
	tw.tween_callback(func(): _ev("chips_release"))
	tw.tween_interval(0.25)
	if first_person:
		_finish_to_rest(tw, 0.4)      # in een keer weg uit beeld
		return
	# terug in de stoel: handen glijden terug, romp leunt achterover, kin omhoog
	var back := 0.8
	tw.tween_property(self, "lean_add", -0.16, back).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "hand_r", s + Vector3(hw + 0.03, 0.03, 0.16), back)
	tw.parallel().tween_property(self, "hand_l", s + Vector3(-hw - 0.03, 0.03, 0.16), back)
	tw.parallel().tween_property(self, "head_nod", -0.08, back)
	tw.tween_interval(0.6)
	_finish_to_rest(tw, 0.6)

## Check: met één tot twee vingertoppen kort op een vrij stuk vilt tikken (R2-075). De wijsvinger (handhouding
## `point`, de andere vingers licht gekruld) raakt de eerste keer binnen 0,12 s het vilt, zodat de tik samenvalt met de
## actie-indicator; daarna volgt nog een korte tweede tik. De andere hand wordt door guard.park op zijn eigen rustplek
## aan de andere kant vastgehouden (niet ernaast/over de vingers).
## Tikplek (pkr-check): de eigen kaarten liggen op d = rim+0,135 (d = afstand recht voor de stoel) en de stapel op
## d = rim+0,095 aan de rechterkant; de rand loopt tot d = rim+0,065. De wijsvinger landt daarom op het open vilt
## vóór de speler net vóórbij de kaarten (d ≈ rim+0,19..0,22, gemeten tip 0,47-0,50 m), buiten de stapel en niet op de
## rail. De hand komt daarbij licht naar voren (lean_add 0,24) zodat ook kortere personages (model 4) het vilt halen
## binnen 0,1 s; pols en hand blijven boven de tafel (contactlaag 0,0 mm op tafel, kaarten en fiches).
func gesture_check() -> void:
	var side := _arm_side(_hand_pref)
	var sg := -1.0 if side == "L" else 1.0
	var x := sg * 0.100
	# de wijsvinger reikt ~0,13 m voor de pols uit naar het vilt; de pols staat net vóór de kaarten op het vilt
	var z_touch := -(rim_at(x) + 0.110)
	# polshoogte: net boven het vilt (de harde tafelvrije correctie vangt de rest op)
	var touch := Vector3(x, felt_y + 0.014, z_touch)
	var over := touch + Vector3(0.0, 0.036, 0.032)
	var _pron := 0.70
	var _flex := -0.65
	var _flex_up := -0.57
	var _lean := 0.24
	var hp := "hand_r" if side == "R" else "hand_l"
	var pp := "pron_r" if side == "R" else "pron_l"
	var fp := "flex_r" if side == "R" else "flex_l"
	var tw := _new_gesture(side)
	_glance_local(Vector3(x, felt_y, z_touch), 1.0)
	rig.set_hand_pose(side, "point")
	# eerste contact <= 0,12 s na de actie, ook als het stemmingstempo het gebaar iets langzamer maakt:
	# de nominale tijd schaalt mee met de tween-snelheid (traag tempo -> kortere nominale tijd, zelfde kloktijd)
	# en de arm neemt het gebaar sneller over (0,28 s -> ~0,08 s), anders is de hand pas na die overgang bij het vilt.
	if _w_tween != null and _w_tween.is_valid():
		_w_tween.set_speed_scale(3.5)
	var sc := maxf(last_gesture_speed, 0.25)
	var t_first := clampf(0.100 * minf(sc, 1.0), 0.02, 0.100)
	var t_up := t_first * 0.62
	var t_down := t_first * 0.38
	tw.tween_property(self, hp, over, t_up).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, pp, _pron, t_up)
	tw.parallel().tween_property(self, fp, _flex_up, t_up)
	tw.parallel().tween_property(self, "lean_add", _lean, t_up)
	tw.parallel().tween_property(self, "roll_add", -sg * 0.04, t_up)
	tw.parallel().tween_property(self, "spine_yaw_add", -sg * 0.03, t_up)
	tw.tween_property(self, hp, touch, t_down).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, fp, _flex, t_down)
	tw.tween_callback(func(): _ev("knock"))
	# vinger even op het vilt, dan opnieuw omhoog en de tweede korte tik (samen ~0,27 s zichtbaar, PKR 0,25-0,4 s)
	tw.tween_interval(0.09)
	tw.tween_property(self, hp, over, 0.11).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, fp, _flex_up, 0.11)
	tw.tween_property(self, hp, touch, 0.07).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, fp, _flex, 0.07)
	tw.tween_callback(func(): _ev("knock"))
	# de vingers rusten even op het vilt en gaan dan terug; de totale duur blijft gelijk aan de oude check, zodat
	# de mocap-klok (en de willekeurige vingerstand in de rust) op hetzelfde moment verder loopt als voorheen
	var hold_tail: float = maxf(0.05, 1.21 - (t_first + 0.09 + 0.11 + 0.07 + 0.13 + 0.48))
	tw.tween_interval(hold_tail)
	tw.tween_property(self, hp, over + Vector3(0.0, 0.012, 0.018), 0.13)
	_finish_to_rest(tw, 0.32)

## Twijfelen: met een paar fiches van de eigen stapel spelen (optillen en laten vallen).
func gesture_fiddle(stack_local: Vector3) -> void:
	var s := Vector3(stack_local.x, felt_y, stack_local.z + 0.06)
	var tw := _new_gesture()
	guard.chips_ok = true
	_glance_local(s, 1.2)
	tw.tween_property(self, "hand_r", s + Vector3(0.0, 0.05, 0.0), 0.4)
	tw.parallel().tween_property(self, "lean_add", 0.05, 0.4)
	tw.parallel().tween_property(self, "pron_r", 0.75, 0.4)
	for k in 2:
		tw.tween_property(self, "hand_r", s + Vector3(0.0, 0.012, 0.0), 0.14).set_ease(Tween.EASE_IN)
		tw.tween_callback(func(): _ev("chip_fiddle"))
		tw.tween_property(self, "hand_r", s + Vector3(0.0, 0.045, 0.0), 0.18)
	tw.tween_interval(0.15)
	_finish_to_rest(tw, 0.45)

# ------------------------------------------------------------------ idle-leven (wachtend; zie AvatarDirector/avatar_idle.gd)

## Fiches netjes stapelen: met een holle hand twee keer tegen de zijkant van de stapel tikken (recht zetten), dan de
## bovenste fiches pakken en er weer netjes op leggen.
func gesture_stack(stack_local: Vector3) -> void:
	var s := Vector3(stack_local.x, felt_y, stack_local.z + 0.05)
	var tw := _new_gesture()
	guard.chips_ok = true
	_glance_local(s, 2.6)
	tw.tween_callback(func(): rig.set_hand_pose("R", "cup"))
	tw.tween_property(self, "hand_r", s + Vector3(0.06, 0.04, 0.0), 0.5)
	tw.parallel().tween_property(self, "lean_add", 0.05, 0.5)
	tw.parallel().tween_property(self, "pron_r", 0.35, 0.5)
	for k in 2:
		tw.tween_property(self, "hand_r", s + Vector3(0.035, 0.03, 0.0), 0.12).set_ease(Tween.EASE_IN)
		tw.tween_callback(func(): _ev("chip_fiddle"))
		tw.tween_property(self, "hand_r", s + Vector3(0.06, 0.035, 0.005), 0.16)
	tw.tween_interval(0.12)
	# bovenste fiches eraf en er weer recht op
	tw.tween_callback(func(): rig.set_hand_pose("R", "grip"))
	tw.tween_property(self, "hand_r", s + Vector3(0.0, 0.06, 0.0), 0.3)
	tw.parallel().tween_property(self, "pron_r", 0.85, 0.3)
	tw.tween_property(self, "hand_r", s + Vector3(0.0, 0.035, 0.0), 0.12).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "hand_r", s + Vector3(0.0, 0.075, 0.01), 0.22)
	tw.tween_interval(0.18)
	tw.tween_property(self, "hand_r", s + Vector3(0.0, 0.04, 0.0), 0.2).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): _ev("chip_fiddle"); rig.set_hand_pose("R", "open"))
	tw.tween_property(self, "hand_r", s + Vector3(0.01, 0.06, 0.05), 0.2)
	_finish_to_rest(tw, 0.5)

## Fiches schudden (riffle): de hand op de stapel, met de vingers een handvol fiches heen en weer laten klikken.
func gesture_riffle(stack_local: Vector3) -> void:
	var s := Vector3(stack_local.x, felt_y, stack_local.z + 0.06)
	var tw := _new_gesture()
	guard.chips_ok = true
	_glance_local(s, 1.0)
	tw.tween_callback(func(): rig.set_hand_pose("R", "grip"))
	tw.tween_property(self, "hand_r", s + Vector3(0.0, 0.045, 0.0), 0.45)
	tw.parallel().tween_property(self, "pron_r", 0.8, 0.45)
	tw.parallel().tween_property(self, "lean_add", 0.03, 0.45)
	var n := rng.randi_range(5, 8)
	for k in n:
		var dx := 0.008 if k % 2 == 0 else -0.008
		tw.tween_property(self, "hand_r", s + Vector3(dx, 0.028, 0.0), 0.11).set_ease(Tween.EASE_IN)
		if k % 2 == 0:
			tw.tween_callback(func(): _ev("chip_fiddle"))
		tw.tween_property(self, "hand_r", s + Vector3(-dx * 0.5, 0.04, 0.0), 0.12)
	tw.tween_interval(0.1)
	_finish_to_rest(tw, 0.45)

## Fiches tellen (VT-134): met duim en wijsvinger één voor één de bovenste fiches van de eigen stapel
## aantikken. Alleen een klein handgebaar; er verandert niets aan de stapel of het bedrag.
func gesture_count(stack_local: Vector3) -> void:
	var s := Vector3(stack_local.x, felt_y, stack_local.z + 0.06)
	var side := _arm_side(_hand_pref)
	var hp := "hand_r" if side == "R" else "hand_l"
	var pp := "pron_r" if side == "R" else "pron_l"
	var sg := 1.0 if side == "R" else -1.0
	var tw := _new_gesture(side)
	guard.chips_ok = true
	_glance_local(s, 2.0)
	tw.tween_callback(func(): rig.set_hand_pose(side, "cup"))
	tw.tween_property(self, hp, s + Vector3(sg * 0.035, 0.045, 0.0), 0.35)
	tw.parallel().tween_property(self, pp, 0.55, 0.35)
	tw.parallel().tween_property(self, "lean_add", 0.04, 0.35)
	for k in 3:
		tw.tween_property(self, hp, s + Vector3(sg * 0.035, 0.018, 0.0), 0.1).set_ease(Tween.EASE_IN)
		tw.tween_callback(func(): _ev("chip_fiddle"))
		tw.tween_property(self, hp, s + Vector3(sg * 0.04, 0.042, 0.0), 0.13)
	tw.tween_interval(0.12)
	_finish_to_rest(tw, 0.4)

## Kleine chiptruc (VT-135): één fiche rolt over de vingers (als de chip-truc-emote, maar kort, aan de eigen
## stapel, buiten de gouden ovaal). De stapel en het aantal fiches blijven gelijk.
func gesture_chip_roll(stack_local: Vector3) -> void:
	if maxf(gw_r, gw_l) > 0.01 or _glass_hold:
		return
	# de oude losse fiche-rol is vervangen door de fichetrucs (game/avatar/emotes/tricks.gd): dezelfde truc,
	# maar met de nieuwe TrickPlayer (en geen tweede _chip meer in het spel)
	play_emote(Social.emote_index("chip"), 1)

## Even naar het uitzicht kijken (opzij, naar de horizon), met de romp iets mee; de armen blijven waar ze zijn.
## side: -1 links, 1 rechts.
func look_out(side: float, secs := 4.0) -> void:
	if not is_inside_tree():
		return
	# schuin vooruit naar het uitzicht, op ooghoogte: geen blik over de schouder pal opzij
	var p: Vector3 = global_transform * Vector3(side * 1.9, 1.12 + rng.randf_range(-0.03, 0.08), -2.6)
	look_at_point(p, secs, 1, 0.5)

## Armen verleggen: een andere rusthouding (handen gevouwen, op de rand, op de kaarten, losjes zoals de mocap).
func shift_arms() -> bool:
	if quiet_mode:
		return false      # stille rust: geen willekeurige armverwissELS
	if not seated or maxf(gw_r, gw_l) > 0.01 or posture != "" or _arrival_hold:
		return false
	var opts: Array = []
	for k in REST_KINDS:
		if k != rest_kind and (k != "cards" or cards_local != null):
			opts.append(k)
	if opts.is_empty():
		return false
	_switch_rest(opts[rng.randi() % opts.size()])
	_rest_next = _t + rng.randf_range(10.0, 20.0)
	return true

## Pot binnenhalen (winnaar): beide handen achter de pot (pile_local, avatar-ruimte), dan met gebogen vingers naar
## de eigen stapel harken; de fiches gaan mee (TableView volgt de handen tussen "rake_grab" en "rake_end").
func gesture_collect(pile_local: Vector3, stack_local := Vector3.INF) -> void:
	var p := Vector3(pile_local.x, felt_y, pile_local.z)
	var st: Vector3 = stack_local if stack_local != Vector3.INF else p + Vector3(0, 0, 0.18)
	var e := Vector3(st.x, felt_y, st.z + 0.02)
	var hw := _hand_gap()
	var tw := _new_gesture("RL")
	guard.chips_ok = true
	_must = ["rake_grab", "rake_end"]
	_glance_local(p, 1.6)
	tw.tween_callback(func(): rig.set_hand_pose("R", "rake"); rig.set_hand_pose("L", "rake"))
	tw.tween_property(self, "hand_r", p + Vector3(0.11 + hw, 0.04, -0.03), 0.3)
	tw.parallel().tween_property(self, "hand_l", p + Vector3(-0.11 - hw, 0.04, -0.03), 0.3)
	tw.parallel().tween_property(self, "pron_r", 0.55, 0.3)
	tw.parallel().tween_property(self, "pron_l", 0.55, 0.3)
	tw.parallel().tween_property(self, "lean_add", 0.16, 0.3)
	tw.parallel().tween_property(self, "smile_add", 0.35, 0.3)
	# handen om de pot heen leggen
	tw.tween_property(self, "hand_r", p + Vector3(0.08 + hw, 0.008, -0.05), 0.12).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, "hand_l", p + Vector3(-0.08 - hw, 0.008, -0.05), 0.12)
	tw.tween_callback(func(): rig.set_hand_pose("R", "cup"); rig.set_hand_pose("L", "cup"); _ev("rake_grab"))
	# de fiches springen nu over op de stapel: de hand aan die kant gaat eerst uit de weg (opzij en omhoog, dan achter de
	# stapel), de andere schuift ze na
	var side := 1.0 if e.x >= p.x else -1.0
	var lead := "hand_r" if side > 0.0 else "hand_l"
	var follow := "hand_l" if side > 0.0 else "hand_r"
	tw.tween_property(self, lead, e + Vector3(side * (0.13 + hw), 0.09, 0.03), 0.22)
	tw.tween_property(self, lead, e + Vector3(side * (0.12 + hw), 0.02, 0.0), 0.23)
	tw.parallel().tween_property(self, follow, p.lerp(e, 0.4) + Vector3(-side * (0.1 + hw), 0.008, -0.02), 0.23).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(self, "lean_add", 0.03, 0.23)
	tw.parallel().tween_property(self, "smile_add", 0.6, 0.23)
	tw.tween_callback(func(): rig.set_hand_pose("R", "open"); rig.set_hand_pose("L", "open"); _ev("rake_end"))
	tw.tween_property(self, lead, e + Vector3(side * (0.13 + hw), 0.03, 0.03), 0.15)
	tw.parallel().tween_property(self, follow, p.lerp(e, 0.5) + Vector3(-side * (0.12 + hw), 0.03, 0.03), 0.15)
	# kort menselijk win-moment naast het harken (VT-056): knikje, glimlach, oogcontact met de buur of niets.
	# Geen extra wachttijd: het loopt parallel met de laatste beweging van de handen.
	var ws := _pick_win_style()
	match ws:
		"nod":
			tw.parallel().tween_property(self, "head_nod", 0.14, 0.35)
			tw.parallel().tween_property(self, "smile_add", 0.45, 0.35)
		"smile":
			tw.parallel().tween_property(self, "smile_add", 0.55, 0.35)
		"look":
			if not first_person and avatar.is_inside_tree():
				var sg2 := 1.0 if rng.randf() < 0.5 else -1.0
				look_later(avatar.to_global(Vector3(sg2 * 0.55, 1.18, -0.35)), 1.1, 0.25, 1)
			tw.parallel().tween_property(self, "smile_add", 0.35, 0.35)
		_:
			tw.parallel().tween_property(self, "smile_add", 0.2, 0.35)
	tw.tween_interval(0.15)
	# review C83: rustiger terug naar de rusthouding, zodat de handen na de knik/glimlach niet blijven hangen
	_finish_to_rest(tw, 0.85)

## Win-moment kiezen: eigen karakter (Temperament.STYLE) met afwisseling, nooit twee keer hetzelfde achter elkaar.
func _pick_win_style() -> String:
	var pref := String(_style.get("win", ""))
	var opts: Array = ["nod", "smile", "look", "none"]
	if pref != "" and opts.has(pref):
		opts.erase(pref)
		opts.push_front(pref)
	# de voorkeur iets vaker, maar varieer
	var pick: String = opts[0] if rng.randf() < 0.45 else opts[rng.randi() % opts.size()]
	if pick == _last_win_style:
		pick = opts[(opts.find(pick) + 1) % opts.size()]
	_last_win_style = pick
	return pick

## Waar fiches in de hand zitten (wereldruimte): onder de vingers, aan de handpalmkant.
func grip_point(side: String) -> Vector3:
	var hand: Node3D = rig.bone("RightHand" if side == "R" else "LeftHand")
	if hand == null or not hand.is_inside_tree():
		return global_position
	var sg := -1.0 if side == "L" else 1.0
	return hand.global_transform * Vector3(-sg * 0.03, -0.08, 0.0)

## Verloren: zucht (borst zakt, schouders omlaag, achterover), kort hoofdschudden, mondhoeken omlaag.
func gesture_lose() -> void:
	var tw := _new_gesture("")
	tw.tween_property(self, "lean_add", 0.06, 0.5).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "head_nod", 0.16, 0.5)
	tw.parallel().tween_property(self, "jaw_add", 0.12, 0.5)
	tw.parallel().tween_property(self, "smile_add", -0.35, 0.5)
	tw.tween_property(self, "lean_add", -0.12, 0.9)
	tw.parallel().tween_property(self, "jaw_add", 0.0, 0.9)
	tw.parallel().tween_property(self, "head_nod", -0.05, 0.9)
	for k in 2:
		tw.tween_property(self, "head_shake", 0.16, 0.22)
		tw.tween_property(self, "head_shake", -0.16, 0.26)
	tw.tween_property(self, "head_shake", 0.0, 0.2)
	tw.tween_interval(0.5)
	_finish_to_rest(tw, 0.7)

## Een slokje uit het eigen glas op het bijzettafeltje: kijken, romp en schouder draaien mee, glas pakken, naar de
## mond, kantelen (hoofd iets achterover), terugzetten op precies dezelfde plek. false als er geen glas is of de
## handen bezig zijn.
const TILT := 0.9

## Onderlip in hoofdruimte (t.o.v. de head_holder). sg: eigen kant van het glas (-1 links, +1 rechts).
static func _lip_off(sg: float) -> Vector3:
	return Vector3(sg * 0.004, -0.078, -0.040)

## Onderlip in avatar-ruimte (volgt het hoofd, ook als het kantelt).
func _lip_local(sg: float) -> Vector3:
	return local_xf(rig.head_holder) * _lip_off(sg)

func gesture_drink() -> bool:
	if not seated or mocap == null or maxf(gw_r, gw_l) > 0.01 or _glass_hold or not _find_glass():
		return false
	var g: Node3D = _glass[0][0]
	var gp: Vector3 = _avatar_local(g.global_position)
	var side := "R" if gp.x >= 0.0 else "L"
	var free := "L" if side == "R" else "R"
	var sg := 1.0 if side == "R" else -1.0
	var pre := "Right" if side == "R" else "Left"
	var sh: Vector3 = local_xf(rig.bone(pre + "UpperArm")).origin
	# glashaogte en dikte: eigen greep per glas (tumbler/highball halverwege de wand, steelglas laag aan kelk/bovenste steel,
	# coupe aan de steel; review R2-052). De rand van het glas is het doel, niet de kelk.
	var gh := 0.1
	var gr := 0.033
	if g is VisualInstance3D:
		var ab: AABB = (g as VisualInstance3D).get_aabb()
		gh = clampf(ab.size.y * g.scale.y, 0.05, 0.3)
		gr = clampf(ab.size.x * 0.5 * g.scale.x, 0.02, 0.055)
	var stemmed := gh > 0.12
	var grip_h := clampf(gh * 0.56, 0.0, 0.135) if stemmed else gh * 0.42
	_glass_h = grip_h
	var rim_off := gh - grip_h
	var grip := gp + Vector3(0, grip_h, 0)
	var to_sh := Vector3(sh.x - grip.x, 0, sh.z - grip.z).normalized()
	var wrist := grip + to_sh * 0.07 + Vector3(0, 0.02, 0)
	# Handdoel van de pols voor een gewenste handpalmplek (de handpalm ligt voorbij de pols, richting tafel).
	var wrist_at := func(palm: Vector3) -> Vector3: return palm + to_sh * 0.07 + Vector3(0, 0.02, 0)
	# lippen: onderlip net onder en iets voor het midden tussen de ogen; het glas staat rechtop voor het gezicht
	var lip: Vector3 = _lip_local(sg)
	# _drink_aim is de handpalm-offset t.o.v. de lippen van dat moment (niet t.o.v. de vaste beginstand van het
	# hoofd): de lippen kantelen/terugdraaien met het hoofd, de verticale glas-offset blijft daarbij rechtop.
	# contact: de bovenrand van het glas (grip + rim_off) raakt de onderlip; de handpalm zit daar rim_off onder.
	# De glasas ligt iets naar de eigen kant van het handpalm-midden, zodat de vingers om de buitenwand sluiten
	# (niet met een vuist onder de bodem). Iets dikkere glazen (tumbler) krijgen zo meer ruimte dan een steelglas.
	var palm_rel0 := Vector3(sg * gr * 0.28, -rim_off, 0.004)
	var pre_off := Vector3(0, -0.022, -0.036)                       # eerst het glas, net voor en onder de lip
	var palm_contact := lip + palm_rel0
	var palm_pre := palm_contact + pre_off
	# tussenpunt aan de buitenkant van de elleboog, aan de eigen kant: het traject gaat niet over de fiches van de buur
	var mid := Vector3(sg * 0.17, sh.y - 0.15, minf(grip.z, lip.z) + 0.17)
	# andere hand: vaste rustplek aan de eigen kant zolang er gedronken wordt (review R2-049)
	var fr: Array = _rest_target(free)
	var hp := "hand_r" if side == "R" else "hand_l"
	var pp := "pron_r" if side == "R" else "pron_l"
	var fhp := "hand_l" if side == "R" else "hand_r"
	var fpp := "pron_l" if side == "R" else "pron_r"
	var tw := _new_gesture("RL")
	_drinking = true
	_drink_side = side
	# de vrije arm gaat naar zijn eigen rustpunt en blijft daar
	tw.tween_property(self, fhp, fr[0], 0.35)
	tw.parallel().tween_property(self, fpp, 0.92, 0.35)
	tw.parallel().tween_callback(func(): rig.set_hand_pose(free, str(fr[2]) if fr.size() > 2 else "relaxed"))
	# kijk niet te ver opzij naar het bijzettafeltje: de mond blijft dan (bijna) op de eigen kant van het lichaam
	# en het glas komt via de eigen kant naar de lippen (review R2-051)
	tw.tween_callback(func(): _glance_local(Vector3(sg * 0.09, gp.y + 0.12, -0.45), 1.4); rig.set_hand_pose(side, "grip"))
	tw.tween_property(self, hp, wrist + to_sh * 0.03 + Vector3(0, 0.06, 0), 0.6)
	tw.parallel().tween_property(self, "roll_add", -sg * 0.1, 0.65)
	tw.parallel().tween_property(self, "spine_yaw_add", -sg * 0.16, 0.65)
	tw.parallel().tween_property(self, pp, 0.0, 0.5)
	tw.tween_property(self, hp, wrist, 0.22).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): _grab_glass(side))
	tw.tween_interval(0.08)
	# via de eigen kant (buiten de elleboog) omhoog naar de mond; romp weer recht
	tw.tween_callback(func(): _glance_local(lip + Vector3(0, -0.04, -0.6), 2.4))
	tw.parallel().tween_property(self, hp, wrist_at.call(mid), 0.42)
	tw.parallel().tween_property(self, "roll_add", 0.0, 0.42)
	tw.parallel().tween_property(self, "spine_yaw_add", 0.0, 0.42)
	tw.parallel().tween_property(self, "lean_add", 0.025, 0.42)
	# De hand volgt de lippen van dít moment: de polsdoel wordt elke tik bijgewerkt (lippen + offset), zodat
	# het glas het hoofd direct volgt als dat terugdraait of kantelt, in plaats van achter een statisch doel aan te
	# lopen (review R2-050/051).
	var seg := func(from_off: Vector3, to_off: Vector3, dur: float, ease_mode: int) -> void:
		tw.tween_method(func(w: float):
			var off: Vector3 = from_off.lerp(to_off, w)
			_drink_aim = off
			set(hp, wrist_at.call(_lip_local(sg) + off)), 0.0, 1.0, dur).set_ease(ease_mode)
	var base_off: Vector3 = palm_rel0
	var pre_abs: Vector3 = base_off + pre_off
	var start_off: Vector3 = pre_abs + Vector3(0, 0.04, 0.06)
	seg.call(start_off, pre_abs, 0.34, Tween.EASE_IN_OUT)
	# kort contact: de rand raakt de onderlip, dan pas kantelt het glas en volgt het hoofd een klein stuk (R2-050)
	seg.call(pre_abs, base_off, 0.16, Tween.EASE_OUT)
	tw.parallel().tween_property(self, "head_nod", -0.045, 0.16)
	tw.tween_callback(func(): _glance_local(lip + Vector3(0, -0.04, -0.6), 1.6))
	var tilt_delta := Vector3(0, rim_off * (1.0 - cos(TILT)), -rim_off * sin(TILT))
	seg.call(base_off, base_off + tilt_delta, 0.45, Tween.EASE_IN_OUT)
	tw.parallel().tween_property(self, "_glass_tilt", TILT, 0.45)
	tw.parallel().tween_property(self, "head_nod", -0.13, 0.45)
	tw.tween_interval(0.35)
	tw.tween_property(self, "jaw_add", 0.06, 0.16)
	tw.parallel().tween_property(self, "head_nod", -0.15, 0.16)
	tw.tween_property(self, "jaw_add", 0.0, 0.22)
	tw.parallel().tween_property(self, "head_nod", -0.13, 0.22)
	tw.tween_interval(0.2)
	tw.tween_property(self, "_glass_tilt", 0.0, 0.35)
	tw.parallel().tween_property(self, "head_nod", 0.025, 0.4)
	seg.call(base_off + tilt_delta, base_off, 0.35, Tween.EASE_IN_OUT)
	tw.tween_interval(0.22)
	# terug via de eigen kant naar de onderzetter (zelfde plek), los en weg (R2-052)
	tw.tween_callback(func(): _drink_aim = Vector3.INF)
	tw.tween_callback(func(): _glance_local(Vector3(sg * 0.09, gp.y + 0.12, -0.45), 1.2))
	tw.tween_property(self, hp, wrist_at.call(mid), 0.38)
	tw.parallel().tween_property(self, "head_nod", 0.0, 0.4)
	tw.tween_property(self, hp, wrist + Vector3(0, 0.045, 0), 0.45)
	tw.parallel().tween_property(self, "roll_add", -sg * 0.1, 0.45)
	tw.parallel().tween_property(self, "spine_yaw_add", -sg * 0.16, 0.45)
	tw.tween_property(self, hp, wrist, 0.18).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): _release_glass(true); rig.set_hand_pose(side, "open"))
	tw.tween_property(self, hp, wrist + to_sh * 0.09 + Vector3(0, 0.05, 0), 0.25)
	_finish_to_rest(tw, 0.55)
	tw.tween_callback(func(): _drinking = false)
	return true

func _avatar_local(world: Vector3) -> Vector3:
	return avatar.to_local(world) if avatar.is_inside_tree() else world

## Ogen (en hoofd) gaan voor de hand uit: eerst kijken waar je naar reikt.
func _glance_local(p: Vector3, secs: float) -> void:
	look_at_point(avatar.to_global(p) if avatar.is_inside_tree() else p, secs, 3)

## Het glas (met drank en ijs) op het bijzettafeltje van de eigen stoel, als dat er is.
func _find_glass() -> bool:
	if not _glass.is_empty():
		return is_instance_valid(_glass[0][0])
	var seat := get_parent()
	var side_t: Node3D = seat.get_node_or_null("SeatSide") if seat != null else null
	if side_t == null or not is_inside_tree():
		return false
	var g: Node3D = side_t.get_node_or_null("Glass")
	if g == null:
		return false
	_glass.append([g, g.transform, Transform3D.IDENTITY])
	for c in side_t.get_children():
		if c == g or not (c is Node3D):
			continue
		var p: Vector3 = (c as Node3D).position
		if Vector2(p.x - g.position.x, p.z - g.position.z).length() < 0.04 and p.y >= g.position.y - 0.001:
			_glass.append([c, c.transform, Transform3D.IDENTITY])
	return true

## Waar de handpalm het glas vasthoudt (wereldruimte), zoals grip_point.
func _palm_world(side: String) -> Vector3:
	return grip_point(side)

func _grab_glass(side: String) -> void:
	if _glass.is_empty() or not is_inside_tree() or not is_instance_valid(_glass[0][0]):
		return
	if _glass_tw != null and _glass_tw.is_valid():
		_glass_tw.kill()          # een nog lopende terugzetbeweging stopt: één glas, geen dubbele beweging
	var g0: Transform3D = (_glass[0][0] as Node3D).global_transform
	# het glas blijft rechtop in de handpalm (alleen _glass_tilt kantelt het); het kleine verschil tussen waar het
	# glas staat en waar de palm is, vloeit in een halve tel weg (geen sprong)
	_glass_up = g0.basis
	_glass_err = (g0.origin + _glass_up * Vector3(0, _glass_h, 0)) - _palm_world(side)
	_glass_t0 = _t
	for e in _glass:
		if is_instance_valid(e[0]):
			e[2] = g0.affine_inverse() * (e[0] as Node3D).global_transform
	_glass_tilt = 0.0
	_glass_hold = true
	_glass_back_until = -1.0
	set_meta("glass_side", side)

## Terugzetten: zacht naar de oorspronkelijke plek op het tafeltje.
func _release_glass(soft := false) -> void:
	_glass_hold = false
	_glass_tilt = 0.0
	_drink_aim = Vector3.INF
	if _glass_tw != null and _glass_tw.is_valid():
		_glass_tw.kill()
		_glass_tw = null
	for e in _glass:
		if not is_instance_valid(e[0]):
			continue
		if soft and is_inside_tree():
			# het glas is nog 0,16 s onderweg en de hand trekt zich daarna nog even terug: zolang telt het
			# glas niet als obstakel voor de hand die het net vast had (geen valse hand_glass-melding)
			_glass_back_until = _t + 0.45
			_glass_tw = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			_glass_tw.tween_property(e[0], "transform", e[1], 0.16)
		else:
			(e[0] as Node3D).transform = e[1]

## Een hand is gereserveerd zolang die het glas draagt (VT-128). Andere handelingen mogen die hand pas vragen
## nadat het glas zacht is teruggezet.
func hand_reserved(side: String) -> bool:
	return _glass_hold and String(get_meta("glass_side", "R")) == side

## Beurt of nieuwe pose terwijl iemand drinkt: het glas gaat kort en zacht terug en de hand is meteen vrij.
## De invoer/actie wordt nooit geblokkeerd en er blijft geen lege hand of tweede glas achter.
func cancel_drink_soft() -> void:
	if not _glass_hold and not _drinking:
		return
	_drinking = false
	_drink_aim = Vector3.INF
	if _glass_hold:
		_release_glass(true)
	if _g_tween != null and _g_tween.is_valid():
		_g_tween.kill()
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_finish_to_rest(tw, 0.28)
	_g_tween = tw

func _update_glass() -> void:
	if not _glass_hold or not is_inside_tree():
		return
	var axis: Vector3 = avatar.global_basis.x.normalized()
	# kantelen om de handpalm; de hand gaat tegelijk omhoog en naar voren (zie gesture_drink), zodat de rand aan de
	# lippen blijft
	var palm := _palm_world(get_meta("glass_side", "R")) + _glass_err * (1.0 - smoothstep(0.0, 0.45, _t - _glass_t0))
	var br := Basis(axis, _glass_tilt) * _glass_up
	var g := Transform3D(br, palm - br * Vector3(0, _glass_h, 0))
	for e in _glass:
		if is_instance_valid(e[0]):
			(e[0] as Node3D).global_transform = g * (e[2] as Transform3D)

# ------------------------------------------------------------------ emotes

func play_emote(e: int, arg = null) -> void:
	# Twee aanroepen: play_emote(e, level) van de emotewiel-groepen en play_emote(e, target_pos) van de
	# regisseur voor een gerichte reactie (VT-057).
	var level := 1
	var target_pos := Vector3.INF
	if arg is Vector3:
		target_pos = arg
	elif arg != null:
		level = int(arg)
	if not Social.emote_ok(e):
		return
	# gerichte reactie (VT-057): ogen en bovenlichaam naar de ontvanger, daarna het gebaar
	var has_tgt := target_pos != Vector3.INF and avatar != null and avatar.is_inside_tree()
	if has_tgt:
		look_at_point(target_pos, 1.8, 3)
		if not first_person:
			var dl: Vector3 = avatar.to_local(target_pos) - Vector3.ZERO
			var yaw := clampf(atan2(-dl.x, -dl.z), -0.28, 0.28)
			spine_yaw_add = yaw * 0.6
	if Social.play(self, e, level):      # nieuwe emotes: game/avatar/emotes/
		return
	if _rest_saved != "" and e != Social.NOD and e != Social.SHAKE:
		return       # handen laag vastgezet (win-shot): geen armgebaren (duim, applaus, ...)
	var tw := _new_gesture("RL" if e == Social.APPLAUD else ("" if e == Social.NOD or e == Social.SHAKE else "R"))
	_emote_gesture = true
	if has_tgt:
		tw.tween_property(self, "spine_yaw_add", spine_yaw_add, 0.3)
	match e:
		Social.NOD:
			tw.tween_property(self, "smile_add", 0.25, 0.2)
			for k in 2:
				tw.tween_property(self, "head_nod", -0.2, 0.2)
				tw.tween_property(self, "head_nod", 0.04, 0.2)
			tw.tween_property(self, "head_nod", 0.0, 0.15)
			tw.tween_interval(0.2)
		Social.THUMB:
			var tgt := Vector3(0.24, table_y + 0.2, -0.34) if seated else Vector3(0.26, 1.15, -0.28)
			tw.tween_callback(func(): rig.set_hand_pose("R", "fist_thumb"))
			tw.tween_property(self, "hand_r", tgt, 0.45)
			tw.parallel().tween_property(self, "pron_r", 0.0, 0.45)
			tw.parallel().tween_property(self, "smile_add", 0.45, 0.45)
			tw.tween_property(self, "hand_r", tgt + Vector3(0, 0.03, 0), 0.18)
			tw.tween_property(self, "hand_r", tgt, 0.18)
			tw.tween_interval(0.9)
		Social.APPLAUD:
			var cy := table_y + 0.17 if seated else 1.12
			var cz := -0.30
			tw.tween_callback(func(): rig.set_hand_pose("R", "open"); rig.set_hand_pose("L", "open"))
			tw.tween_property(self, "hand_r", Vector3(0.11, cy, cz), 0.35)
			tw.parallel().tween_property(self, "hand_l", Vector3(-0.11, cy, cz), 0.35)
			tw.parallel().tween_property(self, "pron_r", 0.0, 0.35)
			tw.parallel().tween_property(self, "pron_l", 0.0, 0.35)
			tw.parallel().tween_property(self, "smile_add", 0.55, 0.35)
			for k in 6:
				tw.tween_property(self, "hand_r", Vector3(0.018, cy, cz), 0.1)
				tw.parallel().tween_property(self, "hand_l", Vector3(-0.018, cy, cz), 0.1)
				tw.tween_property(self, "hand_r", Vector3(0.11, cy, cz), 0.14)
				tw.parallel().tween_property(self, "hand_l", Vector3(-0.11, cy, cz), 0.14)
		Social.SHAKE:
			tw.tween_property(self, "smile_add", -0.4, 0.2)
			for k in 3:
				tw.tween_property(self, "head_shake", 0.34, 0.16)
				tw.tween_property(self, "head_shake", -0.34, 0.2)
			tw.tween_property(self, "head_shake", 0.0, 0.14)
			tw.tween_interval(0.2)
		Social.CHIP_TRICK:
			var tgt2 := Vector3(0.12, table_y + 0.15, -0.31) if seated else Vector3(0.15, 1.08, -0.3)
			tw.tween_property(self, "hand_r", tgt2, 0.5)
			tw.parallel().tween_property(self, "pron_r", 1.0, 0.5)
			tw.parallel().tween_property(self, "lean_add", 0.04, 0.5)
			tw.tween_callback(_start_chip)
			tw.tween_interval(3.4)
			tw.tween_callback(_remove_chip)
	_finish_to_rest(tw, 0.4)

func _start_chip() -> void:
	_remove_chip()
	ChipStack._ensure()
	_chip = MeshInstance3D.new()
	_chip.mesh = ChipStack._mesh
	_chip.material_override = ChipStack._mats[1000]
	_chip.scale = Vector3.ONE * 0.62
	_chip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.bone("RightHand" if _chip_side == "R" else "LeftHand").add_child(_chip)
	_chip_t = 0.0

func _remove_chip() -> void:
	if _chip != null and is_instance_valid(_chip):
		_chip.queue_free()
	_chip = null
	_chip_t = -1.0

func _update_chip(dt: float) -> void:
	if _chip == null:
		return
	_chip_t += dt
	# knokkels van wijsvinger naar pink en terug, per pas een sprongetje (de chip rolt op zijn kant)
	var period := 0.85
	var u := fposmod(_chip_t / period, 2.0)
	var dirn := u if u <= 1.0 else 2.0 - u
	var zk := lerpf(-0.034, 0.034, smoothstep(0.0, 1.0, dirn))
	var hop := 0.006 * absf(sin(dirn * PI * 3.0))
	var r := 0.03 * 0.62
	var sg := 1.0 if _chip_side == "R" else -1.0
	_chip.position = Vector3(sg * (0.011 + r + hop), -0.083, zk)
	_chip.rotation = Vector3.ZERO
	_chip.rotate_object_local(Vector3.UP, -zk / r)

# ------------------------------------------------------------------ rusthoudingen van de handen

## Handen aan tafel tussen de gebaren door (bovenop de mocap, die romp, hoofd en de rest blijft sturen):
##   rail  - onderarmen op de leren rand, handpalmen op het vilt, vingertoppen raken het doek;
##   fold  - links een losse vuist op het vilt, rechts de hand eroverheen;
##   cards - een hand plat op de eigen kaarten (afdekken), de andere op de rand;
##   mocap - de armen van de motion capture zelf (handen ineen, wrijven), op het oppervlak gelegd.
## Om de paar tellen een andere, met een kleine boog van hand naar hand. Tijdens friemel-clips met de armen
## (gezicht, haar, schouders), achterover leunen en gebaren geeft de rusthouding de armen terug.
const REST_KINDS := ["rail", "fold", "cards", "mocap"]
const REST_WEIGHTS := [3.0, 2.0, 3.0, 1.2]
const ARM_FIDGETS := ["touchface", "scratch", "touchhair", "thoughtful", "shrug"]
const HAND_LEN := 0.17            # pols tot vingertoppen (Rocketbox, volwassen)

## Eigen kaarten liggen op het vilt (avatar-ruimte), of null als ze weg zijn (fold, einde hand).
## Aankomst/pre-deal (review C81): houd de handen op de rand (geen kaarthouding of gevouwen handen op een lege tafel).
func hold_arrival_rest(on: bool) -> void:
	if on == _arrival_hold:
		return
	_arrival_hold = on
	if on:
		_switch_rest("rail")
		_rest_next = 1.0e9
	else:
		_rest_next = _t + 12.0      # vaste tijd, geen extra rng-trekking (bestaande seed-volgorde blijft gelijk)

func set_cards(local_center) -> void:
	# stille rust: kaarten op het vilt zijn een blikdoel, geen reden om de handen te verschuiven
	cards_local = local_center
	if posture != "":
		return
	if local_center == null and rest_kind == "cards":
		_switch_rest("rail")
	elif local_center != null and not quiet_mode and rng.randf() < 0.45 and maxf(gw_r, gw_l) < 0.01 and _rest_next < 1.0e8:
		_switch_rest("cards")

## Handen laag (in de schoot) houden en vastzetten, bv. voor de buren van de winnaar in het filmische win-shot: hun
## handen komen dan niet in beeld. `false`: weer de vorige rusthouding, met normale wissels.
var _rest_saved := ""
var reach_max := 0.6             # grootste buiging bij het reiken (rad), zie SeatCam.reach_max
var first_person := false        # OwnBody: alleen de armen zijn te zien, vanuit de ogen van dit personage
var recline := 0.0               # 0..1: ontspannen achterover tegen de leuning (OwnBody in het bovenaanzicht)
var own_speed := 1.0             # vast tempo van de eigen gebaren

## Hand op de dij (vrije hand van een zithouding, of gasten zonder tafel): pols halverwege de dij, vingers naar de knie.
func _lap_target(side: String) -> Array:
	var sg := -1.0 if side == "L" else 1.0
	var hip: Vector3 = rig.bone_root_pos("Bip01 %s Thigh" % side)
	var knee: Vector3 = rig.bone_root_pos("Bip01 %s Calf" % side)
	if knee == Vector3.ZERO:
		knee = hip + Vector3(0, 0, -0.42)
	var along := (knee - hip).normalized()
	var wl2 := hip.lerp(knee, 0.42 + _rest_width * 0.3 + float(_pv.get("leg_spread", 0.0)) * 0.5) + Vector3(-sg * 0.015, 0.085, 0.0)
	var fdir := (along + Vector3(-sg * (0.35 + _rest_turn * 0.5), 0, 0)).normalized()
	fdir = (fdir + Vector3.DOWN * 0.35).normalized()
	var palm2 := (Vector3.DOWN + Vector3(sg * 0.25, 0, 0)).normalized()
	palm2 = (palm2 - fdir * palm2.dot(fdir)).normalized()
	return [wl2, hand_basis(side, fdir, palm2), _rest_pose[side]]

## Doel van een rustende hand in een gekozen zithouding (VT-122/123/124): de steunarm ligt werkelijk op de rand
## (of schuin over de zachte rand, of met beide onderarmen breed), de vrije hand rust op de dij. De steunzijde,
## polshoek en beenstand komen uit de vaste variant van dit personage (VT-129).
func _posture_target(side: String) -> Array:
	var cfg := _posture_live_cfg()
	if cfg.is_empty():
		cfg = Posture.config(rest_kind, _pv)
	var sg := -1.0 if side == "L" else 1.0
	var supp: String = String(cfg.get("support", "R"))
	var kind: String = String(cfg.get("id", "social"))
	var turn: float = float(cfg.get("wrist_turn", 0.0)) + _rest_turn * 0.4
	# kortere armen (de vrouwelijke modellen) krijgen het steunpunt dichter bij de stoel, anders trekt de IK de hand
	# van de rand af; de mouw blijft zo op de rand rusten zonder erin te verdwijnen (VT-130)
	var arm_len: float = float(rig.dims.get("upper_len", 0.29)) + float(rig.dims.get("fore_len", 0.26))
	var rk: float = clampf((arm_len - 0.38) / 0.18, 0.7, 1.0)
	var pull: float = (1.0 - rk) * 0.11
	if kind == "recline" and side == supp:
		# één onderarm laag op de rand, elleboog dichtbij, hand ontspannen op het vilt
		var x := sg * (0.175 + _rest_width * 0.5) * rk
		var a := 0.48 + turn
		var dir := Vector3(-sg * sin(a), 0, -cos(a))
		var r: Array = _lay_hand(side, Vector2(x, -(rim_at(x) + 0.005 - pull)), dir, 0.0, 0.025, 0.0)
		r.append("rest_loose")
		return r
	if kind == "social" and side == supp:
		# de steunonderarm ligt schuin over de zachte rand, de hand naar binnen gedraaid
		var x2 := sg * (0.185 + _rest_width * 0.5) * rk
		var a2 := 0.52 + turn
		var dir2 := Vector3(-sg * sin(a2), 0, -cos(a2))
		var r2: Array = _lay_hand(side, Vector2(x2, -(rim_at(x2) + 0.015 - pull)), dir2, 0.001, 0.025, 0.004)
		r2.append("rest_loose")
		return r2
	if kind == "attentive":
		# brede onderarmsteun: beide onderarmen op de rand, de steunarm iets breder dan de andere
		var x3 := sg * ((0.16 if side == supp else 0.185) + _rest_width * 0.5) * rk
		var a3 := 0.26 + turn
		var dir3 := Vector3(-sg * sin(a3), 0, -cos(a3))
		var r3: Array = _lay_hand(side, Vector2(x3, -(rim_at(x3) + 0.0 - pull)), dir3, _rest_lift[side] * 0.5, 0.025, 0.005)
		r3.append(_rest_pose[side])
		return r3
	# vrije hand van recline/social: rust op de bovenbenen
	return _lap_target(side)

## Kiest de hand waarmee een gebaar werkt: in een gekozen zithouding de vrije hand, zodat de steunarm niet hoeft
## te bewegen (VT-123/126). Zonder gekozen houding de normale voorkeur.
func _arm_side(pref := "R") -> String:
	if posture == "":
		return pref
	var cfg := _posture_live_cfg()
	if cfg.is_empty():
		return pref
	return String(cfg.get("free", "L" if pref == "R" else "R"))

## Ligt deze hand nu als steunhand vast op zijn steunpunt (horizontaal verankerd in tafelcoordinaten)?
## De steunhand van een gekozen houding schuift niet weg voor fiches of de andere hand; de HandGuard mag alleen de
## hoogte (tafelcontact) bijstellen.
func _posture_locked(side: String) -> bool:
	if posture == "" or _rest_w < 0.5 or not _rest_cur.has(side):
		return false
	if _posture_u < 1.0 and not _posture_from.is_empty():
		var old_s: String = String(_posture_from.get("support", ""))
		var new_s: String = String(_posture_to.get("support", ""))
		if side == old_s and old_s != new_s:
			return _posture_u < Posture.STAGE_HAND
		if side == old_s:
			return _posture_u < Posture.STAGE_TRUNK
		if side == new_s:
			return _posture_u >= Posture.STAGE_HAND
		return false
	return side == String(_posture_live_cfg().get("support", ""))

## Kiest een zithouding (review VT-121): "recline", "social" of "attentive". `instant` zet het silhouet direct
## (voor de voorvertoning); anders verloopt de wissel met gewichtverplaatsing (VT-127). `variant` overschrijft
## tijdelijk de vaste steunzijde/polshoek/beenstand (bv. spiegelvariant voor een buitenste stoel, VT-123).
func set_posture(id: String, instant := false, variant = null) -> void:
	var pid: String = Posture.clean(id) if String(id) != "" else ""
	if variant is Dictionary:
		_pv = (variant as Dictionary).duplicate()
		_pv["support"] = "L" if String(_pv.get("support", "R")) == "L" else "R"
	var want := pid
	if want != "" and not Posture.valid(want):
		want = Posture.DEFAULT
	if want == posture and not instant:
		return
	var old_cfg := _posture_live_cfg()
	posture = want
	if posture == "":
		_posture_from = {}
		_posture_to = {}
		_posture_u = 1.0
		_posture_anchor.clear()
		if rest_kind in Posture.IDS:
			_switch_rest("rail")
		return
	_posture_to = Posture.config(posture, _pv)
	if old_cfg.is_empty() or instant or not seated or mocap == null:
		_posture_from = _posture_to.duplicate()
		_posture_u = 1.0
		_posture_anchor.clear()
		rest_kind = posture
		_rest_t = 1.0
		_rest_next = 1.0e9
		_rest_cur.clear()
		return
	_posture_from = old_cfg
	_posture_u = 0.0
	_posture_dur = Posture.DUR / maxf(_posture_speed, 0.25)
	_posture_anchor.clear()
	for s in ["R", "L"]:
		if _rest_cur.has(s):
			_posture_anchor[s] = [_rest_cur[s][0], _rest_cur[s][1]]
		else:
			_posture_anchor[s] = [_eff[s], Basis.IDENTITY]
	rest_kind = posture
	_rest_t = 1.0
	_rest_next = 1.0e9

func get_posture() -> String:
	return posture

## Halve snelheid voor de wissel (VT-127 test) of langzamer in beeld.
func set_posture_speed(s: float) -> void:
	_posture_speed = clampf(s, 0.2, 2.0)

func posture_variant() -> Dictionary:
	return _pv.duplicate()

## Effectieve houding tijdens een wissel: het gewicht verplaatst pas na de eerste handstap (STAGE_HAND) en is
## bij STAGE_TRUNK volledig bij de nieuwe houding.
func _posture_live_cfg() -> Dictionary:
	if posture == "" or _posture_to.is_empty():
		return {}
	if _posture_u >= 1.0 or _posture_from.is_empty():
		return _posture_to
	var tw := smoothstep(Posture.STAGE_HAND, Posture.STAGE_TRUNK, _posture_u)
	return Posture.blend(_posture_from, _posture_to, tw)

## Past de houding op de stoel/het lichaam (VT-130): maten voor de voorvertoning en de test.
func posture_fit(rim_d := -1.0) -> Dictionary:
	var d := float(rim_d) if rim_d >= 0.0 else (float(rim[6]) if rim.size() > 6 else reach)
	return Posture.fit(rig.dims, d, posture if posture != "" else Posture.DEFAULT, _pv)

func _posture_update(dt: float) -> void:
	if posture == "" or _posture_to.is_empty():
		if "stance_spread" in rig:
			rig.stance_spread = 0.0
		if "seat_extra_z" in rig:
			rig.seat_extra_z = 0.0
		return
	if _posture_u < 1.0:
		_posture_u = minf(_posture_u + dt / maxf(_posture_dur, 0.1), 1.0)
		if _posture_u >= 1.0:
			_posture_anchor.clear()
			_posture_from = _posture_to
	var cfg := _posture_live_cfg()
	if "stance_spread" in rig:
		rig.stance_spread = float(cfg.get("leg_spread", 0.0))
	if "seat_extra_z" in rig:
		rig.seat_extra_z = float(cfg.get("pelvis_z", 0.0))

## Eigen personage (OwnBody): tussen gebaren altijd in deze rusthouding, rustig en iets achterover.
func settle_low(kind: String, speed: float) -> void:
	own_speed = speed
	_switch_rest(kind if rig.has_method("bone_root_pos") else "rail")
	_rest_t = 1.0
	_rest_next = 1.0e9
	_back_bias = 0.1
	if mocap != null:
		mocap.restrict(["breathe", "neutral1", "neutral2"], ["look"])

func hands_low(on: bool) -> void:
	if not seated:
		return
	if on and _rest_saved == "":
		_rest_saved = rest_kind
		_switch_rest("lap")
		_rest_next = 1.0e9
		if mocap != null:
			mocap.suspended = true      # geen friemel-clips (schouderophalen, aan het gezicht) in beeld
			mocap.stop_fidget()
	elif not on and _rest_saved != "":
		var back := _rest_saved
		_rest_saved = ""
		if mocap != null and (_g_tween == null or not _g_tween.is_valid()):
			mocap.suspended = false
		if back == "cards" and cards_local == null:
			back = "rail"
		_switch_rest(back)
		_rest_next = _t + rng.randf_range(6.0, 14.0)

func _switch_rest(kind: String) -> void:
	if kind == rest_kind:
		return
	for s in _rest_cur:
		_rest_from[s] = [_rest_cur[s][0], _rest_cur[s][1]]
	rest_kind = kind
	_rest_t = 0.0 if not _rest_cur.is_empty() else 1.0

## Basis van de hand-proxy (lengteas -Y naar de vingers, handpalm naar `palm`) in avatar-ruimte.
static func hand_basis(side: String, fingers: Vector3, palm: Vector3) -> Basis:
	var sg := -1.0 if side == "L" else 1.0
	var y := -fingers.normalized()
	var x := -sg * palm
	x = (x - y * x.dot(y)).normalized()
	return Basis(x, y, x.cross(y))

## Pols en handstand voor een hand die op het oppervlak ligt: vingers in richting `dir` (horizontaal), handpalm
## omlaag; de hand helt zo dat de vingertoppen net het oppervlak raken (rand -> vilt). curl_drop: hoeveel lager de
## vingertoppen door het krommen al komen.
func _lay_hand(side: String, wrist_xz: Vector2, dir: Vector3, lift := 0.0, curl_drop := 0.025, wrist_lift := 0.0) -> Array:
	var d := -wrist_xz.y
	var surf := table_surface(wrist_xz.x, d)
	if surf < 0.0:
		surf = FELT_TOP
	# wrist_lift: alleen de pols iets hoger (rustend op de rand, hand schuin omlaag naar het vilt)
	var wrist := Vector3(wrist_xz.x, surf + WRIST_CLEAR + lift + wrist_lift, wrist_xz.y)
	var tip := wrist + dir * HAND_LEN
	var ts := table_surface(tip.x, -tip.z)
	if ts < 0.0:
		ts = FELT_TOP
	var pitch := clampf(atan2(wrist.y - (ts + 0.014 + lift + curl_drop), HAND_LEN), -0.2, 0.4)
	var f := (dir * cos(pitch) + Vector3.DOWN * sin(pitch)).normalized()
	var palm := Vector3.DOWN - f * Vector3.DOWN.dot(f)
	return [wrist, hand_basis(side, f, palm)]

## Rustdoel van een hand, met de stemming erbovenop (R2-081): Confident krijgt een lossere pols en een ontspannen
## handdoel (iets verder naar buiten, losjes open vingers), Focused blijft zoals hij was.
func _rest_target(side: String) -> Array:
	var r: Array = _rest_target_base(side)
	var loose: float = clampf(float(_p.get("loose", 0.0)), 0.0, 1.0)
	if loose > 0.01 and seated:
		var sg := -1.0 if side == "L" else 1.0
		r = r.duplicate()
		r[0] = (r[0] as Vector3) + Vector3(sg * 0.018, 0.004, 0.010) * loose
		r[1] = (r[1] as Basis) * Basis(Vector3.UP, -sg * 0.16 * loose)
		var pose: String = String(r[2])
		if pose in ["rest", "rest_curl", "rest_flat"]:
			r[2] = "rest_loose"
	return r

func _rest_target_base(side: String) -> Array:
	var sg := -1.0 if side == "L" else 1.0
	var kind := rest_kind
	if Posture.IDS.has(kind):
		return _posture_target(side)
	if _arrival_hold:
		kind = "rail"
	elif kind == "cards" and cards_local == null:
		kind = "rail"
	if kind == "cards" and side == _guard_side:
		var c: Vector3 = cards_local
		var a := 0.12 + _rest_turn * 0.5
		var dir := Vector3(-sg * sin(a), 0, -cos(a))
		var w2 := Vector2(c.x - dir.x * 0.085, c.z - dir.z * 0.085)
		# pols iets hoger (rust op de rand) en de hand schuin omlaag naar de kaarten, zodat de mouw de leren rand
		# vrijhoudt als de onderarm meedraait met de handpalm
		var r: Array = _lay_hand(side, w2, dir, 0.002, 0.025, 0.030)
		r[0].y = maxf(r[0].y, felt_y - 0.004)
		r.append("flat")
		return r
	if kind == "lap":
		return _lap_target(side)
	if kind == "fold":
		# handen gevouwen op het vilt: links plat en naar binnen gedraaid, rechts er losjes overheen
		var rim0 := rim_at(0.0)
		var aL := fold_spot.y + _rest_turn * 0.5
		var dirL := Vector3(sin(aL), 0, -cos(aL))
		var wl := Vector3(-0.15 - _rest_width * 0.5, 0, -(rim0 + fold_spot.x))
		var back_l := wl + dirL * 0.08
		if side == "L":
			var r2: Array = _lay_hand("L", Vector2(wl.x, wl.z), dirL, _rest_lift["L"], 0.03)
			r2.append(_rest_pose["L"])
			return r2
		var aR := fold_spot.y - 0.15 + _rest_turn * 0.5
		var dirR := Vector3(-sin(aR), 0, -cos(aR))
		var wr := back_l - dirR * 0.07
		var r3: Array = _lay_hand("R", Vector2(wr.x, wr.z), dirR, 0.032 + _rest_lift["R"], 0.045)
		r3.append("cup" if _rest_pose["R"] in ["rest", "rest_curl"] else "rest_loose")
		return r3
	# rail: onderarm op de rand, hand iets naar binnen gedraaid op het vilt. De kromming volgt de afstand tot de rand
	# (review R2-054): een hand die ver over het vilt ligt spreidt/strekt meer, een hand dicht op de rand blijft losjes
	# gebogen; de handvorm per persoon (rest_flat/loose/curl/pinky/rest) bepaalt de rust van handpalm, vingertoppen en pols.
	var x := sg * (0.16 + _rest_width)
	var a2 := 0.72 + _rest_turn + (0.12 if side == "L" else 0.0)   # niet spiegelbeeldig: links iets meer gedraaid
	var dir2 := Vector3(-sg * sin(a2), 0, -cos(a2))
	var rp: String = str(_rest_pose[side])
	var drop: float = float({"rest_flat": 0.016, "rest_loose": 0.030, "rest_pinky": 0.021, "rest_curl": 0.040}.get(rp, 0.026))
	var over_rail := clampf(absf(x) / 0.22, 0.0, 1.0)             # verder opzij = iets meer over het vilt
	drop *= lerpf(1.08, 0.90, over_rail)
	var r4: Array = _lay_hand(side, Vector2(x, -(rim_at(x) + 0.012)), dir2, _rest_lift[side], drop)
	r4.append(rp)
	return r4

func _update_rest(dt: float) -> void:
	var busy := maxf(gw_r, gw_l) > 0.01
	if quiet_mode:
		# stille rust: vaste houding, geen willekeurige wissels (naar de tafelrand, of de gekozen houding)
		_rest_next = 1.0e9
		if posture == "" and not _arrival_hold and (rest_kind == "mocap" or (rest_kind == "cards" and cards_local == null)):
			_switch_rest("rail")
	elif _t >= _rest_next and not busy and posture == "" and not _arrival_hold:
		_rest_next = _t + rng.randf_range(7.0, 17.0)
		var total := 0.0
		for k in REST_KINDS.size():
			if REST_KINDS[k] != rest_kind and (REST_KINDS[k] != "cards" or cards_local != null):
				total += float(_tp["rest"][k])
		var r := rng.randf() * total
		for k in REST_KINDS.size():
			if REST_KINDS[k] == rest_kind or (REST_KINDS[k] == "cards" and cards_local == null):
				continue
			r -= float(_tp["rest"][k])
			if r <= 0.0:
				_switch_rest(REST_KINDS[k])
				break
	_rest_t = minf(_rest_t + dt / 1.05, 1.0)
	var want := 1.0
	if rest_kind == "mocap" or not seated:
		want = 0.0
	if posture == "" and mocap != null and ARM_FIDGETS.has(mocap.current()["fidget"]):
		want = 0.0
	if posture == "":
		want *= 1.0 - smoothstep(0.3, 0.46, _lean_back())
	_rest_w = move_toward(_rest_w, want, dt * 1.1)
	var e := smoothstep(0.0, 1.0, _rest_t)
	# organische drift: rustende handen liggen nooit doodstil (ademhaling + kleine ruis, enkele mm)
	# in de stille rust alleen de ademhaling (geen ruis: alleen ademen/knipperen + blik)
	var br0 := _breath * 2.0 - 1.0
	for side in ["R", "L"]:
		var is_supp: bool = posture != "" and side == String(_posture_live_cfg().get("support", ""))
		var tg := _rest_target(side) if is_supp else _avoid_stack(_rest_target(side))
		var ch := 40 if side == "R" else 44
		var drift := Vector3(0.0, 0.0007 * br0, 0.0) if quiet_mode else Vector3(_n(0.16, ch) * 0.004, _n(0.13, ch + 1) * 0.0018 + 0.0009 * br0, _n(0.17, ch + 2) * 0.003)
		var spin := 0.0 if quiet_mode else _n(0.14, ch + 3) * 0.018
		tg = tg.duplicate()
		if posture != "":
			# Gekozen zithouding (VT-122/123/124): de steunhand ligt vast op het steunpunt (geen drift); de vrije hand
			# mag heel klein meebewegen. Een wissel verloopt in stappen: eerst de vrije hand naar het nieuwe steunpunt,
			# dan bekken/borst (via _posture_live_cfg), dan pas geeft de oude steunarm vrij (VT-127).
			var live := _posture_live_cfg()
			var supp: String = String(live.get("support", "R"))
			var old_supp: String = String(_posture_from.get("support", supp)) if not _posture_from.is_empty() else supp
			var loaded: bool = (side == supp)
			if _posture_u < 1.0 and not _posture_from.is_empty():
				var anchor: Array = _posture_anchor.get(side, [tg[0], tg[1]])
				var np: Vector3 = tg[0]
				var nb: Basis = tg[1]
				if side == old_supp and old_supp != supp:
					# oude steunarm: blijft liggen tot de vrije hand steunt, is daarna ontlast en geeft vrij
					loaded = _posture_u < Posture.STAGE_HAND
					if _posture_u < Posture.STAGE_HAND:
						tg[0] = anchor[0]
						tg[1] = anchor[1]
					else:
						var w := smoothstep(Posture.STAGE_HAND, 1.0, _posture_u)
						tg[0] = (anchor[0] as Vector3).lerp(np, w)
						tg[1] = Basis((anchor[1] as Basis).get_rotation_quaternion().slerp(nb.get_rotation_quaternion(), w))
				elif side == old_supp:
					# dezelfde arm blijft steunen: vast tot de romp klaar is, daarna naar het nieuwe steunpunt
					loaded = _posture_u < Posture.STAGE_TRUNK
					if _posture_u < Posture.STAGE_TRUNK:
						tg[0] = anchor[0]
						tg[1] = anchor[1]
					else:
						var w2 := smoothstep(Posture.STAGE_TRUNK, 1.0, _posture_u)
						tg[0] = (anchor[0] as Vector3).lerp(np, w2)
						tg[1] = Basis((anchor[1] as Basis).get_rotation_quaternion().slerp(nb.get_rotation_quaternion(), w2))
				else:
					# vrije hand zoekt eerst het nieuwe steunpunt (als die nieuwe steunarm is), daarna vast
					loaded = _posture_u >= Posture.STAGE_HAND
					if _posture_u < Posture.STAGE_HAND:
						var w3 := smoothstep(0.0, Posture.STAGE_HAND, _posture_u)
						tg[0] = (anchor[0] as Vector3).lerp(np, w3)
						tg[1] = Basis((anchor[1] as Basis).get_rotation_quaternion().slerp(nb.get_rotation_quaternion(), w3))
			if not loaded:
				tg[0] = (tg[0] as Vector3) + drift
				tg[1] = Basis(Vector3.UP, spin) * (tg[1] as Basis)
			_rest_cur[side] = tg
			continue
		tg[0] = (tg[0] as Vector3) + drift
		tg[1] = Basis(Vector3.UP, spin) * (tg[1] as Basis)
		if _rest_t < 1.0 and _rest_from.has(side):
			var fr: Array = _rest_from[side]
			var p: Vector3 = (fr[0] as Vector3).lerp(tg[0], e) + Vector3.UP * sin(_rest_t * PI) * 0.035
			var q: Quaternion = (fr[1] as Basis).get_rotation_quaternion().slerp((tg[1] as Basis).get_rotation_quaternion(), e)
			var pose: String = tg[2] if e > 0.55 else (_rest_cur[side][2] if _rest_cur.has(side) else tg[2])
			_rest_cur[side] = [p, Basis(q), pose]
		else:
			_rest_cur[side] = tg

# ------------------------------------------------------------------ frame

func _process(delta: float) -> void:
	if avatar == null or not avatar.is_visible_in_tree():
		return
	if unseen and maxf(gw_r, gw_l) <= 0.01:
		_unseen_dt += delta
		_unseen_n += 1
		if _unseen_n < UNSEEN_EVERY:
			return
		delta = _unseen_dt
	_unseen_dt = 0.0
	_unseen_n = 0
	_update(minf(delta, 0.1))

## Niemand ziet dit personage (je eigen lijf in de stoelcamera, zie OwnBody) en het gebruikt zijn handen niet: dan is de
## houding om de UNSEEN_EVERY beelden genoeg. Scheelt ongeveer een halve ms per beeld; met een gebaar telt elk beeld weer.
const UNSEEN_EVERY := 4
var unseen := false
var _unseen_dt := 0.0
var _unseen_n := 0

## Transform van een node t.o.v. de avatar-wortel (zonder SceneTree nodig te hebben).
func local_xf(n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != rig.root:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

func _to_root(world: Vector3) -> Vector3:
	return rig.root.to_local(world) if rig.root.is_inside_tree() else world

static func _limb_basis(dir: Vector3, xhint: Vector3) -> Basis:
	var y := -dir.normalized()
	var x := xhint - y * xhint.dot(y)
	if x.length() < 0.01:
		x = Vector3.FORWARD - y * Vector3.FORWARD.dot(y)
	x = x.normalized()
	return Basis(x, y, x.cross(y))

func _solve_arm(side: String, target_local: Vector3, pron: float, flex: float, weight: float) -> void:
	var pre := "Left" if side == "L" else "Right"
	var upper: Node3D = rig.bone(pre + "UpperArm")
	var lower: Node3D = rig.bone(pre + "LowerArm")
	var hand: Node3D = rig.bone(pre + "Hand")
	var sg := -1.0 if side == "L" else 1.0
	var l1: float = rig.dims["upper_len"]
	var l2: float = rig.dims["fore_len"]
	var s: Vector3 = local_xf(upper).origin
	var t: Vector3 = target_local
	var v := t - s
	var dist := clampf(v.length(), 0.14, l1 + l2 - 0.004)
	var dir := v.normalized() if v.length() > 0.001 else Vector3.DOWN
	var a := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var xb := Basis.IDENTITY
	var pole := xb * Vector3(sg * 0.6, -0.8, 0.4)
	var perp := (pole - dir * pole.dot(dir)).normalized()
	var e := s + dir * a + perp * h
	var b_up := _limb_basis(e - s, xb.x)
	var pb: Basis = local_xf(upper.get_parent()).basis.orthonormalized()
	var te := e + (t - e).normalized() * l2
	var b_fore := _limb_basis(te - e, xb.x)
	var up_local := pb.inverse() * b_up
	var hand_rel := Basis(Vector3.UP, sg * pron * PI * 0.5) * Basis(Vector3.RIGHT, flex)
	# zelfde natuurlijke pols als bij de mocap-arm: de draaiing gaat in de onderarm, de pols buigt hooguit
	# WRIST_BEND_MAX (de hand houdt zijn wereldstand)
	var tq := Basis(Vector3.UP, _twist_y(hand_rel.get_rotation_quaternion()))
	var sw: Basis = (tq.inverse() * hand_rel).orthonormalized()
	var swq := sw.get_rotation_quaternion()
	if swq.get_angle() > WRIST_BEND_MAX + 0.0001:
		sw = Basis(swq.get_axis(), WRIST_BEND_MAX)
	b_fore = (b_fore * tq).orthonormalized()
	var low_local := (b_up.inverse() * b_fore).orthonormalized()
	if weight < 1.0:
		pass
	rig.set_arm(side, up_local, low_local, sw.orthonormalized())

## Arm met mocap als basis: de mocap-pols (uit de tafel gehouden) en de mocap-elleboogrichting, overvloeiend naar
## het gebaardoel met gewicht `w`. De handstand komt uit de mocap, of (gebaar) uit pron/flex.
func _solve_arm_mocap(side: String, gesture_target: Vector3, pron: float, flex: float, w: float, dt: float) -> void:
	var pre := "Left" if side == "L" else "Right"
	var up: Node3D = rig.bone(pre + "UpperArm")
	var low: Node3D = rig.bone(pre + "LowerArm")
	var hand: Node3D = rig.bone(pre + "Hand")
	var sg := -1.0 if side == "L" else 1.0
	up.basis = rig.mocap.get(pre + "UpperArm", Basis.IDENTITY)
	low.basis = rig.mocap.get(pre + "LowerArm", Basis.IDENTITY)
	hand.basis = rig.mocap.get(pre + "Hand", Basis.IDENTITY)
	var ux := local_xf(up)
	var lx := ux * low.transform
	var hx := lx * hand.transform
	var off := arm_offset(hx.origin, lx.origin, ux.origin)
	var wrist := table_safe(hx.origin + off, true)
	w = clampf(w, 0.0, 1.0)
	var ws := smoothstep(0.0, 1.0, w)
	# rusthouding (handen op de rand, gevouwen, op de kaarten) bovenop de mocap
	var rb := smoothstep(0.0, 1.0, _rest_w) if _rest_cur.has(side) else 0.0
	var hand_w: Basis = hx.basis.orthonormalized()
	if rb > 0.0:
		var rc: Array = _rest_cur[side]
		wrist = wrist.lerp(rc[0], rb)
		hand_w = Basis(guard.mix(side + "rest", hand_w.get_rotation_quaternion(), (rc[1] as Basis).get_rotation_quaternion(), rb))
	# de andere hand maakt een gebaar: deze ligt zolang opzij op de rand (niet onder of door de andere arm)
	var pk: float = smoothstep(0.0, 1.0, guard.park[side])
	if pk > 0.0 and posture != "" and side == String(_posture_live_cfg().get("support", "")):
		pk = 0.0      # de steunarm van een gekozen zithouding blijft op zijn steunpunt liggen (VT-123/126)
	if pk > 0.0:
		var px := sg * (0.16 if side == "R" else 0.18)
		var pa := 0.7 if side == "R" else 0.25
		var pr: Array = _lay_hand(side, Vector2(px, -(rim_at(px) + 0.012)), Vector3(-sg * sin(pa), 0, -cos(pa)))
		wrist = wrist.lerp(pr[0], pk)
		hand_w = Basis(guard.mix(side + "park", hand_w.get_rotation_quaternion(), (pr[1] as Basis).get_rotation_quaternion(), pk))
	gesture_target = _reach_limit(side, gesture_target)
	var tgt := wrist.lerp(gesture_target, ws)
	if ws > 0.0:
		tgt = table_safe(tgt) if tgt.y < gesture_target.y else tgt
	elif rb > 0.0:
		tgt = table_safe(tgt)    # overgang mocap <-> rust: nooit door de rand heen
		# Uitfaden van de rust naar de mocap (bv. een shrug-fidget terwijl de hand op de rand ligt): de hand
		# kantelt terug naar de mocap-stand en de duim/vingers zwaaien daarbij langs de binnenrand. Op de
		# bredere, platte PKR-rand steekt een grote MetaHuman-hand dan één beeld ~1 cm in de rand. Til het
		# polsdoel tijdens de overgang licht op (12 mm, bell-curve: 0 bij rust en bij mocap) zodat de hand
		# erboven langs gaat. Alleen bij een echte overgang (0 < _rest_w < 1), niet in rust of in de mocap.
		if _rest_w > 0.02 and _rest_w < 0.98 and maxf(gw_r, gw_l) <= 0.02:
			tgt.y += 0.012 * sin(PI * _rest_w)
	# review VT-061: de arm strekt hooguit tot ARM_EXT_MAX van de armlengte, zodat de elleboog altijd wat
	# gebogen blijft (de romp leunt mee via _reach_lean)
	var arm_len: float = rig.dims["upper_len"] + rig.dims["fore_len"]
	var sv := tgt - ux.origin
	if sv.length() > arm_len * ARM_EXT_MAX:
		tgt = ux.origin + sv.normalized() * (arm_len * ARM_EXT_MAX)
	# review VT-066/067: bij mocap-clips met de hand bij hoofd of hals blijft de hand buiten het kapsel en de
	# kraag (anders verdwijnen de vingers in het haar of de das). De ruimte komt uit de mesh (hoofd + haar).
	var want_off := Vector3.ZERO
	if ws < 0.5 and mocap != null:
		# altijd: de hand blijft buiten het kapsel en voor de kraag, ook tijdens het in-/uitfaden van een clip
		want_off = _fidget_push(side, str(mocap.current()["fidget"]))
	_fidget_off[side] = _fidget_off[side].lerp(want_off, 1.0 - exp(-60.0 * dt))
	tgt += _fidget_off[side]
	tgt = guard.wrist(side, tgt, ws, dt)
	if _posture_locked(side):
		var rc_lock: Vector3 = _rest_cur[side][0]
		tgt.x = rc_lock.x
		tgt.z = rc_lock.z
	var pole_m: Vector3 = (lx.origin + off * 0.9) - (ux.origin + hx.origin + off) * 0.5
	var pole_r := Vector3(sg * 0.75, -0.55, 0.35)      # rust: ellebogen iets naar buiten en omlaag
	# aan een kant met een buur blijft de elleboog naar binnen/beneden: anders zwaait hij in de mouw van de buur
	var ep_out: float = 0.0 if neighbor_side.get(side, false) else elbow_pole.x
	var pole_g := Vector3(sg * ep_out, elbow_pole.y, elbow_pole.z)
	var pole := pole_m.normalized().lerp(pole_r.normalized(), rb).lerp(pole_g.normalized(), minf(ws * elbow_hold, 1.0))
	pole = guard.elbow(side, pole, ux.origin, tgt, dt)
	var bl: Basis = rig.solve_chain(up, low, hand, tgt, pole, ux.basis, lx.basis)
	var hm: Quaternion = (bl.inverse() * hand_w).orthonormalized().get_rotation_quaternion()
	var hg: Quaternion = (Basis(Vector3.UP, sg * pron * PI * 0.5) * Basis(Vector3.RIGHT, flex)).get_rotation_quaternion()
	var out: Array = guard.settle(side, tgt, bl * Basis(guard.mix(side + "gest", hm, hg, ws)), ws, dt)
	var el: float = guard.raise[side]
	if el > 0.0:            # elleboog over de rand heen
		pole = pole.normalized().lerp(Vector3(sg * 0.9, 0.35, 0.25).normalized(), el)
	if out[0] != tgt or el > 0.0:
		bl = rig.solve_chain(up, low, hand, out[0], pole, ux.basis, lx.basis)
	# Natuurlijke pols: de draaiing van de hand om de onderarm (pronatie/supinatie) hoort in de onderarm, niet
	# als een twist in het polsgewricht. Net als in het echt draait de onderarm (mouw) mee met de hand; de hand
	# houdt zijn wereldstand (handpalm, richting). Daarna buigt de pols hooguit WRIST_BEND_MAX: een doel dat
	# buiten de natuurlijke stand ligt trekt de hand niet om, maar laat hem meebuigen met de onderarm.
	var rel: Basis = (bl.inverse() * (out[1] as Basis)).orthonormalized()
	var tq := Basis(Vector3.UP, _twist_y(rel.get_rotation_quaternion()))
	var sw: Basis = (tq.inverse() * rel).orthonormalized()
	var swq := sw.get_rotation_quaternion()
	var bend := swq.get_angle()
	if bend > WRIST_BEND_MAX + 0.0001:
		sw = Basis(swq.get_axis(), WRIST_BEND_MAX)
	bl = (bl * tq).orthonormalized()
	var ux2: Transform3D = local_xf(up)
	if ux2.basis.determinant() > 0.5:
		low.basis = (ux2.basis.inverse() * bl).orthonormalized()
	hand.basis = sw.orthonormalized()
	# Harde tafelvrije correctie (PKR-tafel): als deze arm met de HUIDIGE handstand in de rand/het vilt
	# steekt (bv. een pols die tijdens de terugweg van drinken de bredere rand raakt), til dan het polsdoel
	# op en los de keten opnieuw op. De zachte HandGuard-correctie (clear/raise_elbow) werkt op de
	# vingerpunten van het vorige beeld en de gewenste handstand; deze stap toetst de echte capsules.
	var eff_p: Vector3 = out[0]
	# Alleen tijdens een lopend gebaar (de mocap/rust-overgang regelt zijn eigen route via table_safe/route).
	# Een emote (of de terugkeer daarvan) heeft zijn eigen vloeiende laag; die niet met een harde sprong onderbreken.
	if seated and maxf(gw_r, gw_l) > 0.02 and not _emote_gesture and not has_meta(Social.META) and rest_kind != "mocap":
		# behoud de natuurlijke handstand (met polsbuiging) uit de eerste oplossing als wereldstand
		var hand_local: Basis = hand.basis
		for _it in 2:
			var lift: float = _arm_block_lift(side)
			if lift <= 0.001:
				break
			eff_p.y += minf(lift + 0.001, 0.06)
			bl = rig.solve_chain(up, low, hand, eff_p, pole, ux.basis, lx.basis)
			var uxb: Transform3D = local_xf(up)
			if uxb.basis.determinant() > 0.5:
				low.basis = (uxb.basis.inverse() * bl).orthonormalized()
				hand.basis = hand_local
		# Een hoge glas op het bijzettafeltje kan ook de elleboog/bovenarm raken (die volgt het polsdoel
		# niet): draai de elleboogpool omhoog tot de hele arm vrij van het glas is.
		if bool(contact._g_ok) and not _glass_hold and not _drinking and _t >= _glass_back_until:
			for _gi in 3:
				if _arm_glass_pen_now(side) <= 0.001:
					break
				pole = (pole.normalized() + Vector3(0.0, 0.55 * float(_gi + 1), 0.0)).normalized()
				bl = rig.solve_chain(up, low, hand, eff_p, pole, ux.basis, lx.basis)
				var uxg: Transform3D = local_xf(up)
				if uxg.basis.determinant() > 0.5:
					low.basis = (uxg.basis.inverse() * bl).orthonormalized()
					hand.basis = hand_local
	# review C61/C76: ook voor Rocketbox- en creator-lichamen (niet alleen `fine`): de onderarm/elleboog gaat over de
	# leren rand in plaats van erdoor, bij inzetten, folden en andere gebaren over de tafel
	if seated:
		guard.raise_elbow(side, local_xf(low).origin, eff_p, dt)
	_eff[side] = eff_p

## Capsules van één arm op de HUIDIGE proxy-stand (pols + richting van de hand), in avatar-ruimte.
## Voor de harde tafelvrije correctie in _solve_arm_mocap: die moet de hand van dit beeld kennen, niet de
## vingerpunten van de vorige sync (ContactSolver gebruikt die laatste voor de meting).
func _arm_caps_now(side: String) -> Array:
	var pre := "Left" if side == "L" else "Right"
	var sh: Vector3 = local_xf(rig.bone(pre + "UpperArm")).origin
	var el: Vector3 = local_xf(rig.bone(pre + "LowerArm")).origin
	var hx: Transform3D = local_xf(rig.bone(pre + "Hand"))
	var wr: Vector3 = hx.origin
	var dir: Vector3 = -hx.basis.y.normalized()
	var kn: Vector3 = wr + dir * 0.075
	var tip: Vector3 = wr + dir * 0.145
	return [[sh, el, ContactSolver.UPPER_R], [el, wr, ContactSolver.FORE_R], [wr, kn, ContactSolver.HAND_R], [kn, tip, ContactSolver.HAND_R * 0.42]]

## Grootste indringing van deze arm (alle capsules, ook bovenarm/elleboog) in het glas, 0 = vrij.
func _arm_glass_pen_now(side: String) -> float:
	if contact == null or not contact._g_ok:
		return 0.0
	var w := 0.0
	for cap in _arm_caps_now(side):
		w = maxf(w, contact._glass_pen(cap))
	return w

## Grootste indringing van deze arm in het tafelvolume (rand + vilt) op de huidige stand, 0 = vrij.
func _arm_table_pen_now(side: String) -> float:
	if contact == null:
		return 0.0
	var w := 0.0
	for cap in _arm_caps_now(side):
		w = maxf(w, contact._table_pen(cap))
	return w

## Hoeveel deze arm (polsdoel) omhoog moet om op de HUIDIGE stand vrij te zijn van tafel, fiches, glas en
## kaarten. Toetst zowel de proxy-hand van dit beeld (met de echte handrichting) als de capsules van de
## ContactSolver (met de vingerpunten van de vorige sync, die de meting van dit beeld gebruikt).
func _arm_block_lift(side: String) -> float:
	if contact == null:
		return 0.0
	var lift := 0.0
	var caps: Array = _arm_caps_now(side)
	var chips_on: bool = not guard.chips_ok and not stack_cols.is_empty()
	var glass_on: bool = bool(contact._g_ok) and not _glass_hold and not _drinking and _t >= _glass_back_until
	var cards_on: bool = cards_local != null and rest_kind != "cards"
	var g_top: float = contact._g_pos.y + contact._g_h + 0.002
	for ci in caps.size():
		if ci < 2:
			continue          # bovenarm/onderarm volgen de IK-pole/elleboog (raise_elbow), niet het polsdoel
		var cap: Array = caps[ci]
		var p0: Vector3 = cap[0]
		var p1: Vector3 = cap[1]
		var r: float = cap[2]
		lift = maxf(lift, contact._table_pen(cap))
		for i in 5:
			var p: Vector3 = p0.lerp(p1, i * 0.25)
			if chips_on and p.y - r <= 0.95 and p.y + r >= TABLE_UNDER - 0.02:
				for c in stack_cols:
					var top: float = float(c[2])
					if p.y - r >= top + 0.002:
						continue
					if Vector2(p.x - float(c[0]), p.z - float(c[1])).length() < Dims.CHIP_R + r:
						lift = maxf(lift, top + 0.002 + r - p.y)
			if glass_on and p.y + r > contact._g_pos.y and p.y - r < g_top:
				if Vector2(p.x - contact._g_pos.x, p.z - contact._g_pos.z).length() < contact._g_r + r:
					lift = maxf(lift, g_top + r - p.y)
			if cards_on and p.y > TABLE_UNDER and p.y < ContactSolver.CARD_TOP + 0.001:
				if absf(p.x - cards_local.x) <= ContactSolver.CARD_HALF.x + r and absf(p.z - cards_local.z) <= ContactSolver.CARD_HALF.y + r:
					lift = maxf(lift, ContactSolver.CARD_TOP + 0.001 - p.y)
	return lift

## Draaiing van een quaternion om de Y-as (de lengteas van een proxy-lidmaat), in (-PI, PI].
static func _twist_y(q: Quaternion) -> float:
	var y := q.y
	var w := q.w
	if w < 0.0:
		y = -y
		w = -w
	if absf(y) + absf(w) < 1.0e-6:
		return 0.0
	return 2.0 * atan2(y, w)

## Hoeveel de hand naar buiten moet om met de vingertoppen buiten het hoofd+haar en de hals/kraag te blijven bij
## een mocap-clip die naar het hoofd grijpt (review VT-066/067). Kijkt naar de echte vingertoppen van het vorige
## beeld (rig.bone_root_pos) en geeft de grootste benodigde pols-offset terug.
func _fidget_push(side: String, kind: String) -> Vector3:
	var best := Vector3.ZERO
	var best_len := 0.0
	var best_z := 0.0
	var neck_z := -0.14
	if kind == "touchface":
		neck_z = -0.22         # hand op de borst/das: voor de kleding, niet erachter
	elif kind == "thoughtful":
		neck_z = -0.18         # vingers tegen de kaaklijn, net voor de hals
	else:
		neck_z = -0.145
	var hh: Transform3D = local_xf(rig.head_holder)
	var c: Vector3 = hh.origin + hh.basis * (rig.dims.get("head_c_off", Vector3.ZERO) as Vector3)
	var r: Vector3 = (rig.dims.get("head_r", Vector3(0.1, 0.14, 0.12)) as Vector3) + Vector3(0.010, 0.010, 0.010)
	# review R2-053: met een hoed is het raakvlak de buitenkant van de hoed (kort tikje tegen de rand), niet het haar
	var hat: bool = bool(rig.dims.get("hat_on", false))
	if hat:
		r += Vector3(0.032, 0.048, 0.032)
		c.y += 0.020
	var neck: Vector3 = local_xf(rig.bone("Neck")).origin
	for f in 5:
		var tip: Vector3 = rig.bone_root_pos("Bip01 %s Finger%d2" % [side, f])
		if tip == Vector3.ZERO:
			continue
		var push := Vector3.ZERO
		var q := (tip - c) / r
		var ql := q.length()
		if ql < 1.0:
			var out := c + (q / maxf(ql, 0.001)) * r
			push += out - tip
		var v := tip - neck
		if v.y > -0.17 and v.y < 0.045 and absf(v.x) < 0.12:
			if v.z > neck_z:
				best_z = minf(best_z, -(v.z - neck_z))    # naar voren, voor de kraag en de das (nooit erachter)
		if push.length() > best_len:
			best = push
			best_len = push.length()
	best.z += best_z
	return best

func _update(dt: float) -> void:
	_t += dt
	if _g_tween == null or not _g_tween.is_valid():
		_emote_gesture = false
	var m: Dictionary = MOODS[mood]
	if _mood_until > 0.0 and _t >= _mood_until:
		_mood_until = -1.0
		mood = _mood_base
		m = MOODS[mood]
	var k := 1.0 - exp(-2.5 * dt)
	for key in m:
		_p[key] = lerpf(_p[key], m[key], k)
	var tt := _t + _phase
	var work_w := smoothstep(0.0, 1.0, maxf(gw_r, gw_l))
	_update_shift(dt)
	_posture_update(dt)
	# motion capture: basishouding van romp, benen en armen (de procedurele lagen komen erbovenop)
	if mocap != null:
		var back_style: float = clampf(MOOD_BACK[mood] + _back_bias + float(_tp["back"]), 0.0, 0.45)
		if posture != "":
			# gekozen zithouding bepaalt het leunen; de stemming verandert de stoelpositie niet (VT-125)
			back_style = _lean_back() * (1.0 - 0.45 * work_w)
		mocap.set_style(MOOD_TEMPO[mood] * _tempo(), back_style * (1.0 - maxf(gw_r, gw_l)))
		mocap.advance(dt)
		mocap.pose(_pose)
		_temper_lean(_pose)
		rig.mocap = _pose
		rig.mocap_hips = _pose["_hips"]
		if not leaving:
			# gewicht verleggen op de stoel: de heupen schuiven een fractie mee (benen blijven op de vloer)
			rig.seat_shift_x = clampf(_shift.x * 0.16 + _n(0.055, 8) * 0.007, -0.012, 0.012)
			rig.set_hips(rig.dims["hips_seated"], SEAT_HIPS_Z)
	if leaving:
		AvatarLeave.pose(self)
	# ademhaling: b01 0 = uitgeademd .. 1 = ingeademd; br dezelfde golf van -1 tot 1
	var b01 := _update_breath(dt)
	var br := b01 * 2.0 - 1.0
	var bamp: float = _p["amp"] * float(_tp["amp"]) * (1.0 + 1.7 * _sigh)
	# stille rust: kleine deterministische ademlaag (borst/schouders ±0,5 gr equivalent, geen zuchten)
	var chest_amp := 0.0026 if quiet_mode else 0.0048
	var sh_amp := 0.0025 if quiet_mode else 0.0055
	rig.set_chest_scale(chest_amp * br * bamp)
	# romp
	var lean_base: float = (TABLE_LEAN.get(mocap.sex, 0.05) * (1.0 - _lean_back()) if mocap != null else SEAT_BASE_LEAN) if seated else 0.02
	lean_base = lerpf(lean_base, 0.02, rise)
	# eigen beurt (PKR): 6-8 gr naar voren leunen (doel 0,105 rad ≈ 6 gr; gemeten leun ~7,8 gr door de
	# verdeling over de wervels), vloeiend in en uit
	_turn_lean = move_toward(_turn_lean, 0.105 if _turn_focus else 0.0, dt * (0.65 if _turn_focus else 0.35))
	var sw: float = float(_tp["sway"]) * (1.0 - 0.4 * maxf(_calm, 0.0) + 0.35 * maxf(-_calm, 0.0)) * (1.0 - 0.45 * _quiet)
	if quiet_mode:
		sw = 0.0       # stille rust: geen onregelmatige romp-/hoofdzwaai, alleen ademhaling en blik
	var sway := (_n(0.07, 1) * 0.014 + _n(0.19, 2) * 0.006 + _n(0.47, 3) * 0.002) * sw
	var gaze_yaw_body := 0.0
	# kijken
	_update_gaze_queue()
	if _gaze_on and _t > _gaze_until:
		_gaze_on = false
		_gaze_prio = 0
	var have_target := _gaze_on or _rest_gaze_on
	# ogen: snelle sprong (saccade, ~50 ms); hoofd: veer (rustig op gang, zacht stil) die pas na een korte
	# vertraging volgt; de ogen houden het doel vast terwijl het hoofd bijdraait (vestibulo-oculaire reflex)
	var ke := 1.0 - exp(-38.0 * dt)
	var want_yaw := 0.0
	var want_pitch := 0.0
	var head_w := Vector2((_n(0.07, 4) * 0.030 + _n(0.14, 5) * 0.008) * sw, (_n(0.09, 6) * 0.009 + _n(0.20, 7) * 0.003) * sw)
	var omega := 7.5
	if have_target:
		var tgt := _gaze_target if _gaze_on else _rest_gaze
		var eye_pos: Vector3 = local_xf(rig.head_holder).origin
		var sp: Basis = local_xf(rig.bone("Neck").get_parent()).basis.orthonormalized()
		var dl: Vector3 = sp.inverse() * (_to_root(tgt) - eye_pos)
		var yaw := atan2(-dl.x, -dl.z)
		var pitch := atan2(dl.y, Vector2(dl.x, dl.z).length())
		yaw = clampf(yaw, -0.95, 0.95)
		pitch = clampf(pitch, -0.55, 0.32)
		var wgt := 1.0 if _gaze_on else 0.55
		want_yaw = yaw * wgt
		want_pitch = pitch * wgt
		# kleine blikwissels doen vooral de ogen; grote het hoofd (en de romp). Het hoofd neemt
		# hooguit ~80% van de draai; de ogen houden altijd een deel.
		var share := _head_share * 0.82 * smoothstep(0.04, 0.34, absf(want_yaw)) + 0.10
		head_w = Vector2(want_yaw * minf(share, 0.8), want_pitch * 0.66)
		omega = 6.0 / sqrt(float(_tp.get("sacc", 1.0)))
	else:
		omega = 4.0
	if _gaze_switch:
		# nieuwe blik: bij een grote sprong wacht het hoofd een fractie (de ogen zijn er al), en vaak een knipper
		# (gaze-evoked blink), zoals echte mensen
		_gaze_switch = false
		if (head_w - _head_goal).length() > 0.3:
			_head_hold = _t + _rrange(0.07, 0.16) * float(_tp.get("sacc", 1.0))
			if _rfloat() < 0.55 and _blink_next > 0.12:
				_blink_next = 0.02
	if _t >= _head_hold:
		_head_goal = head_w
	# kritisch gedempte veer
	var acc := (_head_goal - Vector2(_head_yaw, _head_pitch)) * omega * omega - _head_vel * 2.0 * omega
	_head_vel += acc * dt
	# een mens draait zijn hoofd niet in een flits 180 graden: snelheid begrensd (rad/s)
	if _head_vel.length() > 2.8:
		_head_vel = _head_vel.normalized() * 2.8
	_head_yaw += _head_vel.x * dt
	_head_pitch += _head_vel.y * dt
	_head_yaw = clampf(_head_yaw, -0.58, 0.58)
	# review VT-064: het hoofd kantelt niet eindeloos omlaag (kruin in beeld, kin op de borst); de ogen doen de
	# rest van een blik naar de kaarten en de romp helpt mee
	_head_pitch = clampf(_head_pitch, -0.26, 0.08)
	_update_calm(dt)
	# oogdrift: ogen staan nooit doodstil, ook niet tijdens een vaste blik (klein, traag)
	# in de stille rust staat de blik stil op het doel (geen willekeurige oogdrift)
	var e_drift := (Vector2.ZERO if quiet_mode else Vector2(_n(0.41, 21), _n(0.37, 22)) * (0.006 if not _gaze_on else 0.003))
	_eye_yaw = lerpf(_eye_yaw, clampf(want_yaw - _head_yaw + e_drift.x, -0.5, 0.5), ke)
	_eye_pitch = lerpf(_eye_pitch, clampf(want_pitch - _head_pitch + e_drift.y, -0.35, 0.3), ke)
	gaze_yaw_body = _head_yaw * (_gaze_body if _gaze_on else 0.28)
	# oogbewegingen (saccades): meestal klein, soms een grotere sprong; daarbij vaak een knipper en een kort brauwtje
	if _t >= _sacc_next and quiet_mode:
		# stille rust: alleen kleine, rustige oogsprongen met eigen RNG (geen hoofddraai, brauw of knipperketen)
		_sacc_next = _t + _qrng.randf_range(0.9, 2.1) * float(_tp["sacc"])
		_sacc = Vector2(_qrng.randf_range(-0.012, 0.012), _qrng.randf_range(-0.006, 0.006))
		_sacc_head_t = Vector2.ZERO
		_sacc_head = Vector2.ZERO
	elif _t >= _sacc_next:
		_sacc_next = _t + rng.randf_range(0.4, 2.3) * float(_tp["sacc"])
		var big := rng.randf() < 0.25
		var ns := Vector2(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.05, 0.04)) if big else Vector2(rng.randf_range(-0.035, 0.035), rng.randf_range(-0.02, 0.02))
		if big and rng.randf() < 0.4 and _blink_next > 0.15:
			_blink_next = 0.02
		if big and rng.randf() < 0.3:
			_brow_flick = rng.randf_range(0.12, 0.25)
		_sacc = ns
		# bij een grote sprong (en geen vaste blik) draait het hoofd een stukje mee; anders zakt het terug
		_sacc_head_t = ns * float(_tp["sacc_head"]) * 2.2 if big and not _gaze_on else Vector2.ZERO
	_sacc_head = _sacc_head.lerp(_sacc_head_t, 1.0 - exp(-4.0 * dt))
	# lippen: af en toe even op elkaar persen of de onderlip optrekken (nadenken)
	if quiet_mode:
		_lip = 0.0
		_brow_flick = 0.0
	elif _t >= _lip_next:
		_lip_next = _t + rng.randf_range(3.0, 9.0)
		_lip_kind = rng.randi_range(0, 2)
		_lip_until = _t + rng.randf_range(0.6, 1.6)
	var lip_w := 1.0 if (not quiet_mode and _t < _lip_until) else 0.0
	_lip = lerpf(_lip, lip_w, 1.0 - exp(-6.0 * dt))
	_brow_flick = lerpf(_brow_flick, 0.0, 1.0 - exp(-2.5 * dt))
	# reiken: ligt een gebaardoel buiten bereik, dan buigt de romp naar voren (niet met gestrekte armen graaien)
	var need := -1.0
	var reach_w := {"R": 0.0, "L": 0.0}
	if mocap != null:
		if seated:
			_update_rest(dt)
		var arm: float = rig.dims["upper_len"] + rig.dims["fore_len"]
		for sd in [["Right", hand_r, gw_r, "R"], ["Left", hand_l, gw_l, "L"]]:
			# de eigen-beurt-leun (PKR) beweegt de schouder naar voren; voor de reikcorrectie rekenen we met de
			# neutrale schouderstand, anders heft de romp de leun precies op (handen staan immers op de rand).
			var sh: Vector3 = local_xf(rig.bone(sd[0] + "UpperArm")).origin + Vector3(0, 0, _turn_lean * 0.45)
			if sd[2] > 0.01:
				var dd: float = sh.distance_to(sd[1])
				need = maxf(need, (dd - arm * 0.9) * sd[2])
				reach_w[sd[3]] = clampf((dd - arm * 0.6) / (arm * 0.3), 0.0, 1.0) * smoothstep(0.0, 1.0, sd[2])
			if _rest_w > 0.01 and _rest_cur.has(sd[3]):
				need = maxf(need, (sh.distance_to(_rest_cur[sd[3]][0]) - arm * 0.84) * _rest_w * (1.0 - sd[2]))
	if maxf(gw_r, gw_l) > 0.01 or _rest_w > 0.01:
		_reach_lean = clampf(_reach_lean + clampf(need, -0.05, 0.2) * 6.0 * dt, 0.0, reach_max)
	else:
		_reach_lean = lerpf(_reach_lean, 0.0, 1.0 - exp(-3.0 * dt))
	# reiken met de schouder: bij een ver doel gaat de schouder mee naar voren en draait de romp een beetje mee
	# (de arm alleen strekken oogt als een robotarm)
	var kr := 1.0 - exp(-5.0 * dt)
	_reach_r = lerpf(_reach_r, reach_w["R"], kr)
	_reach_l = lerpf(_reach_l, reach_w["L"], kr)
	var pcfg := _posture_live_cfg() if posture != "" else {}
	var pp_pitch := float(pcfg.get("spine_pitch", 0.0)) * (1.0 - 0.8 * work_w)
	var pp_yaw := float(pcfg.get("spine_yaw", 0.0)) * (1.0 - work_w)
	var pp_roll := float(pcfg.get("spine_roll", 0.0)) * (1.0 - work_w)
	var pp_sh := float(pcfg.get("shoulder", 0.0)) * (1.0 - 0.5 * work_w)
	var pp_jaw := float(pcfg.get("jaw", 0.0)) * (1.0 - 0.4 * work_w)
	var pp_head := float(pcfg.get("head_pitch", 0.0)) * (1.0 - 0.6 * work_w)
	var spine_pitch: float = lean_base + _p["lean"] + float(_tp["lean"]) + lean_add + _reach_lean + _turn_lean - 0.014 * b01 * bamp + pp_pitch
	if recline > 0.0:
		spine_pitch = lerpf(spine_pitch, RECLINE, recline * (1.0 - smoothstep(0.0, 0.6, maxf(gw_r, gw_l))))
	if top_view:
		spine_pitch -= 0.07        # bovenaanzicht (review C66): iets rechterop, niet diep over de tafel
	var spine_roll: float = _shift.x + _n(0.06, 6) * 0.004 * sw + sin(tt * 0.5) * 0.003 * sw + roll_add + pp_roll
	var spine_yaw: float = gaze_yaw_body + spine_yaw_add + sway * 0.4 + _shift.y + _n(0.045, 7) * 0.005 * sw + 0.14 * (_reach_r - _reach_l) + pp_yaw
	rig.set_spine(-spine_pitch, spine_roll, spine_yaw)
	# schouders: gaan mee omhoog bij het inademen, naar voren bij het reiken
	for s in ["Left", "Right"]:
		var b: Node3D = rig.bone(s + "UpperArm")
		var rw := _reach_r if s == "Right" else _reach_l
		var sh_n := 11 if s == "Left" else 12
		b.position = _shoulder_base[s] + Vector3(0, _p["sh"] + sh_amp * b01 * bamp + 0.008 * rw + pp_sh + _n(0.13, sh_n) * 0.0013 * (0.0 if quiet_mode else 1.0), -0.045 * rw + _n(0.09, sh_n + 2) * 0.0016 * (0.0 if quiet_mode else 1.0))
	# nek en hoofd (het hoofd blijft ongeveer recht als de romp opzij leunt)
	var head_pitch_total: float = _head_pitch + _p["hp"] + float(_tp["chin"]) + head_nod + spine_pitch * 0.55 + _sacc_head.y + 0.006 * b01 * bamp + _n(0.17, 15) * 0.006 * sw + pp_head
	head_pitch_total = clampf(head_pitch_total, -0.38, 0.15)
	if top_view:
		head_pitch_total = clampf(head_pitch_total + 0.14, -0.26, 0.12)      # review C66: gezicht iets omhoog in top-down
	var head_yaw_total: float = _head_yaw + head_shake + _n(0.09, 16) * 0.006 * sw + _sacc_head.x
	var head_roll: float = _p["hr"] + _tilt - spine_roll * 0.7 + _n(0.14, 17) * 0.012 * sw + sin(tt * 0.29 + 1.0) * 0.004 * sw
	head_roll = clampf(head_roll, -0.12, 0.12)
	var neck_basis := Basis.from_euler(Vector3(head_pitch_total * 0.35, head_yaw_total * 0.25, head_roll * 0.35))
	var head_basis := Basis.from_euler(Vector3(head_pitch_total * 0.65, head_yaw_total * 0.75, head_roll * 0.65))
	rig.set_neck_head(neck_basis, head_basis)
	rig.set_eye_dir(_eye_yaw + _sacc.x, _eye_pitch + _sacc.y)
	# knipperen: snel dicht, trager open; onregelmatig, soms half, met af en toe een dubbele of driedubbele knippering
	_blink_next -= dt
	var blink := 0.0
	if _blink_next <= 0.0:
		_blink_t += dt
		var u := clampf(_blink_t / _blink_dur, 0.0, 1.0)
		blink = _blink_amp * (u / 0.35 if u < 0.35 else 1.0 - smoothstep(0.35, 1.0, u))
		if _blink_t >= _blink_dur:
			_blink_t = 0.0
			_blink_count += 1
			if _blink_chain > 0 and not quiet_mode:
				_blink_chain -= 1
				_blink_next = _rrange(0.11, 0.24)
				_blink_dur = _rrange(0.09, 0.15)
				_blink_amp = 1.0
			else:
				_blink_chain = 0
				_blink_next = _p["blink"] * float(_tp["blink"]) * _rrange(0.55, 2.0) * (1.0 + 0.5 * _calm)
				_blink_dur = _rrange(0.12, 0.26)
				_blink_amp = 1.0 if quiet_mode else (0.55 if _rfloat() < 0.12 else 1.0)
				if not quiet_mode:
					var rb := _rfloat()
					if rb < 0.20:
						_blink_chain = 2 if rb < 0.045 else 1
	rig.set_lids(clampf(_p["lid"] - blink * 1.1 + (smile_add * 0.15) + _brow_flick * 0.2, 0.0, 1.0))
	rig.set_brows(clampf(_p["bi"] + _brow_flick * 0.5, -1.0, 1.0), clampf(_p["br"] + smile_add * 0.3 + _brow_flick, -1.0, 1.0))
	var sm := clampf(_p["smile"] + smile_add + (0.08 if _lip_kind == 2 else 0.0) * _lip, -1.0, 1.0)
	var asym: float = _p["asym"] + (0.6 if _lip_kind == 2 else 0.0) * _lip
	var press: float = _p["press"] + (0.45 if _lip_kind == 0 else 0.0) * _lip
	var q := Vector3(snappedf(sm, 0.04), snappedf(asym, 0.1), snappedf(press, 0.08))
	if q != _last_mouth_q:
		_last_mouth_q = q
		rig.set_mouth(q.x, q.y, q.z)
	# kaak en onderlip: lippen een fractie uit elkaar bij het uitademen, onderlip bij nadenken; losse kaak in een houding
	rig.set_jaw(snappedf(clampf(0.012 + (0.018 + 0.05 * _sigh) * maxf(0.0, -br) * (1.0 - press) + jaw_add + pp_jaw, 0.0, 1.0), 0.006),
		snappedf((0.35 if _lip_kind == 1 else 0.0) * _lip, 0.05))
	# glow
	_glow = lerpf(_glow, _glow_target, 1.0 - exp(-5.0 * dt))
	rig.set_glow(_glow)
	# handen: doel + friemelen/ademhaling
	var fid: float = _p["fid"]
	var tap := 0.0
	if fid > 0.05:
		tap = fid * 0.007 * maxf(0.0, sin(tt * 9.0)) * (1.0 if sin(tt * 0.9) > -0.2 else 0.0)
	var off_r := Vector3(sin(tt * 0.8) * 0.0012 + _n(0.23, 18) * 0.0026, tap + 0.002 * br + _n(0.19, 19) * 0.0016, sin(tt * 0.6) * 0.0012 + _n(0.21, 20) * 0.0026)
	var off_l := Vector3(sin(tt * 0.7 + 2.0) * 0.0012 + _n(0.24, 27) * 0.0026, 0.002 * br + _n(0.18, 28) * 0.0016, sin(tt * 0.5) * 0.0012 + _n(0.22, 29) * 0.0026)
	if quiet_mode:
		# stille rust: geen willekeurige handruis (de vingers liggen stil; de adem zit in de romp/schouders)
		off_r = Vector3.ZERO
		off_l = Vector3.ZERO
	# drinken: handdoel bijsturen tot de handpalm (met het glas) echt voor de mond is
	if _drink_aim != Vector3.INF and _glass_hold and avatar.is_inside_tree():
		# _drink_aim is de offset t.o.v. de lippen van nu (hoofdruimte): zo volgt het glas het hoofd als dat
		# terugdraait of kantelt, en blijft de rand aan de lip (review R2-050)
		var sg_now := 1.0 if _drink_side == "R" else -1.0
		var want: Vector3 = local_xf(rig.head_holder) * _lip_off(sg_now) + _drink_aim
		var err: Vector3 = want - _avatar_local(_palm_world(_drink_side))
		_drink_corr = (_drink_corr + err * minf(1.0, 7.0 * dt)).limit_length(0.30)
	else:
		_drink_corr = _drink_corr.lerp(Vector3.ZERO, 1.0 - exp(-5.0 * dt))
	if _drink_side == "R":
		off_r += _drink_corr
	else:
		off_l += _drink_corr
	if mocap != null:
		guard.begin(dt)
		_solve_arm_mocap("R", hand_r + off_r, pron_r, flex_r, gw_r, dt)
		_solve_arm_mocap("L", hand_l + off_l, pron_l, flex_l, gw_l, dt)
		for sd2 in [["R", gw_r], ["L", gw_l]]:
			var cur_pose: String = rig.get_hand_pose(sd2[0])
			if sd2[1] < 0.04 and (cur_pose == "relaxed" or cur_pose == _auto_pose.get(sd2[0], "")):
				_auto_pose[sd2[0]] = _rest_cur[sd2[0]][2] if _rest_w > 0.5 and _rest_cur.has(sd2[0]) else "relaxed"
				rig.set_hand_pose(sd2[0], _auto_pose[sd2[0]])
	else:
		_solve_arm("R", hand_r + off_r, pron_r, flex_r, arm_w_r)
		_solve_arm("L", hand_l + off_l, pron_l, flex_l, arm_w_l)
	_update_chip(dt)
	_update_tap(dt)
	_update_foot(dt)
	_update_shadows()
	_update_glass()
	# één contactlaag per beeld: harde capsules/volumes meten na het oplossen van de armen (WP3)
	contact.solve_frame(dt)

func _update_gaze_queue() -> void:
	if _gaze_queue.is_empty():
		return
	var i := 0
	while i < _gaze_queue.size():
		var q: Array = _gaze_queue[i]
		if _t >= q[0]:
			_gaze_queue.remove_at(i)
			look_at_point(q[1], q[2], q[3])
		else:
			i += 1

## Rust in het lijf (tell, zie set_calm): zacht naar het doel en na afloop terug naar 0. Stil: minder mocap-friemelen.
func _update_calm(dt: float) -> void:
	var goal := _calm_goal if _t < _calm_until else 0.0
	_calm = move_toward(_calm, goal, dt * 0.8)
	if mocap != null:
		mocap.fidget_scale = float(_tp["fidget"]) * (1.0 + 0.9 * _calm if _calm > 0.0 else 1.0 + 0.45 * _calm) * (1.9 if _folded else 1.0)

## Ademhaling: inademen gaat sneller dan uitademen (40/60), af en toe een diepe zucht. Geeft 0 (uit) .. 1 (in).
func _update_breath(dt: float) -> float:
	var rr: RandomNumberGenerator = _qrng if quiet_mode else rng
	var rate: float = _p["rate"] * float(_tp["breath"]) * (0.62 if _sigh > 0.5 else 1.0) * (1.0 - 0.12 * _calm)
	# geen metronoom: elke teug duurt iets anders en het tempo zweeft langzaam mee
	rate *= _breath_jit * (1.0 + 0.10 * _n(0.05, 30))
	_breath_ph += dt * rate
	if _breath_ph >= 1.0:
		_breath_ph -= 1.0
		_sigh = 0.0
		_breath_jit = rr.randf_range(0.88, 1.14)
		if not quiet_mode and _t >= _sigh_next:
			_sigh = 1.0
			_sigh_next = _t + rr.randf_range(25.0, 60.0) * (0.6 if temper == Temperament.NERVOUS else 1.0)
	var u := _breath_ph
	_breath = (1.0 - cos(PI * u / 0.4)) * 0.5 if u < 0.4 else (1.0 + cos(PI * (u - 0.4) / 0.6)) * 0.5
	return _breath

## Gewichtsverschuiving: om de zoveel tijd (temperament) een andere zithouding, iets opzij en/of gedraaid;
## kritisch gedempte veer (snel op gang, zacht stil), niet het eeuwige sinus-wiegen.
var _shift_vel := Vector2.ZERO
func _update_shift(dt: float) -> void:
	if quiet_mode:
		_shift_target = Vector2.ZERO      # stille rust: geen gewichtsverschuiving
	elif _t >= _shift_next:
		var r: Array = _tp["shift"]
		_shift_next = _t + rng.randf_range(r[0], r[1])
		var a: float = _tp["shift_amp"] * (1.0 - 0.5 * _quiet)
		_shift_target = Vector2(rng.randf_range(-a, a), rng.randf_range(-a, a) * 0.8) if rng.randf() < 0.8 else Vector2.ZERO
	var w := 2.2
	_shift_vel += ((_shift_target - _shift) * w * w - _shift_vel * 2.0 * w) * dt
	_shift += _shift_vel * dt

## Vingers tikken of trommelen op het vilt (temperament: nerveus vaak, zelfverzekerd met een wijsvinger, ontspannen
## zelden), alleen met een rustende hand op tafel.
var _tap_style := 0
func _update_tap(dt: float) -> void:
	if not _has_lift:
		return
	if quiet_mode:
		if _tap_w > 0.0:
			_tap_w = 0.0
			rig.set_finger_lift("R", [0.0, 0.0, 0.0, 0.0])
			rig.set_finger_lift("L", [0.0, 0.0, 0.0, 0.0])
		return
	var can := seated and mocap != null and _calm < 0.5 and _rest_w > 0.85 and maxf(gw_r, gw_l) < 0.01 and rest_kind != "mocap" and rest_kind != "lap"
	var r: Array = _tp["tap"]
	if can and _t >= _tap_next and _t >= _tap_until:
		_tap_until = _t + rng.randf_range(1.4, 3.8)
		_tap_next = _tap_until + rng.randf_range(r[0], r[1]) * (1.0 + 1.5 * maxf(_calm, 0.0) + 0.6 * minf(_calm, 0.0))
		_tap_t = 0.0
		_tap_style = int(_tp["tap_style"]) if rng.randf() < 0.8 else 1 - int(_tp["tap_style"])
		if rest_kind == "cards" and cards_local != null:
			_tap_side = "R" if _guard_side == "L" else "L"
		else:
			_tap_side = "R" if rng.randf() < 0.6 else "L"
	var on := can and _t < _tap_until
	var w0 := _tap_w
	_tap_w = move_toward(_tap_w, 1.0 if on else 0.0, dt * 4.0)
	if _tap_w <= 0.0:
		if w0 > 0.0:
			rig.set_finger_lift("R", [0.0, 0.0, 0.0, 0.0])
			rig.set_finger_lift("L", [0.0, 0.0, 0.0, 0.0])
		return
	_tap_t += dt * _tempo()
	var lift := [0.0, 0.0, 0.0, 0.0]
	if _tap_style == 0:
		# trommelen: pink, ring, middel, wijs, kort na elkaar; dan een tel rust
		var u := fposmod(_tap_t / 0.62, 1.0)
		for f in 4:
			var v := clampf((u - (3 - f) * 0.1) / 0.17, 0.0, 1.0)
			lift[f] = sin(v * PI) * _tap_w
	else:
		# wijsvinger: rustig tikken, een beetje ongelijk
		var s := sin(_tap_t * TAU * 1.9 + sin(_tap_t * 1.3) * 0.6)
		lift[0] = maxf(s, 0.0) * maxf(s, 0.0) * 1.15 * _tap_w
	rig.set_finger_lift(_tap_side, lift)
	rig.set_finger_lift("L" if _tap_side == "R" else "R", [0.0, 0.0, 0.0, 0.0])

## Voeten/benen: af en toe een paar korte tikjes met de tenen (een voet), nooit beide tegelijk en niet te vaak.
## Alleen een klein knikje van de voet; de enkel blijft op de vloer staan (zie RocketboxRig._solve_legs_mocap).
func _update_foot(dt: float) -> void:
	if rig == null or not ("leg_tap" in rig):
		return
	var taps: Dictionary = rig.leg_tap
	if quiet_mode or not seated or mocap == null or leaving:
		_foot_cur = 0.0
		taps["Left"] = 0.0
		taps["Right"] = 0.0
		return
	if _t >= _foot_next:
		_foot_t0 = _t
		_foot_until = _t + rng.randf_range(1.1, 2.4)
		_foot_side = "Right" if rng.randf() < 0.55 else "Left"
		_foot_next = _foot_until + rng.randf_range(9.0, 24.0)
	var a := 0.0
	if _t < _foot_until:
		var in_time := _t - _foot_t0
		# 2 a 4 tikjes, ongelijk van timing
		var ph := sin(in_time * TAU * 1.65 + sin(in_time * 2.1) * 0.6)
		a = maxf(ph, 0.0) * smoothstep(0.0, 0.18, in_time) * (1.0 - smoothstep(_foot_until - 0.3, _foot_until, _t))
	# zacht in- en uitkomen, kleine amplitude (teen ~2 cm omhoog)
	_foot_cur = lerpf(_foot_cur, a * 0.042, 1.0 - exp(-10.0 * dt))
	taps["Left"] = _foot_cur if _foot_side == "Left" else 0.0
	taps["Right"] = _foot_cur if _foot_side == "Right" else 0.0

## Hoe ver iemand nu achterover zit (0..1), zoals de mocap-laag het mengt. In een gekozen zithouding (VT-122)
## komt het leunen uit de houding zelf en niet uit de stemming; een neutrale stemming zet de stoel niet terug.
func _lean_back() -> float:
	if posture != "":
		var cfg := _posture_live_cfg()
		if not cfg.is_empty():
			var jit := 0.04 * (float(_pv.get("breath", 0.5)) - 0.5)
			return clampf(float(cfg.get("lean_back", 0.0)) + jit, 0.0, 0.6)
	if mocap == null:
		return 0.0
	return clampf(MOOD_BACK[mood] + _back_bias + float(_tp["back"]), 0.0, 0.45) * (1.0 - maxf(gw_r, gw_l))

## Sommige mocap-clips zijn opgenomen leunend op een gewone tafel (ellebogen erop): het hoofd komt dan tot 0,45 m naar
## voren of ver opzij. Aan de pokertafel (rand, buren dichtbij) oogt dat als over de tafel hangen. Daarom: hoe ver het
## hoofd door romp en nek uit het lood komt (benaderde segmentlengtes); boven LEAN_FREE wordt de rest zacht
## ingedrukt (LEAN_SLOPE) door de romp- en nekrotaties evenredig terug te schalen. Heupen en benen blijven ongemoeid.
const LEAN_FREE := 0.11
const LEAN_SLOPE := 0.3
const LEAN_CHAIN := [["SpineLow", 0.12], ["SpineMid", 0.12], ["Spine", 0.2], ["Neck", 0.1], ["Head", 0.1]]

func _temper_lean(pose: Dictionary) -> void:
	var hips: Basis = pose.get("Hips", Basis.IDENTITY)
	var q := Quaternion.IDENTITY
	var p := Vector3.ZERO
	for c in LEAN_CHAIN:
		if pose.has(c[0]):
			q = q * (pose[c[0]] as Basis).get_rotation_quaternion()
		p += Basis(q) * Vector3(0, c[1], 0)
	p = hips * p
	var d := Vector2(p.x, p.z).length()
	if d <= LEAN_FREE:
		return
	var want := LEAN_FREE + (d - LEAN_FREE) * LEAN_SLOPE
	var s := want / d
	for c in LEAN_CHAIN:
		if pose.has(c[0]):
			pose[c[0]] = Basis(Quaternion.IDENTITY.slerp((pose[c[0]] as Basis).get_rotation_quaternion(), s))

## Een rustende hand ligt niet in de eigen fiches: ligt de hand (pols tot vingertoppen) te dicht bij de stapel, dan
## schuift hij opzij (alleen langs de rand, zodat hij op dezelfde plek van de rand blijft liggen).
const STACK_CLEAR := 0.1
func _avoid_stack(tg: Array) -> Array:
	if stack_local == null:
		return tg
	var w: Vector3 = tg[0]
	var tip: Vector3 = w + (tg[1] as Basis) * Vector3(0, -HAND_LEN, 0)
	var s := Vector2(stack_local.x, stack_local.z)
	var a := Vector2(w.x, w.z)
	var b := Vector2(tip.x, tip.z)
	var ab := b - a
	var t := clampf((s - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	var c := a + ab * t
	var d := c.distance_to(s)
	if d >= STACK_CLEAR:
		return tg
	var dirx := signf(c.x - s.x) if absf(c.x - s.x) > 0.005 else signf(w.x)
	var out := tg.duplicate()
	out[0] = w + Vector3(dirx * (STACK_CLEAR - d), 0, 0)
	return out
