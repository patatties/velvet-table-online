extends SceneTree
## Meet in de bron-mocap waar ellebogen en polsen liggen t.o.v. het bekken (tafelhoogte van de opname schatten).
## Gebruik: godot_console --headless --path . --script tools/measure_mocap.gd -- <fbx> [...]

const RbRig = preload("res://game/avatar/rocketbox_rig.gd")

func _init() -> void:
	for p in OS.get_cmdline_user_args():
		var l: Array = _load(p)
		if l.is_empty():
			continue
		var rig = RbRig.create(l[0], l[1], null)
		var sk: Skeleton3D = l[1]
		var anim: Animation = l[2]
		var s2r: Transform3D = rig._root_to_sk.affine_inverse()
		var stats := {}
		var n := 0
		var t := 0.0
		while t < anim.length:
			_pose(sk, anim, t)
			var g := _globals(sk, s2r)
			var pel: Vector3 = g[sk.find_bone("Bip01 Pelvis")].origin
			for b in ["Bip01 L Forearm", "Bip01 R Forearm", "Bip01 L Hand", "Bip01 R Hand"]:
				var o: Vector3 = g[sk.find_bone(b)].origin - pel
				var a: Array = stats.get(b, [])
				a.append(o)
				stats[b] = a
			t += 0.25
			n += 1
		print(p.get_file())
		for b in stats:
			var ys: Array = stats[b].map(func(v): return v.y)
			var zs: Array = stats[b].map(func(v): return v.z)
			ys.sort()
			zs.sort()
			print("  %-18s y: min %.3f med %.3f max %.3f   z: med %.3f" % [b, ys[0], ys[ys.size() / 2], ys[-1], zs[zs.size() / 2]])
		l[0].free()
	quit()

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
	var ap: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	return [root, sk, ap.get_animation(ap.get_animation_list()[0])]

func _pose(sk: Skeleton3D, anim: Animation, t: float) -> void:
	for k in anim.get_track_count():
		var p := String(anim.track_get_path(k))
		var c := p.find(":")
		var bi := sk.find_bone(p.substr(c + 1)) if c >= 0 else -1
		if bi < 0:
			continue
		if anim.track_get_type(k) == Animation.TYPE_ROTATION_3D:
			sk.set_bone_pose_rotation(bi, anim.rotation_track_interpolate(k, t))
		elif anim.track_get_type(k) == Animation.TYPE_POSITION_3D:
			sk.set_bone_pose_position(bi, anim.position_track_interpolate(k, t))

func _globals(sk: Skeleton3D, s2r: Transform3D) -> Array:
	var g: Array = []
	g.resize(sk.get_bone_count())
	for i in sk.get_bone_count():
		var p := sk.get_bone_parent(i)
		var loc := Transform3D(Basis(sk.get_bone_pose_rotation(i)), sk.get_bone_pose_position(i))
		g[i] = (g[p] if p >= 0 else Transform3D.IDENTITY) * loc
		g[i] = g[i]
	for i in g.size():
		g[i] = s2r * g[i]
	return g
