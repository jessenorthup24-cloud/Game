extends SceneTree
## Convert one kit zone .glb (from export_kit.py) into per-item ArrayMesh .res files using the shared kit
## materials, render a thumbnail per item and write an info json.
## Usage: godot --script res://tools/blender/kit_process.gd -- ZONE.glb RES_DIR THUMB_DIR INFO.json [thumb_size=128]

var vp: SubViewport
var cam: Camera3D
var mi: MeshInstance3D

func _initialize() -> void:
	_run()

func _run() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	var glb: String = a[0]
	var res_dir: String = a[1]
	var thumb_dir: String = a[2]
	var info_path: String = a[3]
	var size := int(a[4]) if a.size() > 4 else 128
	DirAccess.make_dir_recursive_absolute(res_dir)
	DirAccess.make_dir_recursive_absolute(thumb_dir)
	var kit: Material = load("res://assets/props/kit_mat.tres")
	var glass: Material = load("res://assets/props/kit_glass.tres")
	vp = SubViewport.new()
	vp.size = Vector2i(size, size)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.88, 0.95)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env; vp.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 35, 0); sun.light_energy = 1.2
	vp.add_child(sun)
	cam = Camera3D.new(); cam.fov = 30; vp.add_child(cam)
	mi = MeshInstance3D.new(); vp.add_child(mi)

	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(glb, st) != OK:
		print("FAIL ", glb); quit(); return
	var scene := doc.generate_scene(st)
	var info := {}
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = (n as MeshInstance3D).mesh
		if m == null:
			continue
		var am := m as ArrayMesh
		var tris := 0
		var has_glass := false
		for s in am.get_surface_count():
			var mat := am.surface_get_material(s)
			var is_glass := mat != null and mat.resource_name.contains("glass")
			has_glass = has_glass or is_glass
			am.surface_set_material(s, glass if is_glass else kit)
			var idx = am.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
			tris += (idx.size() / 3) if idx != null else 0
		var nm := String(n.name)
		am.resource_name = nm
		ResourceSaver.save(am, res_dir.path_join(nm + ".res"), ResourceSaver.FLAG_COMPRESS)
		var ab := am.get_aabb()
		info[nm] = {"size": [snappedf(ab.size.x, 0.01), snappedf(ab.size.y, 0.01), snappedf(ab.size.z, 0.01)],
			"min": [snappedf(ab.position.x, 0.01), snappedf(ab.position.y, 0.01), snappedf(ab.position.z, 0.01)],
			"tris": tris, "glass": has_glass}
		# thumbnail
		mi.mesh = am
		var c := ab.get_center()
		var r: float = max(ab.size.length() * 0.5, 0.05)
		var dir := Vector3(0.9, 0.75, 1.1).normalized()
		var dist := r / sin(deg_to_rad(cam.fov * 0.5)) * 0.95
		cam.near = max(0.02, dist - r * 2.0); cam.far = dist + r * 2.0
		cam.look_at_from_position(c + dir * dist, c, Vector3.UP)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(thumb_dir.path_join(nm + ".png"))
	var f := FileAccess.open(info_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(info))
	f.close()
	print("KIT DONE ", glb, " ", info.size())
	scene.free()
	quit()
