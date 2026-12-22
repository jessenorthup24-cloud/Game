extends Node3D
## Renders an album icon per plush into assets/ui/plush/<id>.png (transparent, 192 px).
## Run with the vulkan renderer (tools/qa/shot.sh style): it writes the files and quits.
var ids: Array = []
var meshes := {}
var i := 0
var mi: MeshInstance3D
var vp: SubViewport
var cam: Camera3D
var wait := 0

func _ready() -> void:
	var inst: Node = (load("res://assets/plush/plush.glb") as PackedScene).instantiate()
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		meshes[str(m.name)] = (m as MeshInstance3D).mesh
		ids.append(str(m.name))
	inst.free()
	vp = SubViewport.new()
	vp.size = Vector2i(192, 192)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var w := Node3D.new()
	vp.add_child(w)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.85, 0.85, 0.9)
	e.ambient_light_energy = 0.8
	env.environment = e
	w.add_child(env)
	var l := DirectionalLight3D.new()
	l.rotation = Vector3(-0.7, 0.5, 0)
	l.light_energy = 1.1
	w.add_child(l)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	w.add_child(cam)
	mi = MeshInstance3D.new()
	w.add_child(mi)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/ui/plush"))
	_show()

func _show() -> void:
	var m: Mesh = meshes[ids[i]]
	mi.mesh = m
	mi.rotation.y = 0.5
	var ab := mi.global_transform * m.get_aabb()
	var c := ab.get_center()
	var s := maxf(ab.size.y, maxf(ab.size.x, ab.size.z))
	cam.size = s * 1.15
	cam.position = c + Vector3(0, s * 0.35, s * 2.0)
	cam.look_at(c)
	wait = 3

func _process(_d: float) -> void:
	wait -= 1
	if wait > 0:
		return
	var img := vp.get_texture().get_image()
	img.save_png("res://assets/ui/plush/%s.png" % ids[i])
	i += 1
	if i >= ids.size():
		print("plush icons: ", ids.size())
		get_tree().quit()
		return
	_show()
