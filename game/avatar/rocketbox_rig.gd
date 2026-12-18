extends RefCounted
## RocketboxRig: dezelfde methoden als AvatarRig (avatar_rig.gd), maar voor een geriggd Rocketbox-personage
## (Skeleton3D met Bip01-botten, gezicht met ARKit-blendshapes).
##
## Werkwijze: een onzichtbare proxy-hierarchie van Node3D's met de humanoid-namen van de procedurele rig (Hips, Spine,
## Neck, Head, LeftUpperArm, ...), in dezelfde conventie: rustpose rechtop, armen en benen recht naar beneden
## (ledematen langs -Y, handpalm naar binnen), kijkt naar -Z. AvatarActor beweegt die proxy precies zoals de procedurele
## rig. sync() zet daarna elk frame de proxy-houding om naar botrotaties:
##     wereldrotatie van een bot = proxy-wereldrotatie * rotatie van dat bot in de proxy-rustpose.
## De proxy-gewrichten liggen op exact dezelfde plek als de botten, dus IK-doelen (handen op de tafelrand, fiches)
## kloppen ook voor het echte skelet. Botten die de actor niet kent (vingers, gezicht) krijgen eigen houdingen.

const HAND_POSES := ["relaxed", "open", "fist_thumb", "rest", "flat", "cup", "fist", "grip", "rake", "point", "soft", "pinch"]
const SEAT_TOP := 0.48            # hoogte van de zitting van de stoelen aan tafel (zie table_dims.gd)
const SEAT_PELVIS := 0.09         # bekkengewricht boven de zitting
const FOOT_FORWARD := 0.36        # voeten zoveel voor de heupen (zittend)
const SEAT_FORWARD := 0.0          # Rocketbox: bekken ~0,22 m voor de rugleuning (zittend met mocap)
const FOOT_MIN_Z := -0.24         # enkels minstens zo ver voor het midden van de stoel (niet onder de zitting)

## proxy-naam, Rocketbox-bot, ouder-proxy (leeg = wortel)
const PROXIES := [
	["Hips", "Bip01 Pelvis", ""],
	["SpineLow", "Bip01 Spine", "Hips"],
	["SpineMid", "Bip01 Spine1", "SpineLow"],
	["Spine", "Bip01 Spine2", "SpineMid"],
	["Neck", "Bip01 Neck", "Spine"],
	["Head", "Bip01 Head", "Neck"],
	["LeftShoulder", "Bip01 L Clavicle", "Neck"],        # zoals in het Biped-skelet: sleutelbeen onder de nek
	["LeftUpperArm", "Bip01 L UpperArm", "LeftShoulder"],
	["LeftLowerArm", "Bip01 L Forearm", "LeftUpperArm"],
	["LeftHand", "Bip01 L Hand", "LeftLowerArm"],
	["RightShoulder", "Bip01 R Clavicle", "Neck"],
	["RightUpperArm", "Bip01 R UpperArm", "RightShoulder"],
	["RightLowerArm", "Bip01 R Forearm", "RightUpperArm"],
	["RightHand", "Bip01 R Hand", "RightLowerArm"],
	["LeftUpperLeg", "Bip01 L Thigh", "SpineLow"],       # dij onder Bip01 Spine (niet onder het bekken)
	["LeftLowerLeg", "Bip01 L Calf", "LeftUpperLeg"],
	["LeftFoot", "Bip01 L Foot", "LeftLowerLeg"],
	["RightUpperLeg", "Bip01 R Thigh", "SpineLow"],
	["RightLowerLeg", "Bip01 R Calf", "RightUpperLeg"],
	["RightFoot", "Bip01 R Foot", "RightLowerLeg"],
]
const SPINE_W := [0.36, 0.34, 0.30]   # verdeling van de romprotatie over Spine, Spine1, Spine2

## Handhoudingen. c: kromming per kootje (radialen; basis, midden, top) van wijs-, middel-, ring- en pink (een
## ontspannen hand krult naar de pink toe meer); sp: spreiding van de vingers (wijsvinger naar de duim, pink ervan
## af); t: duim naar de handpalm toe. Overgangen glijden (zie sync()).
const POSES := {
	"relaxed": {"c": [[0.24, 0.34, 0.2], [0.3, 0.42, 0.24], [0.36, 0.48, 0.28], [0.44, 0.54, 0.3]], "sp": 0.05, "t": 0.15},
	"open": {"c": [[0.06, 0.05, 0.04], [0.06, 0.05, 0.04], [0.07, 0.06, 0.04], [0.08, 0.06, 0.05]], "sp": 0.14, "t": 0.0},
	"fist_thumb": {"c": [[1.5, 1.6, 1.05], [1.5, 1.6, 1.05], [1.55, 1.6, 1.05], [1.6, 1.6, 1.05]], "sp": 0.0, "t": -0.1},
	# handpalm op het vilt of de rand, vingertoppen raken het oppervlak
	"rest": {"c": [[0.34, 0.5, 0.26], [0.4, 0.55, 0.28], [0.45, 0.6, 0.3], [0.5, 0.62, 0.32]], "sp": 0.06, "t": 0.3},
	# plat (hand op de kaarten)
	"flat": {"c": [[0.1, 0.12, 0.06], [0.1, 0.12, 0.06], [0.12, 0.14, 0.07], [0.14, 0.16, 0.08]], "sp": 0.07, "t": 0.22},
	# hand over de andere hand (gevouwen)
	"cup": {"c": [[0.55, 0.62, 0.32], [0.6, 0.68, 0.35], [0.66, 0.72, 0.38], [0.72, 0.76, 0.4]], "sp": 0.02, "t": 0.4},
	# losse vuist (onderste hand van gevouwen handen)
	"fist": {"c": [[1.15, 1.3, 0.8], [1.2, 1.35, 0.85], [1.25, 1.4, 0.85], [1.3, 1.4, 0.85]], "sp": 0.0, "t": 0.55},
	# fiches vasthouden: vingers om de stapel, duim ertegenover
	"grip": {"c": [[0.7, 0.8, 0.4], [0.75, 0.85, 0.42], [0.9, 0.95, 0.5], [1.0, 1.0, 0.55]], "sp": 0.0, "t": 0.5},
	# harken: vingers licht gebogen en gespreid
	"rake": {"c": [[0.3, 0.3, 0.12], [0.3, 0.3, 0.12], [0.34, 0.34, 0.14], [0.38, 0.36, 0.16]], "sp": 0.1, "t": 0.1},
	# wijzen (ook: vinger op de lippen): wijsvinger recht, de rest in de hand
	"point": {"c": [[0.06, 0.1, 0.06], [1.35, 1.5, 0.9], [1.4, 1.5, 0.9], [1.45, 1.5, 0.9]], "sp": 0.0, "t": 0.6},
	# vingers bij elkaar, licht gebogen: hand voor het gezicht, tikje aan het voorhoofd, hand op de borst
	"soft": {"c": [[0.12, 0.2, 0.12], [0.14, 0.22, 0.13], [0.17, 0.24, 0.14], [0.2, 0.26, 0.15]], "sp": -0.03, "t": 0.12},
	# rand van een hoed tussen duim en vingers
	"pinch": {"c": [[0.85, 0.5, 0.2], [0.9, 0.55, 0.2], [1.05, 0.75, 0.35], [1.2, 0.9, 0.45]], "sp": 0.0, "t": 0.75},
	# rustvarianten (review VT-069): niet iedereen haakt de vingers even diep om de rand. Flink wat verschil in
	# kromming per vinger, een losse pink, de duim opzij of juist mee; de hand ligt in alle gevallen ontspannen.
	"rest_flat": {"c": [[0.14, 0.18, 0.08], [0.16, 0.2, 0.09], [0.18, 0.22, 0.1], [0.22, 0.24, 0.1]], "sp": 0.1, "t": 0.18},
	"rest_loose": {"c": [[0.24, 0.34, 0.18], [0.28, 0.38, 0.2], [0.33, 0.42, 0.22], [0.52, 0.58, 0.28]], "sp": 0.09, "t": 0.24},
	"rest_curl": {"c": [[0.42, 0.56, 0.3], [0.46, 0.6, 0.32], [0.5, 0.64, 0.34], [0.56, 0.68, 0.36]], "sp": 0.04, "t": 0.38},
	"rest_pinky": {"c": [[0.28, 0.4, 0.2], [0.32, 0.44, 0.22], [0.36, 0.48, 0.24], [0.18, 0.24, 0.12]], "sp": 0.12, "t": 0.16},
}
const SPREAD_DIR := [1.0, 0.15, -0.55, -1.25]   # per vinger: richting en sterkte van de spreiding

var root: Node3D
var skel: Skeleton3D
var face: MeshInstance3D
var bones := {}                  # proxy-naam -> Node3D
var head_holder: Node3D          # midden tussen de ogen (in de Head-proxy)
var eyes: Array = []             # [links, rechts] oog-proxy's
var lids: Array = []             # leeg: oogleden lopen via blendshapes
var brows: Array = []
var mouth = null
var hand_meshes := {}
var stand_only: Array = []
var seat_only: Array = []
var cloth_mats: Array = []       # ShaderMaterials met "glow"
var dims := {}
var seated := true

var _root_to_sk := Transform3D.IDENTITY
var _proxy_order: Array = []     # Node3D's, ouder eerst
var _proxy_parent := {}          # Node3D -> Node3D of null
var _map := {}                   # bot-index -> {"proxy", "g0", "pos", ...}
var _bone_parent := PackedInt32Array()
var _bs := {}                    # blendshape-naam (bv. "EyeBlinkLeft") -> index
var _bs_val := {}
var _hand_pose := {"L": "relaxed", "R": "relaxed"}
var _curl_now := {"L": _pose_vec("relaxed").duplicate(), "R": _pose_vec("relaxed").duplicate()}   # 12 krommingen, spreiding, duim
var _eye_pitch := 0.0
var _lid_open := 0.82
var _glow := -1.0
var _sg: Array = []
## Motion-capture-basis (zie mocap_layer.gd): proxy-naam -> lokale Basis, plus heupverschuiving (in dijbeenlengtes).
## Leeg = geen mocap (alleen procedureel, zoals eerst). De procedurele lagen komen er bovenop.
var mocap := {}
var mocap_hips := Vector3.ZERO
var floor_y := 0.0                # hoogte van de vloer t.o.v. de wortel
var _shrug_mouth := 0.0
var _shrug_lip := 0.0
var leg_solver := Callable()      # neemt de benen over (opstaan en lopen, zie avatar_leave.gd)
var seat_shift_x := 0.0           # gewicht verleggen: kleine heupverschuiving opzij (m), door AvatarActor
var seat_extra_z := 0.0           # zithouding (review VT-122/124): bekken naar voren/achteren op de zitting (m, begrensd)
var stance_spread := 0.0          # beenstand (review VT-129): voeten iets uiteen (m, begrensd)
var leg_tap := {"Left": 0.0, "Right": 0.0}   # tikken met de tenen (rad), per voet, door AvatarActor
var _foot_lock := {}              # "Left"/"Right" -> vergrendelde enkelpositie (wortel-ruimte)
var curl_open := {"L": 0.0, "R": 0.0}      # 0..1: vingers zoveel rechter dan de houding (HandGuard, rustende hand op het blad)
var curl_rest := {}               # zijde -> per vinger (wijsvinger..pink) 3 hoeken: zoveel krommer is de rusthand al dan die van Rocketbox, en 3: de kromming zelf
var _finger_lift := {"L": [0.0, 0.0, 0.0, 0.0], "R": [0.0, 0.0, 0.0, 0.0]}   # wijsvinger..pink optillen (0..1)
# correcties op de mesh (zie de shaders): elleboogvolume bij buigen en het na-ijlen van een paardenstaart
var body: MeshInstance3D = null
var head_mesh: MeshInstance3D = null
var _elbow_rest := {"L": Vector3.ZERO, "R": Vector3.ZERO}   # rustruimte van de Body-mesh (Z omhoog)
var _elbow_radius := 0.0
var _hair_tail := false
var _sway := Vector3.ZERO
var _sway_vel := Vector3.ZERO
var _head_pos_prev := Vector3.ZERO
var _head_vel_prev := Vector3.ZERO
var _head_prev_ok := false

## Bouwt de rig voor een skelet dat ergens onder `p_root` hangt. `p_face` = mesh met de gezichtsblendshapes (mag null).
static func create(p_root: Node3D, p_skel: Skeleton3D, p_face: MeshInstance3D):
	var r = load("res://game/avatar/rocketbox_rig.gd").new()
	r._setup(p_root, p_skel, p_face)
	return r

## Oogbollen zoveel (m) naar achteren bij gesloten ogen: de hoornvliesbolling van een MetaHuman-oog prikt anders door het
## ooglid als het oog niet recht vooruit staat (UE lost dat op met correctives). Nul bij Rocketbox.
var _eye_tuck := Vector3.ZERO

func set_eye_tuck(m: float) -> void:
	var hb := _bi("Bip01 Head")
	var g := skel.get_bone_rest(hb)
	var p := skel.get_bone_parent(hb)
	while p >= 0:
		g = skel.get_bone_rest(p) * g
		p = skel.get_bone_parent(p)
	# skelet kijkt naar +Z
	_eye_tuck = g.basis.orthonormalized().inverse() * Vector3(0, 0, -m)

## Extra gezichtsmeshes die dezelfde blendshapes volgen (MetaHuman: wenkbrauwen, wimpers). Leeg bij Rocketbox.
var face_followers: Array = []

func _setup(p_root: Node3D, p_skel: Skeleton3D, p_face: MeshInstance3D) -> void:
	root = p_root
	skel = p_skel
	face = p_face
	# skelet-ruimte -> wortel-ruimte (zonder SceneTree)
	var sk_to_root := Transform3D.IDENTITY
	var cur: Node = skel
	while cur != null and cur != root:
		sk_to_root = (cur as Node3D).transform * sk_to_root
		cur = cur.get_parent()
	_root_to_sk = sk_to_root.affine_inverse()
	var n := skel.get_bone_count()
	_bone_parent.resize(n)
	var R: Array = []
	R.resize(n)
	var kids: Array = []
	kids.resize(n)
	for i in n:
		kids[i] = []
	for i in n:
		var p := skel.get_bone_parent(i)
		_bone_parent[i] = p
		var g: Transform3D = skel.get_bone_rest(i)
		if p >= 0:
			g = R[p] * g
			kids[p].append(i)
		R[i] = g
	for i in n:
		R[i] = sk_to_root * R[i]
	# proxy-rustpose: armen, handen en benen recht naar beneden zwaaien (kortste rotatie, dus handpalm naar binnen)
	for s in ["L", "R"]:
		var b := "Bip01 %s " % s
		_swing(R, kids, _bi(b + "UpperArm"), _bi(b + "Forearm"))
		_swing(R, kids, _bi(b + "Forearm"), _bi(b + "Hand"))
		_swing(R, kids, _bi(b + "Hand"), _bi(b + "Finger2"))
		_swing(R, kids, _bi(b + "Thigh"), _bi(b + "Calf"))
		_swing(R, kids, _bi(b + "Calf"), _bi(b + "Foot"))
	# proxy-knopen
	var made := {}
	for pr in PROXIES:
		var bi := _bi(pr[1])
		var node := Node3D.new()
		node.name = pr[0]
		var parent: Node3D = made.get(pr[2], null)
		var ppos: Vector3 = Vector3.ZERO
		if parent != null:
			ppos = R[_bi(PROXIES_BONE(pr[2]))].origin
		node.position = R[bi].origin - ppos
		(parent if parent != null else root).add_child(node)
		made[pr[0]] = node
		bones[pr[0]] = node
		_proxy_order.append(node)
		_proxy_parent[node] = parent
		_map[bi] = {"proxy": node, "g0": R[bi].basis.orthonormalized(), "pos": pr[0] == "Hips"}
	# ogen: proxy's onder het midden tussen de ogen
	var el := _bi("Bip01 LEye")
	var er := _bi("Bip01 REye")
	var head_pos: Vector3 = R[_bi("Bip01 Head")].origin
	var mid: Vector3 = (R[el].origin + R[er].origin) * 0.5 if el >= 0 and er >= 0 else head_pos + Vector3(0, 0.09, -0.08)
	head_holder = Node3D.new()
	head_holder.name = "HeadHolder"
	head_holder.position = mid - head_pos
	bones["Head"].add_child(head_holder)
	_proxy_order.append(head_holder)
	_proxy_parent[head_holder] = bones["Head"]
	for pair in [["EyeL", el], ["EyeR", er]]:
		if pair[1] < 0:
			continue
		var e := Node3D.new()
		e.name = pair[0]
		e.position = R[pair[1]].origin - mid
		head_holder.add_child(e)
		eyes.append(e)
		_proxy_order.append(e)
		_proxy_parent[e] = head_holder
		_map[pair[1]] = {"proxy": e, "g0": R[pair[1]].basis.orthonormalized(), "pos": false}
	# schouders ophalen: de actor verschuift UpperArm; dat wordt een kleine rotatie van het sleutelbeen
	for s in ["Left", "Right"]:
		var cl := _bi("Bip01 %s Clavicle" % s.left(1))
		_map[cl]["shrug"] = bones[s + "UpperArm"]
		_map[cl]["base"] = bones[s + "UpperArm"].position
	# vingers: kromming in de handruimte van de proxy
	for s in ["L", "R"]:
		var hand: Node3D = bones[("Left" if s == "L" else "Right") + "Hand"]
		for f in 5:
			for k in 3:
				var nm := "Bip01 %s Finger%d%s" % [s, f, "" if k == 0 else str(k)]
				var fi := _bi(nm)
				if fi < 0:
					continue
				_map[fi] = {"proxy": hand, "g0": R[fi].basis.orthonormalized(), "pos": false, "finger": f, "seg": k, "side": s}
	# maten voor de actor (zelfde sleutels als de procedurele rig)
	var b := "Bip01 R "
	var pel: Vector3 = R[_bi("Bip01 Pelvis")].origin
	var ua: Vector3 = R[_bi(b + "UpperArm")].origin
	dims["upper_len"] = ua.distance_to(R[_bi(b + "Forearm")].origin)
	dims["fore_len"] = R[_bi(b + "Forearm")].origin.distance_to(R[_bi(b + "Hand")].origin)
	dims["thigh_len"] = R[_bi(b + "Thigh")].origin.distance_to(R[_bi(b + "Calf")].origin)
	dims["shin_len"] = R[_bi(b + "Calf")].origin.distance_to(R[_bi(b + "Foot")].origin)
	dims["ankle_h"] = R[_bi(b + "Foot")].origin.y
	dims["shoulder"] = absf(ua.x)
	dims["shoulder_y"] = ua.y - pel.y
	dims["hips_standing"] = pel.y
	dims["hips_seated"] = SEAT_TOP + SEAT_PELVIS
	dims["stand_drop"] = (dims["upper_len"] + dims["fore_len"]) * 0.975
	dims["stand_out"] = 0.03
	dims["stand_z"] = -0.01
	dims["height"] = R[_bi("Bip01 Head")].origin.y + 0.12
	# blendshapes
	if face != null and face.mesh != null:
		for i in face.mesh.get_blend_shape_count():
			# namen als "01_BrowDownLeft" (ARKit-volgnummer van Rocketbox) -> "BrowDownLeft"
			var bn := String(face.mesh.get_blend_shape_name(i))
			var us := bn.find("_")
			if us > 0 and bn.left(us).is_valid_int():
				bn = bn.substr(us + 1)
			_bs[bn] = i
	_sg.resize(n)
	for s in ["L", "R"]:
		var bi := _bi("Bip01 %s Forearm" % s)
		if bi >= 0:
			var g := skel.get_bone_global_rest(bi)
			# mesh-ruimte is Z-omhoog (skelet: x, y, z -> mesh: x, -z, y)
			_elbow_rest[s] = Vector3(g.origin.x, -g.origin.z, g.origin.y)
	set_stance(true)

## Proxy-naam -> botnaam (voor de ouderpositie).
static func PROXIES_BONE(proxy: String) -> String:
	for pr in PROXIES:
		if pr[0] == proxy:
			return pr[1]
	return ""

## Botindex op Rocketbox-naam ("Bip01 L Hand"). Andere skeletten (MetaHumanRig) vertalen de naam in _bn().
func _bi(n: String) -> int:
	return skel.find_bone(_bn(n))

## Rocketbox-botnaam -> botnaam in dit skelet. Rocketbox zelf: ongewijzigd.
func _bn(n: String) -> String:
	return n

static func _desc(kids: Array, i: int, out: Array) -> void:
	out.append(i)
	for c in kids[i]:
		_desc(kids, c, out)

## Draait bot i (en alles eronder) om zijn gewricht zodat de richting naar `child` recht naar beneden wijst.
func _swing(R: Array, kids: Array, i: int, child: int) -> void:
	if i < 0 or child < 0:
		return
	var pivot: Vector3 = R[i].origin
	var d: Vector3 = R[child].origin - pivot
	if d.length() < 0.0001:
		return
	var q := Quaternion(d.normalized(), Vector3.DOWN)
	var all: Array = []
	_desc(kids, i, all)
	var qb := Basis(q)
	for k in all:
		var t: Transform3D = R[k]
		R[k] = Transform3D(qb * t.basis, pivot + qb * (t.origin - pivot))

# ------------------------------------------------------------------ AvatarRig-methoden

func bone(n: String) -> Node3D:
	return bones.get(n)

func set_hips(y: float, z := 0.0) -> void:
	var pos := Vector3(0, y, z + (SEAT_FORWARD if seated else 0.0))
	if seated and not mocap.is_empty():
		# mocap: kleine heupverschuivingen (gewicht verplaatsen), maar de zitbeenderen blijven op de zitting
		var d: Vector3 = mocap_hips * float(dims["thigh_len"])
		pos += Vector3(clampf(d.x, -0.05, 0.05), clampf(d.y, -0.03, 0.02), clampf(d.z, -0.06, 0.05))
		pos.x += clampf(seat_shift_x, -0.025, 0.025)
		# zithouding: bekken schuift een fractie op de zitting (nooit door de zitting of de rugleuning)
		pos.z += clampf(seat_extra_z, -0.022, 0.04)
		bones["Hips"].basis = mocap.get("Hips", Basis.IDENTITY)
	else:
		bones["Hips"].basis = Basis.IDENTITY
	bones["Hips"].position = pos
	if seated:
		if mocap.is_empty():
			_solve_legs()
		else:
			_solve_legs_mocap()

func set_stance(sit: bool) -> void:
	seated = sit
	for s in ["Left", "Right"]:
		bones[s + "UpperLeg"].basis = Basis.IDENTITY
		bones[s + "LowerLeg"].basis = Basis.IDENTITY
		bones[s + "Foot"].basis = Basis.IDENTITY
	set_hips(dims["hips_seated"] if sit else dims["hips_standing"])

## Zittend zonder mocap: twee-botten-IK per been zodat de voeten plat op de vloer staan, iets voor de knieen.
func _solve_legs() -> void:
	for s in ["Left", "Right"]:
		var sg := -1.0 if s == "Left" else 1.0
		var up: Node3D = bones[s + "UpperLeg"]
		var hip: Vector3 = proxy_xf(up.get_parent()) * up.position
		var tgt := Vector3(hip.x + sg * 0.03, floor_y + float(dims["ankle_h"]), hip.z - FOOT_FORWARD)
		var nb := solve_chain(up, bones[s + "LowerLeg"], bones[s + "Foot"], tgt, Vector3(sg * 0.12, 0.3, -1.0), Basis.IDENTITY, Basis.IDENTITY)
		bones[s + "Foot"].basis = (nb.inverse() * Basis(Vector3.UP, -sg * 0.12)).orthonormalized()

func set_spine(pitch: float, roll := 0.0, yaw := 0.0) -> void:
	var e := Vector3(pitch, yaw, roll)
	bones["SpineLow"].basis = _mb("SpineLow") * Basis.from_euler(e * SPINE_W[0])
	bones["SpineMid"].basis = _mb("SpineMid") * Basis.from_euler(e * SPINE_W[1])
	bones["Spine"].basis = _mb("Spine") * Basis.from_euler(e * SPINE_W[2])
	bones["LeftShoulder"].basis = _mb("LeftShoulder")
	bones["RightShoulder"].basis = _mb("RightShoulder")
	if seated:
		_legs()

func _legs() -> void:
	if leg_solver.is_valid():
		leg_solver.call()
	elif mocap.is_empty():
		_solve_legs()
	else:
		_solve_legs_mocap()

## Waar de enkels nu staan ("Left"/"Right" -> wortel-ruimte).
func ankles() -> Dictionary:
	return {"Left": proxy_xf(bones["LeftFoot"]).origin, "Right": proxy_xf(bones["RightFoot"]).origin}

func _mb(n: String) -> Basis:
	return mocap.get(n, Basis.IDENTITY)

func has_mocap() -> bool:
	return not mocap.is_empty()

## Wereld (wortel-ruimte) van een proxy, zonder SceneTree.
func proxy_xf(n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

## Twee-botten-IK voor een proxy-keten (bovenarm/onderarm/hand of dij/kuit/voet) in wortel-ruimte.
## `want_up`/`want_low`: gewenste wereldbasis (bv. uit mocap) waarvan alleen de draaiing om de lengteas behouden
## blijft; `pole`: richting waarin het middelste gewricht (elleboog/knie) moet wijzen.
## Geeft de nieuwe wereldbasis van het onderste bot terug.
func solve_chain(up: Node3D, low: Node3D, end: Node3D, target: Vector3, pole: Vector3, want_up: Basis, want_low: Basis) -> Basis:
	var pw := proxy_xf(up.get_parent())
	var s: Vector3 = pw * up.position
	var l1 := low.position.length()
	var l2 := end.position.length()
	var v := target - s
	var dist := clampf(v.length(), absf(l1 - l2) + 0.02, l1 + l2 - 0.002)
	var dir := v.normalized() if v.length() > 0.0001 else Vector3.DOWN
	var a := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var perp := pole - dir * pole.dot(dir)
	if perp.length() < 0.0001:
		perp = Vector3.FORWARD - dir * Vector3.FORWARD.dot(dir)
	perp = perp.normalized()
	var e := s + dir * a + perp * h
	var t := s + dir * dist
	var bu := _align(want_up, (e - s).normalized())
	var bl := _align(want_low, (t - e).normalized())
	up.basis = (pw.basis.orthonormalized().inverse() * bu).orthonormalized()
	low.basis = (bu.inverse() * bl).orthonormalized()
	return bl

## Draait basis b zo weinig mogelijk zodat zijn -Y-as (de lengteas van een proxy) langs `d` wijst.
static func _align(b: Basis, d: Vector3) -> Basis:
	var cur := -(b.y.normalized())
	if cur.dot(d) > 0.99999:
		return b
	if cur.dot(d) < -0.9999:
		return Basis(b.x.normalized(), PI) * b
	return Basis(Quaternion(cur, d)) * b

## Zittend met mocap: dij/kuit uit de mocap, maar de enkels op de vloer (voetvergrendeling) en de voetzolen plat.
func _solve_legs_mocap() -> void:
	var par_xf := proxy_xf(bones["LeftUpperLeg"].get_parent())
	var ankle_h: float = dims["ankle_h"]
	for s in ["Left", "Right"]:
		var up: Node3D = bones[s + "UpperLeg"]
		var low: Node3D = bones[s + "LowerLeg"]
		var ft: Node3D = bones[s + "Foot"]
		var mu: Basis = _mb(s + "UpperLeg")
		var ml: Basis = _mb(s + "LowerLeg")
		var mf: Basis = _mb(s + "Foot")
		# voorwaartse kinematica van de mocap
		var hip_w: Vector3 = par_xf * up.position
		var bu_w: Basis = par_xf.basis * mu
		var knee: Vector3 = hip_w + bu_w * low.position
		var bl_w: Basis = bu_w * ml
		var ankle: Vector3 = knee + bl_w * ft.position
		var bf_w: Basis = bl_w * mf
		# enkel op de vloer, voor de zitting langs, binnen bereik
		var sg := -1.0 if s == "Left" else 1.0
		var spread := sg * clampf(stance_spread, -0.03, 0.03)
		var tgt := Vector3(ankle.x + spread, floor_y + ankle_h, clampf(ankle.z, hip_w.z - 0.56, FOOT_MIN_Z))
		var lk: Vector3 = _foot_lock.get(s, tgt)
		# vergrendelen: kleine verschuivingen negeren, een bewuste verplaatsing glijdt er rustig heen
		var gap := lk.distance_to(tgt)
		if gap > 0.035:
			lk = lk.move_toward(tgt, minf(gap - 0.03, 0.012))
		_foot_lock[s] = lk
		var pole: Vector3 = knee - (hip_w + ankle) * 0.5
		pole.z = minf(pole.z, -0.05)
		var nb := solve_chain(up, low, ft, lk, pole, bu_w, bl_w)
		# voetzool plat: alleen de draaiing om de verticale as van de mocap-voet behouden
		var fwd: Vector3 = bf_w * Vector3(0, 0, -1)
		fwd.y = 0.0
		var yaw := atan2(-fwd.x, -fwd.z) if fwd.length() > 0.001 else 0.0
		# voetstand plat; tikken met de tenen is een kleine knik om de voetbrede as
		var toe: float = float(leg_tap.get(s, 0.0))
		ft.basis = (nb.inverse() * (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, toe))).orthonormalized()

## Ademhaling zit al in de rompbeweging van de actor; schalen van de borst zou hoofd en armen meeschalen.
func set_chest_scale(_s: float) -> void:
	pass

func set_arm(side: String, upper: Basis, lower: Basis, hand: Basis) -> void:
	var pre := "Left" if side == "L" else "Right"
	bones[pre + "UpperArm"].basis = upper
	bones[pre + "LowerArm"].basis = lower
	bones[pre + "Hand"].basis = hand

func set_neck_head(neck: Basis, head: Basis) -> void:
	bones["Neck"].basis = _mb("Neck") * neck
	bones["Head"].basis = _mb("Head") * head

func set_hand_pose(side: String, pose: String) -> void:
	if POSES.has(pose):
		_hand_pose[side] = pose

## Vingers optillen (tikken, trommelen) bovenop de handhouding: wijsvinger..pink, 0 = liggen, 1 = ~35 graden omhoog.
func set_finger_lift(side: String, lift: Array) -> void:
	_finger_lift[side] = lift

func get_hand_pose(side: String) -> String:
	return _hand_pose[side]

func set_eye_dir(yaw: float, pitch: float) -> void:
	_eye_pitch = pitch
	for e in eyes:
		e.rotation = Vector3(pitch, yaw, 0)
	_apply_lids()

## open: 0 dicht .. 1 wijd open (0.82 = normaal).
func set_lids(open: float) -> void:
	_lid_open = open
	_apply_lids()

func _apply_lids() -> void:
	var blink := clampf((0.90 - _lid_open) / 0.90, 0.0, 1.0)
	# review VT-081: oogleden volgen een blik omlaag maar weinig, anders verdwijnt de iris in de schaduw
	blink += (1.0 - blink) * clampf(-_eye_pitch * 0.40, 0.0, 0.12)
	var wide := clampf((_lid_open - 0.92) / 0.08, 0.0, 1.0) * 0.6
	_set_bs("EyeBlinkLeft", blink)
	_set_bs("EyeBlinkRight", blink)
	_set_bs("EyeWideLeft", wide)
	_set_bs("EyeWideRight", wide)
	if _eye_tuck != Vector3.ZERO:
		for en in ["Bip01 LEye", "Bip01 REye"]:
			var ei := _bi(en)
			if ei >= 0:
				skel.set_bone_pose_position(ei, skel.get_bone_rest(ei).origin + _eye_tuck * blink)

## inner: -1 fronsen .. +1 verdrietig (binnenkant omhoog); raise: -1 laag .. 1 hoog.
func set_brows(inner: float, raise: float) -> void:
	var down := maxf(-inner, 0.0) * 0.75 + maxf(-raise, 0.0) * 0.35
	_set_bs("BrowDownLeft", down)
	_set_bs("BrowDownRight", down)
	_set_bs("BrowInnerUp", maxf(inner, 0.0) * 0.85 + maxf(raise, 0.0) * 0.25)
	_set_bs("BrowOuterUpLeft", maxf(raise, 0.0) * 0.6)
	_set_bs("BrowOuterUpRight", maxf(raise, 0.0) * 0.6)
	var sneer := clampf((-inner - 0.5) * 0.5, 0.0, 0.3)
	_set_bs("NoseSneerLeft", sneer)
	_set_bs("NoseSneerRight", sneer)

## Kaak open (0..1) en onderlip omhoog (MouthShrugLower, 0..1).
func set_jaw(open: float, shrug_lower := 0.0) -> void:
	_set_bs("JawOpen", open)
	_shrug_lip = shrug_lower
	_set_bs("MouthShrugLower", maxf(_shrug_mouth, _shrug_lip))

## smile: -1 (mondhoeken omlaag) .. 1; asym: 0..1 scheve glimlach (links sterker); press: lippen op elkaar.
func set_mouth(smile: float, asym := 0.0, press := 0.0) -> void:
	var sm := maxf(smile, 0.0)
	var fr := maxf(-smile, 0.0)
	_set_bs("MouthSmileLeft", sm * 0.6)
	_set_bs("MouthSmileRight", sm * 0.6 * (1.0 - asym * 0.75))
	_set_bs("CheekSquintLeft", sm * 0.35)
	_set_bs("CheekSquintRight", sm * 0.35 * (1.0 - asym * 0.6))
	_set_bs("EyeSquintLeft", sm * 0.22)
	_set_bs("EyeSquintRight", sm * 0.22)
	_set_bs("MouthDimpleLeft", sm * 0.25)
	_set_bs("MouthDimpleRight", sm * 0.25 * (1.0 - asym))
	_set_bs("MouthFrownLeft", fr * 0.7)
	_set_bs("MouthFrownRight", fr * 0.7)
	_shrug_mouth = fr * 0.3 + press * 0.15
	_set_bs("MouthShrugLower", maxf(_shrug_mouth, _shrug_lip))
	_set_bs("MouthPressLeft", press * 0.55)
	_set_bs("MouthPressRight", press * 0.55)

func set_glow(g: float) -> void:
	if absf(g - _glow) < 0.004:
		return
	_glow = g
	for m in cloth_mats:
		m.set_shader_parameter("glow", g)

func finalize_rest() -> void:
	pass

func eye_center_world() -> Vector3:
	return head_holder.global_position

func _set_bs(n: String, v: float) -> void:
	var i: int = _bs.get(n, -1)
	if i < 0:
		return
	v = clampf(v, 0.0, 1.0)
	if absf(_bs_val.get(i, -1.0) - v) < 0.002:
		return
	_bs_val[i] = v
	face.set_blend_shape_value(i, v)

## Blendshape-gewicht (voor tests).
func blend_value(n: String) -> float:
	var i: int = _bs.get(n, -1)
	return face.get_blend_shape_value(i) if i >= 0 else 0.0

func has_face_shapes() -> bool:
	return _bs.has("EyeBlinkLeft")

# ------------------------------------------------------------------ proxy -> skelet

## Handhouding als platte lijst: 12 krommingen (vinger * 3 + kootje), spreiding, duim.
static var _pv_cache := {}
static func _pose_vec(pose: String) -> Array:
	if _pv_cache.has(pose):
		return _pv_cache[pose]
	var p: Dictionary = POSES[pose]
	var out: Array = []
	for fc in p["c"]:
		out.append_array(fc)
	out.append(p["sp"])
	out.append(p["t"])
	_pv_cache[pose] = out
	return out

## Zet de proxy-houding om naar botrotaties. Wordt elk frame aangeroepen (Sync-knoop onder het personage).
func sync(dt := 1.0 / 60.0) -> void:
	var k := 1.0 - exp(-12.0 * dt)
	for s in ["L", "R"]:
		var want: Array = _pose_vec(_hand_pose[s])
		var cur: Array = _curl_now[s]
		for j in want.size():
			cur[j] = lerpf(cur[j], want[j], k)
	var pg := {}
	for p in _proxy_order:
		var par = _proxy_parent[p]
		pg[p] = (pg[par] if par != null else Transform3D.IDENTITY) * p.transform
	var n := skel.get_bone_count()
	for i in n:
		var par := _bone_parent[i]
		var pgt: Transform3D = _sg[par] if par >= 0 else Transform3D.IDENTITY
		var m = _map.get(i)
		if m == null:
			_sg[i] = pgt * skel.get_bone_pose(i)
			continue
		var P: Transform3D = pg[m["proxy"]]
		var basis: Basis = P.basis
		if m.has("finger"):
			var side: String = m["side"]
			var cur: Array = _curl_now[side]
			var sg := -1.0 if side == "R" else 1.0
			var f: int = m["finger"]
			if f == 0:
				basis = basis * Basis(Vector3.UP, sg * -cur[13] * (m["seg"] + 1) * 0.5)
			else:
				var ang := 0.0
				for j in int(m["seg"]) + 1:
					ang += cur[(f - 1) * 3 + j]
				if not curl_rest.is_empty():
					var cr: Array = curl_rest[side][f - 1]
					ang = lerpf(ang - float(cr[m["seg"]]), -float(cr[3 + m["seg"]]), curl_open[side])
				ang -= float(_finger_lift[side][f - 1]) * 0.6
				basis = basis * Basis(Vector3.RIGHT, cur[12] * SPREAD_DIR[f - 1]) * Basis(Vector3.BACK, sg * ang)
		elif m.has("shrug"):
			var base: Vector3 = m["base"]
			var now: Vector3 = m["shrug"].position
			if not now.is_equal_approx(base):
				basis = basis * Basis(Quaternion(base.normalized(), now.normalized()))
		basis = basis * m["g0"]
		var tgt: Transform3D = _root_to_sk * Transform3D(basis, P.origin)
		var loc: Transform3D = pgt.affine_inverse() * tgt
		var q := loc.basis.get_rotation_quaternion()
		skel.set_bone_pose_rotation(i, q)
		var pos: Vector3
		if m["pos"]:
			pos = loc.origin
			skel.set_bone_pose_position(i, pos)
		else:
			pos = skel.get_bone_pose_position(i)
		_sg[i] = pgt * Transform3D(Basis(q).scaled(skel.get_bone_pose_scale(i)), pos)
	_update_correctives(dt)

## Elleboogvolume en haar-beweging: kleine correcties op de mesh via de shaders (zie rocketbox_common en
## rocketbox_hair). De elleboog bolt bij het buigen aan de buitenkant op (volume blijft, geen harde knik); het
## laatste stuk haar achter het hoofd ijlt na met een gedempte veer.
func _update_correctives(dt: float) -> void:
	if body != null and _elbow_radius > 0.0:
		for s in ["L", "R"]:
			var pre := "Left" if s == "L" else "Right"
			var ux := proxy_xf(bones[pre + "UpperArm"])
			var lx := proxy_xf(bones[pre + "LowerArm"])
			var hx := proxy_xf(bones[pre + "Hand"])
			var up := lx.origin - ux.origin
			var fo := hx.origin - lx.origin
			var b := 0.0
			if up.length() > 0.001 and fo.length() > 0.001:
				b = clampf(acos(clampf(up.normalized().dot(fo.normalized()), -1.0, 1.0)) / 1.5708, 0.0, 1.0)
			var outer := (ux.origin - lx.origin).normalized() + (hx.origin - lx.origin).normalized()
			if outer.length() < 0.05:
				outer = Vector3(0, 0, 1)
			outer = outer.normalized()
			var bi := _bi("Bip01 %s Forearm" % s)
			var g0: Basis = _map[bi]["g0"] if bi >= 0 and _map.has(bi) else Basis.IDENTITY
			var rel := lx.basis.orthonormalized() * g0.inverse()
			var d_root := rel.inverse() * outer
			var d_mesh := Vector3(-d_root.x, d_root.z, d_root.y)
			body.set_instance_shader_parameter("elbow_%s_dir" % s.to_lower(), d_mesh * (0.024 * b))
	if head_mesh != null and _hair_tail:
		var hx := proxy_xf(bones["Head"])
		if _head_prev_ok and dt > 0.0001:
			var vel := (hx.origin - _head_pos_prev) / dt
			var acc := ((vel - _head_vel_prev) / dt).limit_length(12.0)
			var drive := -acc * 0.5
			_sway_vel += (-_sway * 90.0 - _sway_vel * 10.0 + drive * 90.0) * dt
			_sway = (_sway + _sway_vel * dt).limit_length(0.05)
			_head_vel_prev = vel
		_head_pos_prev = hx.origin
		_head_prev_ok = true
		var bih := _bi("Bip01 Head")
		var g0h: Basis = _map[bih]["g0"] if bih >= 0 and _map.has(bih) else Basis.IDENTITY
		var relh := hx.basis.orthonormalized() * g0h.inverse()
		var d_root := relh.inverse() * _sway
		head_mesh.set_instance_shader_parameter("hair_sway", Vector3(-d_root.x, d_root.z, d_root.y))

## Wereldpositie (wortel-ruimte) van een bot na de laatste sync (voor tests).
func bone_root_pos(bone_name: String) -> Vector3:
	var i := _bi(bone_name)
	return (_root_to_sk.affine_inverse() * _sg[i]).origin if i >= 0 else Vector3.ZERO

## Kind-knoop van het personage die elk frame sync() aanroept, na de AvatarActor.
class Sync extends Node:
	var rig
	func _init() -> void:
		name = "RigSync"
		process_priority = 100
	func _process(dt: float) -> void:
		if rig != null and get_parent() != null and get_parent().is_visible_in_tree():
			rig.sync(dt)
