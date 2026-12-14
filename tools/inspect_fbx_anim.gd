extends SceneTree
## Hulpje: toont skelet en animaties van een FBX (voor het retargeten). Gebruik:
##   godot_console --headless --path . --script tools/inspect_fbx_anim.gd -- pad.fbx

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	for p in args:
		var doc := FBXDocument.new()
		var st := FBXState.new()
		var err := doc.append_from_file(p, st)
		print("== ", p, " err=", err)
		var scene: Node = doc.generate_scene(st)
		_walk(scene, 0)
		for ap in scene.find_children("*", "AnimationPlayer", true, false):
			for an in ap.get_animation_list():
				var a: Animation = ap.get_animation(an)
				print("anim ", an, " len=", a.length, " tracks=", a.get_track_count(), " step=", a.step)
				for t in mini(a.get_track_count(), 80):
					print("   ", a.track_get_type(t), " ", a.track_get_path(t), " keys=", a.track_get_key_count(t))
		scene.free()
	quit()

func _walk(n: Node, d: int) -> void:
	if d < 4:
		print("  ".repeat(d), n.name, " ", n.get_class())
	if n is Skeleton3D:
		var sk := n as Skeleton3D
		print("  skeleton bones=", sk.get_bone_count())
		for i in sk.get_bone_count():
			var r := sk.get_bone_rest(i)
			print("    ", i, " ", sk.get_bone_name(i), " p=", sk.get_bone_parent(i), " o=", r.origin, " q=", r.basis.get_rotation_quaternion())
	for c in n.get_children():
		_walk(c, d + 1)
