extends Node
## Je eigen personage (stoel 0) en wat je er zelf van ziet:
##   FP    de stoelcamera, dus vanuit je eigen ogen: alleen je armen en handen, en alleen als ze iets doen (kaarten
##         optillen, kloppen, inzetten, folden, de pot pakken). Daartussen liggen ze in je schoot, buiten beeld.
##   FULL  elke andere camera (bovenaanzicht, filmisch shot): een gewoon, volledig personage op zijn stoel. In het
##         bovenaanzicht zit het rustig achterover met de handen laag, zodat kaarten, fiches en bord vrij blijven.
## Welke van de twee volgt uit de afstand van de camera tot de eigen ogen, dus elk shot klopt vanzelf.
## De armen zijn een uitsnede van de eigen huid van het personage (driehoeken die aan de armbotten hangen), op hetzelfde
## skelet: kleding, huidkleur en lengte kloppen voor elk personage en elk skelet met een "upperarm"-bot per kant.

const ArmFit = preload("own_arm_fit.gd")

const FP := 0
const FULL := 1
const LEAVE := 0.65          # zo ver (m) van de eigen ogen: het hele personage
const ENTER := 0.55          # op de terugweg pas hierbinnen weer alleen de armen
const FP_SPEED := 1.35       # je eigen gebaar loopt wat vlotter dan dat van de anderen: je hebt al gekozen
const REST := "lap"
const FAR := 0.40            # staat de stoelcamera verder (m) achter de ogen dan dit, dan zou een arm uitgerekt moeten worden om
                             # het beeld uit te lopen: dan geen arm, kaarten en fiches bewegen zelf

const CUT_META := "own_arms"
const CUSTOM_FORMAT := 0xFFF << Mesh.ARRAY_FORMAT_CUSTOM_BASE      # vier kanalen van drie bits
const CUT := 0.12            # de armen beginnen net onder de schouder (0 = schouder, 1 = elleboog)

const TAIL := 0.45           # zo ver (m) loopt de snijrand door langs de romp: geen open mouw in beeld

var view
var mode := -1
var _arms_on := false        # armen tonen: ligt vast zolang een gebaar loopt
var _in_gesture := false
const ARM_FADE := 0.16       # een arm komt en gaat vloeiend (s): hij schuift van onderaf in beeld (OwnArmFit) en wordt meteen dichter
var _seen := {"R": 0.0, "L": 0.0}      # 0 weg .. 1 helemaal te zien
var _actor = null            # personage waarvoor de uitsnede gemaakt is
var _body: Array = []        # gewone meshes van het personage (en van de stoel)
var _arms: Array = []        # uitgesneden armen: [MeshInstance3D, "R"/"L", ArmFit]

func setup(p_view) -> void:
	view = p_view
	process_priority = 40    # na de personages, voor TableView
	refresh()

func actor():
	return view.seats[0].get("actor") if not view.seats.is_empty() else null

## Zijn de handen nu bezig? Dan horen de armen in beeld en blijft de stoelcamera op zijn plek.
func busy() -> bool:
	var a = actor()
	return mode == FP and a != null and is_instance_valid(a) and maxf(a.gw_r, a.gw_l) > 0.01

func full() -> bool:
	return mode == FULL

## Zie je jezelf je handen gebruiken? Nee: de stoelcamera staat te ver weg voor alleen armen.
func hands_seen() -> bool:
	return mode == FULL or _near()

func _near() -> bool:
	var cm = view.get("camera_mode")
	if cm == "first_person":
		return true                       # eigen ogen: armen horen bij de eerste persoon
	var cd = view.get("camera_director")
	if cm == "dynamic" and cd != null and cd.active:
		return true                       # regie-beat (bv. check/peek/kaarten) staat dicht bij de actie
	return view.seat_cam_back() <= FAR

## Kijkt de speler echt vanuit zijn stoel? In een shot of het bovenaanzicht kan de camera ook vlak bij de ogen staan (het
## shot op de eigen stapel, de runout-camera aan een kleine tafel): daar horen geen losse armen in beeld.
func _from_seat() -> bool:
	return not view.overview and not view.cinema.active

## Welke standen de camera buiten je eigen ogen zetten: het bovenaanzicht, orbit en de vier windrichtingen (compass).
## Daarin staat je eigen personage als gewoon, volledig lichaam op zijn stoel (ook als de camera toevallig dicht bij de
## eigen stoel staat, zoals bij de zuidelijke compass-stand). Alleen `first_person` verbergt het lichaam (alleen armen),
## en `dynamic` houdt de bestaande dichtheidslogica aan de hand van de afstand tot de eigen ogen.
const BODY_MODES := ["overview", "orbit", "west", "east", "north", "south"]

func _process(dt: float) -> void:
	refresh()

func refresh() -> void:
	var a = actor()
	if a == null or not is_instance_valid(a) or view.rig == null:
		return
	if a != _actor:
		_adopt(a)
	var mode_name = view.get("camera_mode")      # null bij de minimale testview: dan de afstandslogica
	var d: float = view.rig.transform.origin.distance_to(view.SEAT_CAM_POS)
	var want := mode
	if view.debug_pose != null:
		want = FULL
	elif mode_name in BODY_MODES:
		want = FULL                            # overview / orbit / compass: eigen avatar zichtbaar
	elif mode_name == "first_person":
		want = FP                              # alleen armen, geen lichaam
	elif d > LEAVE:
		want = FULL
	elif d < ENTER or mode < 0:
		want = FP
	if want != mode:
		mode = want
		_apply()
	if mode == FP:
		_show_arms(view.get_process_delta_time() if view.is_inside_tree() else 0.0)

func _apply() -> void:
	var fp := mode == FP
	for m in _body:
		if is_instance_valid(m[0]):
			m[0].visible = m[1] and not fp
	_show_arms()
	_actor.first_person = fp
	_actor.unseen = fp
	view.own_body_changed()

## Alleen de arm die iets doet. Of er een arm komt, staat bij het begin van het gebaar vast en wisselt niet halverwege.
func _show_arms(dt := 0.0) -> void:
	var now := maxf(_actor.gw_r, _actor.gw_l) > 0.01
	if now != _in_gesture or not now:
		_in_gesture = now
		_arms_on = _near()
	var seated: bool = mode == FP and _from_seat()      # een shot of het bovenaanzicht: meteen weg, dat kijkt van buitenaf
	for side in _seen:
		var busy_arm: bool = seated and _arms_on and (_actor.gw_r if side == "R" else _actor.gw_l) > 0.01
		_seen[side] = move_toward(_seen[side], 1.0 if busy_arm else 0.0, dt / ARM_FADE) if seated else 0.0
	for m in _arms:
		var k: float = _seen[m[1]]
		var on := k > 0.0
		if m[0].visible != on:
			m[0].visible = on
		m[0].transparency = 1.0 - smoothstep(0.0, 1.0, k)
		if on and view.camera != null:
			m[2].update(view.camera, _actor.gw_r if m[1] == "R" else _actor.gw_l)

func _adopt(a) -> void:
	_actor = a
	mode = -1
	_body.clear()
	_arms.clear()
	a.settle_low(REST, FP_SPEED)
	var root: Node3D = view.seats[0]["root"]
	for c in root.get_children():
		if c != a and c is Node3D:
			_body.append([c, c.visible])
	for d in a.find_children("ContactShadow*", "Decal", true, false):
		if d.name.ends_with("chair"):
			_body.append([d, true])
	for n in a.avatar.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		_body.append([mi, mi.visible])
		if mi.visible:
			mi.set_meta("own_body", true)      # HandGuard leest de huid ook als die verborgen is
		for arm in arms_of(mi):
			var sk := mi.get_node(mi.skeleton) as Skeleton3D
			var up := upper_arm(sk, arm[1])
			_arms.append([arm[0], arm[1], ArmFit.new(arm[0], sk, up, _lower_arm(sk, up), arm[1], arm[2], _bone_of)])

## De armen van `mi` als eigen meshes op hetzelfde skelet: [[MeshInstance3D, "R"/"L", zoom langs de romp], ...], leeg als er geen arm aan zit.
static func arms_of(mi: MeshInstance3D) -> Array:
	var sk := mi.get_node_or_null(mi.skeleton) as Skeleton3D
	var out: Array = []
	if sk == null or mi.skin == null or not mi.mesh is ArrayMesh:
		return out
	# bewaard op het net zelf: een gemaakt lichaam (character creator) gaat weg met zijn tafel, en de uitsnede dan ook
	if not mi.mesh.has_meta(CUT_META):
		mi.mesh.set_meta(CUT_META, cut_arms(mi.mesh, mi.skin, sk))
	for c in mi.mesh.get_meta(CUT_META):
		var arm := MeshInstance3D.new()
		arm.name = "OwnArm" + c[2]
		arm.mesh = c[0]
		arm.skin = mi.skin
		for k in (c[1] as Array).size():
			arm.set_surface_override_material(k, mi.get_active_material(c[1][k]))
		arm.layers = mi.layers
		arm.visible = false
		mi.get_parent().add_child(arm)
		arm.skeleton = mi.skeleton
		out.append([arm, c[2], c[3]])
	return out

## Per arm [mesh met alleen de driehoeken aan de armbotten, oorspronkelijke oppervlakken, "R"/"L", zoom langs de romp].
static func cut_arms(mesh: ArrayMesh, skin: Skin, sk: Skeleton3D) -> Array:
	var ups := {}              # kant -> bindnummer van de bovenarm
	for b in skin.get_bind_count():
		var bone := _bone_of(skin, sk, b)
		if is_arm_bone(sk, bone) and not is_arm_bone(sk, sk.get_bone_parent(bone)):
			ups[side_of(sk.get_bone_name(bone))] = b
	var out: Array = []
	if ups.size() < 2:
		return out
	var across := (_origin(skin, ups["R"]) - _origin(skin, ups["L"])).normalized()
	for side in ups:
		var c := _cut_arm(mesh, skin, sk, ups[side], across)
		if not c.is_empty():
			out.append([c[0], c[1], side, c[2]])
	return out

static func _cut_arm(mesh: ArrayMesh, skin: Skin, sk: Skeleton3D, up: int, across: Vector3) -> Array:
	var ub := _bone_of(skin, sk, up)
	var arm := PackedByteArray()
	arm.resize(skin.get_bind_count())
	for b in skin.get_bind_count():
		var bone := _bone_of(skin, sk, b)
		while bone >= 0 and bone != ub:
			bone = sk.get_bone_parent(bone)
		arm[b] = 1 if bone == ub else 0
	var s0 := _origin(skin, up)
	var axis := Vector3.ZERO                   # langs de bovenarm, 1 = elleboog
	var low := _bind_of(skin, sk, _lower_arm(sk, ub))
	if low >= 0:
		var d := _origin(skin, low) - s0
		axis = d / d.length_squared()
	# de snijrand hangt aan het bot boven de arm en loopt van daar langs de romp omlaag, onder het beeld uit
	var hold := up
	var far := s0
	var bone := sk.get_bone_parent(ub)
	while bone >= 0:
		var b := _bind_of(skin, sk, bone)
		if b >= 0:
			if hold == up:
				hold = b
			if _origin(skin, b).distance_to(s0) > far.distance_to(s0):
				far = _origin(skin, b)
		bone = sk.get_bone_parent(bone)
	var down := far - s0
	down = (down - across * down.dot(across)).normalized() * TAIL
	var out := ArrayMesh.new()
	var from: Array = []
	for s in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arr := mesh.surface_get_arrays(s)
		if arr[Mesh.ARRAY_BONES] == null or arr[Mesh.ARRAY_WEIGHTS] == null or arr[Mesh.ARRAY_INDEX] == null:
			continue
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var per := bones.size() / maxi(pos.size(), 1)
		var on := PackedByteArray()
		on.resize(pos.size())
		for v in pos.size():
			var sum := 0.0
			for k in per:
				if arm[bones[v * per + k]] == 1:
					sum += w[v * per + k]
			on[v] = 1 if sum > 0.7 and (pos[v] - s0).dot(axis) >= CUT else 0
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		var edge := {}         # plek -> true: hoekpunten die ook aan een weggelaten driehoek zitten (naden zijn dubbel)
		for t in range(0, idx.size(), 3):
			var n := on[idx[t]] + on[idx[t + 1]] + on[idx[t + 2]]
			for k in 3:
				if n == 3:
					keep.append(idx[t + k])
				elif n > 0 and on[idx[t + k]] == 1:
					edge[pos[idx[t + k]].snappedf(0.0005)] = true
		if keep.is_empty():
			continue
		for v in pos.size():
			if on[v] == 1 and edge.has(pos[v].snappedf(0.0005)):
				pos[v] += down
				for k in per:
					bones[v * per + k] = hold
					w[v * per + k] = 1.0 if k == 0 else 0.0
		arr[Mesh.ARRAY_VERTEX] = pos
		arr[Mesh.ARRAY_BONES] = bones
		arr[Mesh.ARRAY_WEIGHTS] = w
		arr[Mesh.ARRAY_INDEX] = keep
		# ook de vorm van de vrije kanalen (CUSTOM0-3) meegeven: sieraden gebruiken die, en zonder weigert Godot het oppervlak
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {},
			(Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0) | (mesh.surface_get_format(s) & CUSTOM_FORMAT))
		from.append(s)
	return [out, from, down] if out.get_surface_count() > 0 else []

static func _bone_of(skin: Skin, sk: Skeleton3D, b: int) -> int:
	return sk.find_bone(skin.get_bind_name(b)) if skin.get_bind_name(b) != &"" else skin.get_bind_bone(b)

## Plek van een bot in de ruimte van het net.
static func _origin(skin: Skin, b: int) -> Vector3:
	return skin.get_bind_pose(b).affine_inverse().origin

static func _plain(n: String) -> String:
	return n.to_lower().replace(" ", "").replace("_", "").replace(".", "")

## "R" of "L" uit een botnaam ("Bip01 R UpperArm", "upperarm_r", "RightUpperArm").
static func side_of(n: String) -> String:
	var p := _plain(n)
	return "R" if p.contains("rupperarm") or p.contains("upperarmr") or p.contains("right") else "L"

## De onderarm onder bovenarm `up`: het kind met de langste keten eronder (niet een draaibotje), of -1.
static func _lower_arm(sk: Skeleton3D, up: int) -> int:
	var best := -1
	var depth := 0
	for c in sk.get_bone_children(up):
		var d := _depth(sk, c)
		if d > depth:
			depth = d
			best = c
	return best

static func _depth(sk: Skeleton3D, bone: int) -> int:
	var d := 0
	for c in sk.get_bone_children(bone):
		d = maxi(d, _depth(sk, c))
	return d + 1

static func _bind_of(skin: Skin, sk: Skeleton3D, bone: int) -> int:
	for b in skin.get_bind_count():
		if _bone_of(skin, sk, b) == bone:
			return b
	return -1

static func upper_arm(sk: Skeleton3D, side: String) -> int:
	for b in sk.get_bone_count():
		if is_arm_bone(sk, b) and not is_arm_bone(sk, sk.get_bone_parent(b)) and side_of(sk.get_bone_name(b)) == side:
			return b
	return -1

## Hoort dit bot bij een arm (bovenarm of iets dat eraan hangt)?
static func is_arm_bone(sk: Skeleton3D, bone: int) -> bool:
	while bone >= 0:
		if _plain(sk.get_bone_name(bone)).contains("upperarm"):
			return true
		bone = sk.get_bone_parent(bone)
	return false

## Tijdens de fade-in alles een paar beelden tonen, zodat het later niet hapert (TableView._warm_up).
func warm_up(on: bool) -> void:
	set_process(not on)
	for m in _body:
		if is_instance_valid(m[0]):
			m[0].visible = m[1] and (on or mode == FULL)
	for m in _arms:
		m[0].visible = on
