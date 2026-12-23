class_name RouteGuide
extends Node3D
## Soft scrolling chevrons along Town.get_route to the current target + a 3D guide arrow above the car.

const SPACING := 4.5
const MAX_CHEV := 56
const SPEED := 6.0
const LANE := 1.8                 # metres right of the centre line, where traffic goes your way

var player: PlayerVehicle
var target: Variant = null
var color := Color(1.0, 0.8, 0.35)
var _route := PackedVector3Array()
var _cum := PackedFloat32Array()
var _len := 0.0
var _phase := 0.0
var _recalc_t := 0.0
var _mm: MultiMesh
var _mmi: MultiMeshInstance3D
var _arrow: MeshInstance3D
var _arrow_yaw := 0.0
var _arrow_vis := 0.0

func _ready() -> void:
	top_level = true
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = Markers.chevron_mesh()
	_mm.instance_count = MAX_CHEV
	_mm.visible_instance_count = 0
	_mmi = MultiMeshInstance3D.new()
	_mmi.multimesh = _mm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(1, 1, 1, 1)
	_mmi.material_override = m
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.add_to_group("gp_marker")
	add_child(_mmi)
	_arrow = MeshInstance3D.new()
	_arrow.mesh = Markers.arrow_mesh()
	var am := StandardMaterial3D.new()
	am.albedo_color = Color(1.0, 0.62, 0.35)
	am.emission_enabled = true
	am.emission = Color(1.0, 0.5, 0.25)
	am.emission_energy_multiplier = 0.35
	am.cull_mode = BaseMaterial3D.CULL_DISABLED
	am.rim_enabled = true
	_arrow.material_override = am
	_arrow.scale = Vector3.ONE * 1.1
	_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arrow.visible = false
	add_child(_arrow)

func set_target(t: Variant, col := Color(1.0, 0.8, 0.35)) -> void:
	target = t
	color = col.lerp(Color.WHITE, 0.25)          # reads better on dark asphalt
	_recalc_t = 0.0
	if t == null:
		_route = PackedVector3Array()
		_mm.visible_instance_count = 0

func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	if target == null:
		_mm.visible_instance_count = 0
		_arrow_vis = move_toward(_arrow_vis, 0.0, delta * 4.0)
		_update_arrow(delta)
		return
	var tpos: Vector3 = target
	_recalc_t -= delta
	if _recalc_t <= 0.0 or _off_route():
		_recalc_t = 1.5
		_rebuild(tpos)
	_phase = fmod(_phase + SPEED * delta, SPACING)
	_place_chevrons()
	var d := GP.flat_dist(player.global_position, tpos)
	_arrow_vis = move_toward(_arrow_vis, 1.0 if d > 9.0 else 0.0, delta * 3.0)
	_update_arrow(delta)

## Is the arrow by the car up and pointing the way along the roads?
func leading() -> bool:
	return target != null and _arrow.visible and _arrow_vis > 0.5 and _route.size() >= 2

func arrow_pos() -> Vector3:
	return _arrow.global_position

func _off_route() -> bool:
	if _route.size() < 2:
		return true
	return GP.flat_dist(_route[0], player.global_position) > 8.0 and _closest_s() > 25.0

func _closest_s() -> float:
	var p := player.global_position
	var best := INF
	var best_s := 0.0
	for i in range(1, _route.size()):
		var c := Geometry3D.get_closest_point_to_segment(p, _route[i - 1], _route[i])
		var d := c.distance_squared_to(p)
		if d < best:
			best = d
			best_s = _cum[i - 1] + c.distance_to(_route[i - 1])
	return best_s

func _rebuild(tpos: Vector3) -> void:
	var r := GP.route(player.global_position, tpos)
	_route = PackedVector3Array()
	_route.append(player.global_position)
	# drop leading points that are behind the car
	var start := 0
	var fwd := player.forward()
	for i in mini(r.size() - 1, 3):
		var to := r[i] - player.global_position
		to.y = 0
		if to.length() < 6.0 or to.dot(fwd) < -2.0 and r.size() > 2 and GP.flat_dist(r[i + 1], player.global_position) < GP.flat_dist(r[i], r[i + 1]):
			start = i + 1
	for i in range(start, r.size()):
		_route.append(r[i])
	_cum = PackedFloat32Array()
	_cum.append(0.0)
	for i in range(1, _route.size()):
		_cum.append(_cum[i - 1] + GP.flat_dist(_route[i], _route[i - 1]))
	_len = _cum[_cum.size() - 1]

func _sample(s: float) -> Array:
	for i in range(1, _route.size()):
		if s <= _cum[i] or i == _route.size() - 1:
			var seg := _cum[i] - _cum[i - 1]
			var t := 0.0 if seg < 0.001 else clampf((s - _cum[i - 1]) / seg, 0.0, 1.0)
			var p := _route[i - 1].lerp(_route[i], t)
			var dir := _route[i] - _route[i - 1]
			dir.y = 0
			return [p, dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD]
	return [_route[0], Vector3.FORWARD]

func _place_chevrons() -> void:
	if _route.size() < 2:
		_mm.visible_instance_count = 0
		return
	var s0 := _closest_s()
	var n := 0
	var s := s0 + 5.0 + _phase
	var end := minf(_len - 3.0, s0 + MAX_CHEV * SPACING)
	while s < end and n < MAX_CHEV:
		var smp := _sample(s)
		var p: Vector3 = smp[0]
		var dir: Vector3 = smp[1]
		# keep to the right-hand lane, easing back to the middle for the last stretch; look a little
		# ahead so the line swings round corners instead of jumping
		var ahead: Vector3 = _sample(s + 4.0)[1]
		dir = (dir + ahead).normalized() if (dir + ahead).length() > 0.2 else dir
		p += Vector3(-dir.z, 0, dir.x) * LANE * clampf((_len - s) / 12.0, 0.0, 1.0)
		var yaw := atan2(-dir.x, -dir.z)
		var fade := clampf((s - s0 - 5.0) / 8.0, 0.0, 1.0) * clampf((end - s) / 20.0, 0.0, 1.0)
		var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, player.global_position.y + 0.12 if absf(p.y - player.global_position.y) > 3.0 else p.y + 0.12, p.z))
		_mm.set_instance_transform(n, xf)
		_mm.set_instance_color(n, Color(color.r, color.g, color.b, 0.92 * fade))
		n += 1
		s += SPACING
	_mm.visible_instance_count = n

func _update_arrow(delta: float) -> void:
	_arrow.visible = _arrow_vis > 0.01
	if not _arrow.visible:
		return
	var aim := player.global_position + player.forward()
	if _route.size() >= 2:
		var s0 := _closest_s()
		aim = _sample(s0 + 14.0)[0]
		if target != null and GP.flat_dist(player.global_position, target) < 20.0:
			aim = target
	var to := aim - player.global_position
	var yaw := atan2(-to.x, -to.z)
	_arrow_yaw = GP.damp_angle(_arrow_yaw, yaw, 8.0, delta)
	# orbiting pointer: sits just outside the car on the side of the destination
	var ring_r := (player.half_length() if player.model else 2.2) + 2.2
	var bob := sin(Time.get_ticks_msec() * 0.005) * 0.35
	var dir := Basis(Vector3.UP, _arrow_yaw) * Vector3(0, 0, -1)
	var pos := player.global_position + dir * (ring_r + bob) + Vector3.UP * 0.9
	_arrow.global_transform = Transform3D(Basis(Vector3.UP, _arrow_yaw).scaled(Vector3.ONE * 1.2 * _arrow_vis), pos)
