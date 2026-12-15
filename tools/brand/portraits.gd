extends SceneTree
## Rendert de kleine portretten van de presets voor het scherm "New Session" (assets/avatars/portraits/pNN.png, NN = model).
## Draaien met beeld (niet headless), venster zonder focus: --path . --script tools/brand/portraits.gd

const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Builder = preload("res://game/avatar/rocketbox_avatar_builder.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const Studio = preload("res://game/avatar/avatar_studio.gd")

func _initialize() -> void:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.size = Vector2i(480, 520)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	await process_frame
	var st := Studio.new()
	vp.add_child(st)
	st.build(true)
	st.camera.fov = 11.5
	for c in st.get_children():      # groene achtergrond bij de huisstijl
		if c is MeshInstance3D and c.material_override is StandardMaterial3D and c.material_override.albedo_texture != null:
			c.material_override.albedo_color = Color(0.16, 0.95, 0.85)
	var builder := Builder.new()
	for p in AvatarAppearance.presets():
		var a := Actor.new()
		st.turntable.add_child(a)
		a.setup(builder.build(p), false, 11)
		a.set_rest_gaze(st.camera.global_position)
		for k in 20:
			await process_frame
		var head: Vector3 = a.rig.bone("Head").global_position
		st.camera.position = Vector3(head.x + 0.35, head.y + 0.07, -2.0)
		st.camera.look_at(head + Vector3(0, 0.03, 0), Vector3.UP)
		for k in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(240, 260, Image.INTERPOLATE_LANCZOS)
		img.save_png("res://assets/avatars/portraits/p%02d.png" % int(p.model))
		print("portret ", p.name)
		a.queue_free()
	quit()
