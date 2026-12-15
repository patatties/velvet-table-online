extends "rocketbox_rig.gd"
## MetaHumanRig: dezelfde proxy-interface als RocketboxRig, maar voor een Epic MetaHuman (UE5-mannequin-skelet:
## pelvis, spine_01..05, neck_01/02, head, clavicle_l, upperarm_l, lowerarm_l, hand_l, thumb_01_l .. pinky_03_l,
## thigh_l, calf_l, foot_l, ball_l, plus twist-botten). De gezichtsbotten zijn bij het importeren weggebakken tot
## ARKit-blendshapes (tools/import_metahuman.gd); alleen de oogbollen ("FACIAL_L_Eye"/"FACIAL_R_Eye") blijven botten.
##
## Werkt via de Rocketbox-botnamen: _bn() vertaalt "Bip01 L Hand" naar "hand_l", zodat mocap (proxy-ruimte),
## gebaren, IK, rusthoudingen, ademhaling en blik zonder wijziging meedoen. Wat erbij komt:
##   - twist-botten: een deel van de pols- en schouderrol gaat naar upperarm/lowerarm_twist_0N (geen "candy wrapper");
##   - blendshapes worden doorgezet naar de volgers (wenkbrauwen/wimpers, als die aparte meshes zijn).

const NAMES := {
	"Bip01 Pelvis": "pelvis", "Bip01 Spine": "spine_01", "Bip01 Spine1": "spine_03", "Bip01 Spine2": "spine_05",
	"Bip01 Neck": "neck_01", "Bip01 Head": "head", "Bip01 LEye": "FACIAL_L_Eye", "Bip01 REye": "FACIAL_R_Eye",
}
const SIDE_NAMES := {
	"Clavicle": "clavicle", "UpperArm": "upperarm", "Forearm": "lowerarm", "Hand": "hand",
	"Thigh": "thigh", "Calf": "calf", "Foot": "foot", "Toe0": "ball",
}
const FINGERS := ["thumb", "index", "middle", "ring", "pinky"]
## twist-bot, ouder-arm, aandeel van de rol om de lengteas (pols voor de onderarm, bovenarm-rol voor de bovenarm)
const TWIST := [
	["lowerarm_twist_01", "hand", 0.66],
	["lowerarm_twist_02", "hand", 0.33],
	["upperarm_twist_01", "upperarm", -0.5],
	["upperarm_twist_02", "upperarm", -0.25],
]

var _twist: Array = []            # [twist-index, bron-index, aandeel, as (lokaal t.o.v. de ouder)]
var _name_cache := {}

static func create_mh(p_root: Node3D, p_skel: Skeleton3D, p_face: MeshInstance3D):
	var r = load("res://game/avatar/metahuman_rig.gd").new()
	r._setup(p_root, p_skel, p_face)
	r._setup_twist()
	return r

## De rusthand van een MetaHuman is krommer dan die van Rocketbox, waarvoor de handhoudingen (POSES) gemaakt zijn. Meet per
## vingerkootje hoeveel; sync() haalt dat van de houding af. Alleen voor gemaakte personages (CreatorAvatarBuilder).
func measure_curl_rest() -> void:
	for s in ["L", "R"]:
		var hb: int = _bi("Bip01 %s Hand" % s)
		var sg := -1.0 if s == "R" else 1.0         # handpalmkant langs X
		var out := []
		for f in range(1, 5):
			var xf := Transform3D(_map[hb]["g0"], Vector3.ZERO)
			var org := []
			var stop := hb
			for k in 3:
				var b: int = _bi("Bip01 %s Finger%d%s" % [s, f, "" if k == 0 else str(k)])
				var path := []
				var c := b
				while c != stop:
					path.push_front(c)            # tussenbotten (middenhand) tellen mee
					c = skel.get_bone_parent(c)
				for q in path:
					xf = xf * skel.get_bone_rest(q)
				org.append(xf.origin)
				stop = b
			var d1: Vector3 = org[1] - org[0]
			var d2: Vector3 = org[2] - org[1]
			var a2 := atan2(sg * d2.x, -d2.y)
			var a1 := atan2(sg * d1.x, -d1.y)
			out.append([maxf(a1 - 0.24, 0.0), maxf(a2 - 0.43, 0.0), maxf(a2 + 0.1 - 0.45, 0.0), a1, a2, a2 + 0.1])
		curl_rest[s] = out

## "Bip01 L Hand" -> "hand_l", "Bip01 R Finger12" -> "index_03_r", "Bip01 L Toe0" -> "ball_l".
func _bn(n: String) -> String:
	if _name_cache.has(n):
		return _name_cache[n]
	var out := n
	if NAMES.has(n):
		out = NAMES[n]
	elif n.begins_with("Bip01 L ") or n.begins_with("Bip01 R "):
		var side := "_l" if n[6] == "L" else "_r"
		var rest := n.substr(8)
		if SIDE_NAMES.has(rest):
			out = SIDE_NAMES[rest] + side
		elif rest.begins_with("Finger") and rest.length() >= 7:
			var f := int(rest[6])
			var seg := int(rest[7]) if rest.length() >= 8 else 0
			if f >= 0 and f < FINGERS.size():
				out = "%s_%02d%s" % [FINGERS[f], seg + 1, side]
	_name_cache[n] = out
	return out

func _setup_twist() -> void:
	for s in ["_l", "_r"]:
		var ua := skel.find_bone("upperarm" + s)
		var la := skel.find_bone("lowerarm" + s)
		var hd := skel.find_bone("hand" + s)
		if ua < 0 or la < 0 or hd < 0:
			continue
		var fore_dir: Vector3 = skel.get_bone_rest(hd).origin.normalized()     # onderarm-as in onderarm-ruimte
		var upper_dir: Vector3 = skel.get_bone_rest(la).origin.normalized()    # bovenarm-as in bovenarm-ruimte
		for t in TWIST:
			var ti := skel.find_bone(t[0] + s)
			if ti < 0:
				continue
			var from_hand: bool = t[1] == "hand"
			var src := hd if from_hand else ua
			# as waarom de bron rolt, in de eigen (rust)ruimte van de bron
			var src_axis: Vector3 = (skel.get_bone_rest(hd).basis.inverse() * fore_dir) if from_hand else upper_dir
			# dezelfde as in de ruimte van het twist-bot (ouder: onderarm resp. bovenarm)
			var par_dir: Vector3 = fore_dir if from_hand else upper_dir
			var tw_rest: Basis = skel.get_bone_rest(ti).basis
			_twist.append({"bone": ti, "src": src, "w": float(t[2]), "rest": tw_rest.get_rotation_quaternion(),
				"src_axis": src_axis.normalized(), "axis": (tw_rest.inverse() * par_dir).normalized()})

## Rolhoek (radialen, -PI..PI) van quaternion q om as `ax` (swing-twist-decompositie).
static func twist_angle(q: Quaternion, ax: Vector3) -> float:
	var d := Vector3(q.x, q.y, q.z).dot(ax)
	var ang := 2.0 * atan2(d, q.w)
	return wrapf(ang, -PI, PI)

func sync(dt := 1.0 / 60.0) -> void:
	super.sync(dt)
	# twist-botten: het rol-deel (om de lengteas) van de pols- of bovenarmrotatie t.o.v. de rust
	for t in _twist:
		var src: int = t["src"]
		var rel: Quaternion = skel.get_bone_rest(src).basis.get_rotation_quaternion().inverse() * skel.get_bone_pose_rotation(src)
		var ang := twist_angle(rel, t["src_axis"])
		skel.set_bone_pose_rotation(t["bone"], t["rest"] * Quaternion(t["axis"], ang * float(t["w"])))

func _set_bs(n: String, v: float) -> void:
	super._set_bs(n, v)
	if face_followers.is_empty():
		return
	v = clampf(v, 0.0, 1.0)
	for f in face_followers:
		var mi: MeshInstance3D = f
		var i := mi.find_blend_shape_by_name(n)
		if i >= 0:
			mi.set_blend_shape_value(i, v)
