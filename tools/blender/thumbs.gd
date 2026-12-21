extends SceneTree
## Render 3/4-view thumbnails of glTF files with transparent background.
## Usage (needs a GPU context, e.g. via xvfb + lavapipe):
##   godot --script res://tools/blender/thumbs.gd -- SRC_DIR OUT_DIR [size=256] [mode=vehicle|prop] [file_filter]
## SRC_DIR contains *.gltf; writes OUT_DIR/<basename>.png

var src := ""
var out := ""
var size := 256
var mode := "vehicle"
var vp: SubViewport
var cam: Camera3D
var holder: Node3D

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	src = a[0]; out = a[1]
	if a.size() > 2: size = int(a[2])
	if a.size() > 3: mode = a[3]
	var filt := a[4] if a.size() > 4 else ""
	DirAccess.make_dir_recursive_absolute(out)
	vp = SubViewport.new()
	vp.size = Vector2i(size, size)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.88, 0.95)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	var we := WorldEnvironment.new(); we.environment = env; vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0); sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.96, 0.9)
	vp.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 200, 0); fill.light_energy = 0.35
	vp.add_child(fill)
	cam = Camera3D.new(); cam.fov = 30; vp.add_child(cam)
	holder = Node3D.new(); vp.add_child(holder)
	var files: Array = []
	for f in DirAccess.get_files_at(src):
		if f.ends_with(".gltf") or f.ends_with(".glb"):
			if filt == "" or f.match(filt):
				files.append(f)
	files.sort()
	_run(files)

func _run(files: Array) -> void:
	await process_frame
	await process_frame
	for f in files:
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(src.path_join(f), st, 0, src) != OK:
			print("FAIL ", f); continue
		var scene := doc.generate_scene(st)
		holder.add_child(scene)
		var aabb := _aabb(scene)
		var c := aabb.get_center()
		var r := aabb.size.length() * 0.5
		var dir := Vector3(0.95, 0.72, -1.15).normalized() if mode == "vehicle" else Vector3(0.9, 0.8, 1.1).normalized()
		var dist := r / sin(deg_to_rad(cam.fov * 0.5)) * 0.92
		cam.near = max(0.05, dist - r * 2.0); cam.far = dist + r * 2.0
		cam.look_at_from_position(c + dir * dist, c, Vector3.UP)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.save_png(out.path_join(f.get_basename() + ".png"))
		scene.queue_free()
		await process_frame
	print("THUMBS DONE ", files.size())
	quit()

func _aabb(n: Node) -> AABB:
	var res := AABB(); var first := true
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var b := mi.global_transform * mi.get_aabb()
		if first: res = b; first = false
		else: res = res.merge(b)
	return res
