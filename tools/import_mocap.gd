extends SceneTree
## import_mocap: zet motion-capture (FBX met Bip01-skelet, bv. de Microsoft Rocketbox-animaties, MIT) om naar
## gecomprimeerde Godot-animaties in "proxy-ruimte" van RocketboxRig (zie game/avatar/rocketbox_rig.gd).
##
## Retargeting:
##  1. FBX laden (FBXDocument), het skelet krijgt precies dezelfde RocketboxRig als een personage in het spel.
##     Die rig berekent uit de rustpose van DIT skelet een genormaliseerde rustpose (ledematen recht naar beneden,
##     kijkt naar -Z). Verschillen in rustpose (T-pose/A-pose, botrollen) en botlengtes vallen daarmee weg.
##  2. Per frame: botrotaties -> wereldrotatie per bot -> proxy-rotatie = botrotatie * g0^-1 (omgekeerde van sync()).
##     Opgeslagen als lokale rotatie per proxy (Hips, SpineLow, ..., RightFoot).
##  3. Schaal: de heupverplaatsing wordt t.o.v. een zitreferentie (eerste frame van de *_sit_table_breathe_01-clip
##     van hetzelfde geslacht) opgeslagen en gedeeld door de dijbeenlengte van de bron. Het spel vermenigvuldigt met
##     de dijbeenlengte van het personage (andere lengte = andere verplaatsing).
##  4. Voeten: niet hier. In het spel zet RocketboxRig de voeten met IK op de vloer (voetvergrendeling), met de
##     mocap-voetpositie als richting.
##  5. Optioneel: inkorten (--trim), naadloos maken (begin en eind kruislings overvloeien), frames dunner (fps).
##  6. Animation.compress() en alles in één AnimationLibrary (.res).
##
## Gebruik (vanuit mod\):
##   godot_console --headless --path . --script tools/import_mocap.gd -- --src C:/DEV/GamesDev/velvet-table/work/downloads/rocketbox-anim/src [--all] [--out res://assets/animations/seated.res]

const RbRig = preload("res://game/avatar/rocketbox_rig.gd")

## naam in het spel, bronbestand, loop, fps
const CLIPS := [
	["m_breathe", "m_sit_table_breathe_01", true, 15],
	["m_neutral1", "m_sit_table_idle_neutral_01", true, 15],
	["m_neutral2", "m_sit_table_idle_neutral_02", true, 15],
	["m_relaxed", "m_sit_table_idle_relaxed_01", true, 15],
	["m_waiting", "m_sit_table_idle_waiting_01", true, 15],
	["m_nervous", "m_sit_table_idle_nervous_01", true, 15],
	["m_look", "m_sit_table_idle_look_around", false, 20],
	["m_rollhead", "m_sit_table_idle_roll_head", false, 20],
	["m_touchface", "m_sit_table_idle_touch_face", false, 20],
	["m_scratch", "m_sit_table_idle_scratch_head", false, 20],
	["m_thoughtful", "m_sit_table_gestic_thoughtful", false, 20],
	["m_shrug", "m_sit_table_gestic_shrug_01", false, 20],
	["m_chair_relaxed", "m_sit_chair_idle_relaxed_01", true, 15],
	["f_breathe", "f_sit_table_breathe_01", true, 15],
	["f_neutral1", "f_sit_table_idle_neutral_01", true, 15],
	["f_neutral2", "f_sit_table_idle_neutral_02", true, 15],
	["f_relaxed", "f_sit_table_idle_relaxed_01", true, 15],
	["f_waiting", "f_sit_table_idle_waiting_01", true, 15],
	["f_look", "f_sit_table_idle_look_around", false, 20],
	["f_rollhead", "f_sit_table_idle_roll_head", false, 20],
	["f_touchface", "f_sit_table_idle_touch_face", false, 20],
	["f_touchhair", "f_sit_table_idle_touch_hair", false, 20],
	["f_thoughtful", "f_sit_table_gestic_thoughtful", false, 20],
	["f_shrug", "f_sit_table_gestic_shrug_01", false, 20],
	["f_stretch", "f_sit_table_idle_stretch arms", false, 20],
	["f_chair_relaxed", "f_sit_chair_idle_relaxed_01", true, 15],
]

## Clips voor de emotes (game/avatar/emotes/poser.gd), eigen bestand: --emotes --out res://assets/animations/emotes.res
const EMOTE_CLIPS := [
	["m_shrug1", "m_sit_table_gestic_shrug_01", false, 20],
	["m_shrug2", "m_sit_table_gestic_shrug_02", false, 20],
	["m_yawn", "m_sit_table_idle_yawn", false, 20],
	["m_dust", "m_sit_table_idle_dust", false, 20],
	["m_cough", "m_sit_table_idle_cough", false, 20],
	["f_shrug1", "f_sit_table_gestic_shrug_01", false, 20],
	["f_shrug2", "f_sit_table_gestic_shrug_02", false, 20],
	["f_yawn", "f_sit_table_idle_yawn", false, 20],
	["f_dust", "f_sit_table_idle_dust", false, 20],
	["f_cough", "f_sit_table_idle_cough", false, 20],
]

var _ref := {}         # "m"/"f" -> heuppositie in het referentieframe

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var src := ""
	var out := "res://assets/animations/seated.res"
	var all := false
	var only: PackedStringArray = []
	var i := 0
	while i < args.size():
		match args[i]:
			"--src": src = args[i + 1]; i += 1
			"--out": out = args[i + 1]; i += 1
			"--all": all = true
			"--only": only = args[i + 1].split(","); i += 1
		i += 1
	if src == "":
		printerr("gebruik: --src <map met FBX-bestanden>")
		quit(1)
		return
	var clips: Array = (EMOTE_CLIPS if args.has("--emotes") else CLIPS).duplicate()
	if all:
		clips.clear()
		var d := DirAccess.open(src)
		for f in d.get_files():
			if f.ends_with(".max.fbx"):
				var base := f.trim_suffix(".max.fbx")
				clips.append([base, base, base.contains("breathe") or base.contains("neutral") or base.contains("relaxed") or base.contains("waiting") or base.contains("nervous"), 15])
	var lib := AnimationLibrary.new()
	var t0 := Time.get_ticks_msec()
	# referenties eerst
	for sex in ["m", "f"]:
		_ref[sex] = _hips_ref(src.path_join("%s_sit_table_breathe_01.max.fbx" % sex))
	for c in clips:
		if not only.is_empty() and not only.has(c[0]):
			continue
		var anim := _convert(src.path_join(c[1] + ".max.fbx"), c[0].left(1), c[2], c[3])
		if anim == null:
			printerr("  mislukt: " + c[1])
			continue
		lib.add_animation(c[0], anim)
		print("  %-16s %5.2f s  %d sporen" % [c[0], anim.length, anim.get_track_count()])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out.get_base_dir()))
	var err := ResourceSaver.save(lib, out, ResourceSaver.FLAG_COMPRESS)
	print("opgeslagen %s (%d) in %.1f s, %d clips" % [out, err, (Time.get_ticks_msec() - t0) / 1000.0, lib.get_animation_list().size()])
	quit(0 if err == OK else 1)

## Laadt een FBX en geeft [root, skeleton, animation] (root = wrapper die naar -Z kijkt, zoals in het spel).
func _load(path: String) -> Array:
	var doc := FBXDocument.new()
	var st := FBXState.new()
	if doc.append_from_file(path, st) != OK:
		return []
	var scene: Node3D = doc.generate_scene(st)
	var root := Node3D.new()
	var model := Node3D.new()
	model.rotation.y = PI
	root.add_child(model)
	model.add_child(scene)
	var sk: Skeleton3D = scene.find_child("Skeleton3D", true, false)
	var anim: Animation = null
	for ap in scene.find_children("*", "AnimationPlayer", true, false):
		var l: PackedStringArray = ap.get_animation_list()
		if l.size() > 0:
			anim = ap.get_animation(l[0])
			break
	if sk == null or anim == null:
		root.free()
		return []
	return [root, sk, anim]

## Zet het skelet in de houding op tijd t (alleen botsporen).
func _pose(sk: Skeleton3D, anim: Animation, t: float) -> void:
	for k in anim.get_track_count():
		var p := String(anim.track_get_path(k))
		var c := p.find(":")
		if c < 0:
			continue
		var bi := sk.find_bone(p.substr(c + 1))
		if bi < 0:
			continue
		match anim.track_get_type(k):
			Animation.TYPE_ROTATION_3D:
				sk.set_bone_pose_rotation(bi, anim.rotation_track_interpolate(k, t))
			Animation.TYPE_POSITION_3D:
				sk.set_bone_pose_position(bi, anim.position_track_interpolate(k, t))

## Wereld (wortel-ruimte) transformaties van alle botten.
static func _globals(sk: Skeleton3D, sk_to_root: Transform3D) -> Array:
	var n := sk.get_bone_count()
	var g: Array = []
	g.resize(n)
	for i in n:
		var p := sk.get_bone_parent(i)
		var loc := Transform3D(Basis(sk.get_bone_pose_rotation(i)), sk.get_bone_pose_position(i))
		g[i] = (g[p] if p >= 0 else Transform3D.IDENTITY) * loc
	for i in n:
		g[i] = sk_to_root * g[i]
	return g

## Proxy-houding (naam -> [lokale Basis, wereld-Transform]) uit de botwereldtransformaties.
static func _proxy_pose(rig, sk: Skeleton3D, g: Array) -> Dictionary:
	var world := {}
	var out := {}
	for pr in RbRig.PROXIES:
		var bi := sk.find_bone(pr[1])
		var m: Dictionary = rig._map[bi]
		var wb: Basis = g[bi].basis.orthonormalized() * (m["g0"] as Basis).inverse()
		world[pr[0]] = Transform3D(wb, g[bi].origin)
		var par: String = pr[2]
		var lb: Basis = wb if par == "" else (world[par] as Transform3D).basis.inverse() * wb
		out[pr[0]] = lb.orthonormalized()
	out["_hips_pos"] = world["Hips"].origin
	return out

func _hips_ref(path: String) -> Vector3:
	var l := _load(path)
	if l.is_empty():
		return Vector3.ZERO
	var rig = RbRig.create(l[0], l[1], null)
	_pose(l[1], l[2], 0.0)
	var pp := _proxy_pose(rig, l[1], _globals(l[1], rig._root_to_sk.affine_inverse()))
	var r: Vector3 = pp["_hips_pos"]
	l[0].free()
	return r

func _convert(path: String, sex: String, loop: bool, fps: int) -> Animation:
	var l := _load(path)
	if l.is_empty():
		return null
	var root: Node3D = l[0]
	var sk: Skeleton3D = l[1]
	var src: Animation = l[2]
	var rig = RbRig.create(root, sk, null)
	var sk_to_root: Transform3D = rig._root_to_sk.affine_inverse()
	var thigh: float = rig.dims["thigh_len"]
	var ref: Vector3 = _ref.get(sex, Vector3.ZERO)
	var length := src.length
	var frames := int(floor(length * fps)) + 1
	var poses: Array = []
	for f in frames:
		var t := minf(f / float(fps), length)
		_pose(sk, src, t)
		poses.append(_proxy_pose(rig, sk, _globals(sk, sk_to_root)))
	# naadloos: laatste 0,6 s overvloeien naar het begin
	if loop:
		var blend := mini(int(0.6 * fps), frames / 3)
		for k in blend:
			var w := smoothstep(0.0, 1.0, float(k + 1) / float(blend))
			var fi := frames - blend + k
			var a: Dictionary = poses[fi]
			var b: Dictionary = poses[k]
			var mix := {}
			for key in a:
				if key == "_hips_pos":
					mix[key] = (a[key] as Vector3).lerp(b[key], w)
				else:
					mix[key] = Basis((a[key] as Basis).get_rotation_quaternion().slerp((b[key] as Basis).get_rotation_quaternion(), w))
			poses[fi] = mix
	var anim := Animation.new()
	anim.length = (frames - 1) / float(fps)
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	anim.step = 1.0 / fps
	var tr := {}
	for pr in RbRig.PROXIES:
		var k := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(k, NodePath(pr[0]))
		anim.track_set_interpolation_type(k, Animation.INTERPOLATION_LINEAR)
		tr[pr[0]] = k
	var kp := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(kp, NodePath("Hips"))
	var prev := {}
	for f in frames:
		var t := f / float(fps)
		var pp: Dictionary = poses[f]
		for pr in RbRig.PROXIES:
			var q: Quaternion = (pp[pr[0]] as Basis).get_rotation_quaternion()
			# kortste weg t.o.v. het vorige frame (geen flips bij interpolatie)
			if prev.has(pr[0]) and (prev[pr[0]] as Quaternion).dot(q) < 0.0:
				q = -q
			prev[pr[0]] = q
			anim.rotation_track_insert_key(tr[pr[0]], t, q)
		anim.position_track_insert_key(kp, t, ((pp["_hips_pos"] as Vector3) - ref) / thigh)
	root.free()
	anim.compress()
	return anim
