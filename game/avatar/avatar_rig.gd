extends RefCounted
## AvatarRig: wat AvatarActor nodig heeft om een personage te bewegen, los van hoe het gebouwd is.
## De procedurele rig bestuurt Node3D-joints (humanoid-botnamen); een glTF-rig zou dezelfde methoden
## op Skeleton3D-bones toepassen. Alle ruimtes: "lichaamsruimte" = lokaal t.o.v. de Hips-joint (kijkt naar -Z, y omhoog).

const HAND_POSES := ["relaxed", "open", "fist_thumb"]

var root: Node3D
var bones := {}                  # naam -> Node3D
var head_holder: Node3D          # schedel-ruimte (oorsprong in het midden van het hoofd)
var eyes: Array = []             # [links, rechts] oogbol-Node3D
var lids: Array = []             # [links, rechts] bovenste ooglid-Node3D
var brows: Array = []            # [links, rechts] wenkbrauw-Node3D
var mouth: MeshInstance3D
var mouth_builder: Callable      # (smile, asym, press) -> ArrayMesh
var hand_meshes := {}            # "L"/"R" -> {pose -> MeshInstance3D}
var stand_only: Array = []          # meshes die alleen staand zichtbaar zijn (rok)
var seat_only: Array = []           # meshes die alleen zittend zichtbaar zijn
var cloth_mats: Array = []       # materialen die kunnen gloeien (aan de beurt)
var dims := {}                   # lengtes voor IK en positioneren
var seated := true
var _eye_rest := []
var _brow_rest := []
var _mouth_key := ""
var _hand_pose := {"L": "relaxed", "R": "relaxed"}

func bone(n: String) -> Node3D:
	return bones.get(n)

## Hips-positie (voor zittend/staand). y = hoogte boven de vloer van het personage.
func set_hips(y: float, z := 0.0) -> void:
	var h: Node3D = bones["Hips"]
	h.position = Vector3(0, y, z)

func set_stance(sit: bool) -> void:
	seated = sit
	var thigh := PI * 0.5 - 0.2 if sit else 0.0          # hoge stoel: dijen iets omlaag, scheen verticaal
	var knee := -(PI * 0.5 - 0.2) if sit else 0.0
	for s in ["Left", "Right"]:
		var sg := -1.0 if s == "Left" else 1.0
		bones[s + "UpperLeg"].rotation = Vector3(thigh, 0, sg * (0.07 if sit else 0.03))
		bones[s + "LowerLeg"].rotation = Vector3(knee, 0, 0)
	set_hips(dims["hips_seated"] if sit else dims["hips_standing"])
	for n in stand_only:
		n.visible = not sit
	for n in seat_only:
		n.visible = sit

func set_spine(pitch: float, roll := 0.0, yaw := 0.0) -> void:
	bones["Spine"].rotation = Vector3(pitch, yaw, roll)

func set_chest_scale(s: float) -> void:
	bones["Spine"].scale = Vector3(1.0 + s, 1.0 + s * 0.4, 1.0 + s)

## side: "L"/"R". Rotaties zijn lokaal (t.o.v. de bovenliggende joint).
func set_arm(side: String, upper: Basis, lower: Basis, hand: Basis) -> void:
	var pre := "Left" if side == "L" else "Right"
	bones[pre + "UpperArm"].basis = upper
	bones[pre + "LowerArm"].basis = lower
	bones[pre + "Hand"].basis = hand

func set_neck_head(neck: Basis, head: Basis) -> void:
	bones["Neck"].basis = neck
	bones["Head"].basis = head

func set_hand_pose(side: String, pose: String) -> void:
	if not hand_meshes[side].has(pose):
		pose = "open" if pose == "flat" or pose == "rake" else "relaxed"   # houdingen van de Rocketbox-rig benaderen
	if _hand_pose[side] == pose:
		return
	_hand_pose[side] = pose
	for k in hand_meshes[side]:
		hand_meshes[side][k].visible = (k == pose)

func get_hand_pose(side: String) -> String:
	return _hand_pose[side]

## Oog kijkrichting: yaw (links/rechts) en pitch (omhoog/omlaag) in radialen, t.o.v. de schedel.
func set_eye_dir(yaw: float, pitch: float) -> void:
	for e in eyes:
		e.rotation = Vector3(pitch, yaw, 0)

## open: 0 dicht .. 1 wijd open.
func set_lids(open: float) -> void:
	var th := lerpf(deg_to_rad(-27.0), deg_to_rad(30.0), clampf(open, 0.0, 1.0))
	for l in lids:
		l.rotation = Vector3(th, 0, 0)

## inner: -1 (naar beneden/fronsend) .. +1 (verdrietig, binnenkant omhoog); raise: -1 (laag) .. 1 (hoog).
func set_brows(inner: float, raise: float) -> void:
	for i in brows.size():
		var sg := -1.0 if i == 0 else 1.0          # links = -x
		var b: Node3D = brows[i]
		var rest: Vector3 = _brow_rest[i]
		b.position = rest + Vector3(0, raise * 0.006 + inner * 0.0012, 0)
		# fronsen: binnenkant omlaag (rotatie om z; links/rechts spiegelen)
		b.rotation = Vector3(0, 0, sg * inner * 0.34 * -1.0)

## Procedurele mond heeft geen kaak-blendshape.
func set_jaw(_open: float, _shrug_lower := 0.0) -> void:
	pass

func set_mouth(smile: float, asym := 0.0, press := 0.0) -> void:
	var key := "%.2f|%.2f|%.2f" % [smile, asym, press]
	if key == _mouth_key or mouth == null or not mouth_builder.is_valid():
		return
	_mouth_key = key
	mouth.mesh = mouth_builder.call(smile, asym, press)

func set_glow(g: float) -> void:
	for m in cloth_mats:
		m.set_shader_parameter("glow", g)

func finalize_rest() -> void:
	_eye_rest = []
	for e in eyes:
		_eye_rest.append(e.position)
	_brow_rest = []
	for b in brows:
		_brow_rest.append(b.position)

## Wereldpositie van het midden tussen de ogen.
func eye_center_world() -> Vector3:
	return (eyes[0].global_position + eyes[1].global_position) * 0.5
