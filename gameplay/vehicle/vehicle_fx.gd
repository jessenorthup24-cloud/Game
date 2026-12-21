class_name VehicleFX
extends Node3D
## Exhaust puffs, off-road dust, skid marks and the switch "poof" for a vehicle.

const SKID_MAX := 360

var exhaust: CPUParticles3D
var dust_l: CPUParticles3D
var dust_r: CPUParticles3D
var _skid_mm: MultiMesh
var _skid_node: MultiMeshInstance3D
var _skid_i := 0
var _last_skid := {}
var _model: VehicleModel

func setup(model: VehicleModel) -> void:
	_model = model
	for c in get_children():
		c.queue_free()
	var sz := model.size
	var rear_z := model.aabb.end.z
	exhaust = _make_puffs(Color(0.92, 0.92, 0.95, 0.55), 0.22, 0.9)
	exhaust.position = Vector3(sz.x * 0.25 if not model.is_bike else 0.15, 0.35, rear_z + 0.05)
	exhaust.direction = Vector3(0, 0.4, 1)
	exhaust.amount = 10
	add_child(exhaust)
	dust_l = _make_puffs(Color(0.78, 0.68, 0.5, 0.6), 0.45, 1.0)
	dust_r = _make_puffs(Color(0.78, 0.68, 0.5, 0.6), 0.45, 1.0)
	var hx := sz.x * 0.4
	dust_l.position = Vector3(-hx, 0.15, rear_z - 0.4)
	dust_r.position = Vector3(hx, 0.15, rear_z - 0.4)
	for d in [dust_l, dust_r]:
		d.direction = Vector3(0, 0.6, 1)
		d.amount = 14
		d.emitting = false
		add_child(d)
	if _skid_node == null:
		_skid_mm = MultiMesh.new()
		_skid_mm.transform_format = MultiMesh.TRANSFORM_3D
		_skid_mm.use_colors = true
		var q := QuadMesh.new()
		q.size = Vector2(0.28, 0.5)
		q.orientation = PlaneMesh.FACE_Y
		_skid_mm.mesh = q
		_skid_mm.instance_count = SKID_MAX
		_skid_mm.visible_instance_count = 0
		_skid_node = MultiMeshInstance3D.new()
		_skid_node.multimesh = _skid_mm
		var m := GP.mat(Color(0.12, 0.12, 0.14, 0.35), true)
		m.vertex_color_use_as_albedo = true
		_skid_node.material_override = m
		_skid_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_skid_node.top_level = true
		add_child.call_deferred(_skid_node)

func _make_puffs(col: Color, sz: float, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var sm := SphereMesh.new()
	sm.radius = sz * 0.5
	sm.height = sz
	sm.radial_segments = 8
	sm.rings = 4
	var m := GP.mat(col, false)
	m.vertex_color_use_as_albedo = true
	sm.material = m
	p.mesh = sm
	p.lifetime = life
	p.local_coords = false
	p.spread = 25.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.4
	p.gravity = Vector3(0, 0.6, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1, 0.0))
	p.scale_amount_curve = curve
	var g := Gradient.new()
	g.set_color(0, col)
	g.set_color(1, Color(col.r, col.g, col.b, 0.0))
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

## throttle 0..1, speed m/s, offroad bool, skidding 0..1
func update_fx(throttle: float, speed: float, offroad: bool, skid: float) -> void:
	if exhaust:
		exhaust.emitting = absf(speed) < 9.0 or throttle > 0.5
		exhaust.amount = 10
	var dusty := offroad and absf(speed) > 3.0
	if dust_l:
		dust_l.emitting = dusty or (skid > 0.5 and absf(speed) > 6.0)
		dust_r.emitting = dust_l.emitting
	if skid > 0.35 and absf(speed) > 5.0 and not offroad and _model and not _model.is_bike:
		_drop_skids()
	else:
		_last_skid.clear()

func _drop_skids() -> void:
	if _skid_mm == null or _model == null:
		return
	var hx := _model.size.x * 0.38
	var rz := _model.wheel_base * 0.5
	for side in [-1, 1]:
		var p := global_transform * Vector3(hx * side, 0.03, rz)
		var key: int = side
		if _last_skid.has(key) and (_last_skid[key] as Vector3).distance_to(p) < 0.4:
			continue
		_last_skid[key] = p
		var basis := Basis(Vector3.UP, global_rotation.y)
		_skid_mm.set_instance_transform(_skid_i, Transform3D(basis, p))
		_skid_mm.set_instance_color(_skid_i, Color(1, 1, 1, 1))
		_skid_i = (_skid_i + 1) % SKID_MAX
		_skid_mm.visible_instance_count = maxi(_skid_mm.visible_instance_count, _skid_i if _skid_mm.visible_instance_count < SKID_MAX else SKID_MAX)

func clear_skids() -> void:
	if _skid_mm:
		_skid_mm.visible_instance_count = 0
		_skid_i = 0

## A cute cloud burst at a world position (vehicle switch, pops).
static func poof(parent: Node, pos: Vector3, col := Color(1, 1, 1, 0.9), scale_ := 1.0, count := 18) -> void:
	var p := CPUParticles3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5 * scale_
	sm.height = 1.0 * scale_
	sm.radial_segments = 8
	sm.rings = 4
	var m := GP.mat(col)
	m.vertex_color_use_as_albedo = true
	sm.material = m
	p.mesh = sm
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = count
	p.lifetime = 0.8
	p.direction = Vector3(0, 1, 0)
	p.spread = 90.0
	p.initial_velocity_min = 3.0 * scale_
	p.initial_velocity_max = 6.0 * scale_
	p.damping_min = 6.0
	p.damping_max = 9.0
	p.gravity = Vector3(0, 1.0, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 1.0 * scale_
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(0.25, 1.0))
	curve.add_point(Vector2(1, 0.0))
	p.scale_amount_curve = curve
	var g := Gradient.new()
	g.set_color(0, col)
	g.set_color(1, Color(col.r, col.g, col.b, 0.0))
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.get_tree().create_timer(1.5).timeout.connect(p.queue_free)

## Little star sparkle burst (pickups, completions).
static func sparkle(parent: Node, pos: Vector3, col := Color(1.0, 0.85, 0.3), count := 24) -> void:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.35, 0.35)
	var m := GP.mat(col, true)
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = m
	p.mesh = q
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = count
	p.lifetime = 0.9
	p.direction = Vector3(0, 1, 0)
	p.spread = 180.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0, -6.0, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1.0))
	curve.add_point(Vector2(1, 0.0))
	p.scale_amount_curve = curve
	var g := Gradient.new()
	g.set_color(0, col)
	g.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.get_tree().create_timer(1.5).timeout.connect(p.queue_free)
