class_name SeeThrough
extends Node
## While you're on foot, things between the camera and you dissolve (world/shaders/see_through.gdshader).
## The town's plain opaque materials are swapped for that shader when you get out and swapped back when
## you drive off, so driving never pays for it. Glass, plants, ground and roads keep their own.

var town: Node3D
var cam: CameraRig
var _slots: Array = []            # [object, surface index or -1 for material_override, original, see-through]
var _twin := {}                   # original material -> see-through twin
var _glowing: Array = []          # [original, twin]: windows and lamps the town dims by the time of day
var _black := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGB8))   # an unset glow map adds nothing
var _on := false
var _w := 0.0
var _shader: Shader = preload("res://world/shaders/see_through.gdshader")

func setup(t: Node3D, c: CameraRig) -> void:
	town = t
	cam = c
	Events.on_foot_changed.connect(_set_on)
	Events.restoration_completed.connect(func(_id: String) -> void: _refresh.call_deferred())

func _set_on(on: bool) -> void:
	if on == _on:
		return
	_on = on
	if on:
		_apply()
	else:
		_revert()

## A project got finished while you were on foot: pick up its new buildings too.
func _refresh() -> void:
	if _on:
		_revert()
		_apply()

func _apply() -> void:
	_slots.clear()
	var seen := {}
	for n in town.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g.material_override:
			_swap(g, -1, g.material_override)
			continue
		var mesh: Mesh = null
		if g is MeshInstance3D:
			mesh = (g as MeshInstance3D).mesh
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh:
			mesh = (g as MultiMeshInstance3D).multimesh.mesh
		if mesh == null:
			continue
		if g is MeshInstance3D:
			for i in (g as MeshInstance3D).get_surface_override_material_count():
				_swap(g, i, (g as MeshInstance3D).get_surface_override_material(i))
		if seen.has(mesh):
			continue
		seen[mesh] = true
		for i in mesh.get_surface_count():
			_swap(mesh, i, mesh.surface_get_material(i))

func _swap(o: Object, i: int, m: Material) -> void:
	var t := _twin_of(m)
	if t == null:
		return
	_slots.append([o, i, m, t])
	_put(o, i, t)

func _revert() -> void:
	for s in _slots:
		if is_instance_valid(s[0]):
			_put(s[0], s[1], s[2])
	_slots.clear()

static func _put(o: Object, i: int, m: Material) -> void:
	if o is Mesh:
		(o as Mesh).surface_set_material(i, m)
	elif i < 0:
		(o as GeometryInstance3D).material_override = m
	else:
		(o as MeshInstance3D).set_surface_override_material(i, m)

func _twin_of(m: Material) -> ShaderMaterial:
	if m == null or not (m is StandardMaterial3D):
		return null
	if _twin.has(m):
		return _twin[m]
	var s := m as StandardMaterial3D
	var plain := s.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED \
		and s.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL and s.next_pass == null \
		and s.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED and not s.uv1_triplanar \
		and not s.normal_enabled and s.cull_mode != BaseMaterial3D.CULL_FRONT and not s.no_depth_test
	var t: ShaderMaterial = null
	if plain:
		t = ShaderMaterial.new()
		t.shader = _shader
		t.set_shader_parameter("albedo", s.albedo_color)
		if s.albedo_texture:
			t.set_shader_parameter("albedo_tex", s.albedo_texture)
		t.set_shader_parameter("uv_scale", s.uv1_scale)
		t.set_shader_parameter("uv_offset", s.uv1_offset)
		t.set_shader_parameter("vertex_tint", 1.0 if s.vertex_color_use_as_albedo else 0.0)
		t.set_shader_parameter("rough", s.roughness)
		t.set_shader_parameter("metal", s.metallic)
		t.set_shader_parameter("spec", s.metallic_specular)
		if s.emission_enabled:
			t.set_shader_parameter("glow", s.emission)
			t.set_shader_parameter("glow_tex", s.emission_texture if s.emission_texture else _black)
			t.set_shader_parameter("glow_multiply", 1.0 if s.emission_operator == BaseMaterial3D.EMISSION_OP_MULTIPLY else 0.0)
			_glowing.append([s, t])
	_twin[m] = t
	return t

func _process(delta: float) -> void:
	if not _on or cam.target == null or not is_instance_valid(cam.target):
		_w = 0.0
		return
	_w = move_toward(_w, 0.0 if cam.is_cinematic() else 1.0, delta * 2.5)
	for g in _glowing:
		g[1].set_shader_parameter("glow_energy", (g[0] as StandardMaterial3D).emission_energy_multiplier)
	var p := cam.target.global_position + Vector3.UP * 0.9
	RenderingServer.global_shader_parameter_set("see_through_at", Vector4(p.x, p.y, p.z, _w))

func _exit_tree() -> void:
	_revert()                 # the meshes are shared resources: hand them back as they were
