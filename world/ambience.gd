class_name Ambience
extends Node3D
## Little living-world particles that drift around wherever the camera is looking:
##  - daytime: sunlit dust motes and pollen floating lazily in the air,
##  - dawn and dusk: more of them, warmer, catching the low sun,
##  - night: soft blinking fireflies over the lawns,
##  - now and then a few leaves tumble past on the breeze,
##  - the zombie mood: green spores drifting up from the ground.
## Everything is cheap CPU billboards that follow the camera (no per-frame allocation).

var town: Node
var _motes: CPUParticles3D
var _flies: CPUParticles3D
var _leaves: CPUParticles3D
var _spores: CPUParticles3D
var _mote_mat: StandardMaterial3D
var _t := 0.0

func setup(t: Node) -> void:
	town = t

func _ready() -> void:
	_motes = _cloud(120, 9.0, Vector3(14, 5, 16), _glow_mat(Color(1.0, 0.95, 0.8, 0.55), 0.6), 0.17)
	_mote_mat = _motes.mesh.material
	_motes.gravity = Vector3(0.05, 0.02, 0.0)
	_motes.initial_velocity_min = 0.05
	_motes.initial_velocity_max = 0.25
	_flies = _cloud(60, 6.0, Vector3(13, 1.6, 15), _glow_mat(Color(0.85, 1.0, 0.45, 1.0), 3.0), 0.26)
	_flies.gravity = Vector3.ZERO
	_flies.initial_velocity_min = 0.2
	_flies.initial_velocity_max = 0.6
	var blink := Gradient.new()                    # fade in, blink, fade out
	blink.offsets = PackedFloat32Array([0.0, 0.2, 0.35, 0.5, 0.65, 0.8, 1.0])
	blink.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0.15), Color.WHITE, Color(1, 1, 1, 0.1), Color.WHITE, Color(1, 1, 1, 0)])
	_flies.color_ramp = blink
	_leaves = _cloud(10, 6.0, Vector3(18, 4, 18), _leaf_mat(), 0.3)
	_leaves.gravity = Vector3(1.2, -0.7, 0.4)
	_leaves.angular_velocity_min = -180
	_leaves.angular_velocity_max = 180
	_leaves.particle_flag_rotate_y = true
	_spores = _cloud(80, 5.0, Vector3(18, 0.5, 18), _glow_mat(Color(0.55, 1.0, 0.45, 0.8), 2.2), 0.15)
	_spores.gravity = Vector3(0, 0.6, 0)
	_spores.emitting = false
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	_motes.color_ramp = fade
	_leaves.color_ramp = fade
	_spores.color_ramp = fade

func _cloud(n: int, life: float, box: Vector3, mat: Material, sz: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = n
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.direction = Vector3(0.3, 0.2, 0.1)
	p.spread = 180.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var q := QuadMesh.new()
	q.size = Vector2(sz, sz)
	q.material = mat
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(-box * 1.5, box * 3.0)
	add_child(p)
	return p

func _glow_mat(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = c
	m.albedo_texture = _dot()
	m.emission_enabled = true
	m.emission = Color(c.r, c.g, c.b)
	m.emission_energy_multiplier = energy
	m.disable_receive_shadows = true
	m.no_depth_test = false
	m.disable_fog = true
	return m

func _leaf_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color("#d98b3a")
	m.albedo_texture = _dot()
	m.roughness = 1.0
	return m

static var _dot_tex: Texture2D
static func _dot() -> Texture2D:
	if _dot_tex:
		return _dot_tex
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 32
	gt.height = 32
	_dot_tex = gt
	return gt

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_t += delta
	# centre the clouds a little ahead of the camera, near the ground
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	var c := cam.global_position + fwd.normalized() * 12.0
	var ground: float = town.height_at(c.x, c.z) if town and town.has_method("height_at") else 0.0
	_motes.global_position = Vector3(c.x, ground + 4.0, c.z)
	_flies.global_position = Vector3(c.x, ground + 1.4, c.z)
	_leaves.global_position = Vector3(c.x, ground + 5.0, c.z)
	_spores.global_position = Vector3(c.x, ground + 0.3, c.z)
	var tod: float = town.time_of_day if town and "time_of_day" in town else 0.4
	var spooky: float = town.spooky if town and "spooky" in town else 0.0
	var night := 1.0 if (tod < 0.22 or tod > 0.8) else 0.0
	var golden := clampf(1.0 - minf(absf(tod - 0.28), absf(tod - 0.72)) / 0.06, 0.0, 1.0)
	_motes.emitting = night < 0.5 and spooky < 0.5
	_mote_mat.albedo_color = Color(1.0, 0.96, 0.82, 0.5).lerp(Color(1.0, 0.75, 0.45, 0.9), golden)
	_mote_mat.emission_energy_multiplier = 0.8 + golden * 1.6
	_flies.emitting = night > 0.5 and spooky < 0.5
	_leaves.emitting = night < 0.5 and spooky < 0.5 and fmod(_t, 40.0) < 14.0   # the odd gust
	_spores.emitting = spooky > 0.3
