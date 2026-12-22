class_name CameraRig
extends Node3D
## Angled top-down diorama camera: lazy yaw follow, look-ahead, pinch zoom, speed zoom-out,
## bump shake and Events.camera_focus cinematics.

@export var pitch_deg := 55.0
@export var distance := 26.0
@export var min_distance := 16.0
@export var max_distance := 40.0
@export var fov := 38.0

var target: Node3D
var camera: Camera3D
var yaw := 0.0
var focus := Vector3.ZERO
var _look_ahead := Vector3.ZERO
var _zoom := 26.0
var _speed_zoom := 0.0
var _veh_scale := 1.0
var _shake := 0.0
var _touches := {}
var _pinch_d := 0.0
# cinematic
var _cine_target: Variant = null
var _cine_time := 0.0
var _cine_total := 0.0
var _cine_w := 0.0
var _cine_yaw := 0.0
var _cine_pos := Vector3.ZERO
var orbit_speed := 0.35
var cine_distance := 30.0
var cine_pitch_deg := 44.0

func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = fov
	camera.near = 0.5
	camera.far = 600.0
	# Portrait: lock horizontal FOV so phones of any aspect see the same width of road.
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	add_child(camera)
	camera.current = true
	_zoom = distance
	Events.camera_focus.connect(focus_on)
	Events.camera_showcase.connect(focus_on)
	Events.player_bumped.connect(func(s): shake(s * 0.35))

func set_target(t: Node3D, snap := true) -> void:
	target = t
	if snap and t:
		yaw = t.global_rotation.y
		focus = t.global_position
		_look_ahead = Vector3.ZERO
		_update_transform(0.0)
		camera.reset_physics_interpolation()

func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)

func focus_on(t: Variant, seconds: float, dist := 30.0, pitch_deg := 44.0) -> void:
	cine_distance = dist
	cine_pitch_deg = pitch_deg
	_cine_target = t
	_cine_total = maxf(seconds, 1.0)
	_cine_time = 0.0
	_cine_yaw = yaw

func is_cinematic() -> bool:
	return _cine_target != null

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
		else:
			_touches.erase(event.index)
		_pinch_d = _pinch_distance()
	elif event is InputEventScreenDrag and _touches.has(event.index):
		_touches[event.index] = event.position
		if _touches.size() >= 2:
			var d := _pinch_distance()
			if _pinch_d > 10.0 and d > 10.0:
				_zoom = clampf(_zoom * (_pinch_d / d), min_distance, max_distance)
			_pinch_d = d
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = clampf(_zoom * 0.92, min_distance, max_distance)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = clampf(_zoom * 1.08, min_distance, max_distance)
	elif event is InputEventMagnifyGesture:
		_zoom = clampf(_zoom / event.factor, min_distance, max_distance)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_UNPAUSED:
		_touches.clear()

func _pinch_distance() -> float:
	if _touches.size() < 2:
		return 0.0
	var ks := _touches.keys()
	return (_touches[ks[0]] as Vector2).distance_to(_touches[ks[1]])

func _process(delta: float) -> void:
	_update_transform(delta)

func _update_transform(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	var tpos := target.global_position
	var spd := 0.0
	var vel := Vector3.ZERO
	var maxs := 17.0
	if target is PlayerVehicle:
		var pv := target as PlayerVehicle
		spd = pv.speed
		vel = pv.planar_vel
		maxs = pv.max_speed
		if pv.model and delta > 0.0:
			# frame big trucks wider and little bikes closer
			var want := clampf(pv.model.size.z / 4.6, 0.68, 1.45)
			if pv.model.is_bike:
				want = clampf(pv.model.size.z / 4.2, 0.46, 0.72)   # bikes + rider read better a bit closer
			_veh_scale = GP.damp(_veh_scale, want, 2.0, delta)
	elif target is PlayerWalker:
		# on foot: close in, and swing round behind the way you're walking, like the car camera
		var w := target as PlayerWalker
		var flat := Vector3(w.velocity.x, 0, w.velocity.z)
		vel = flat * 0.6 + w.cam_lead
		if delta > 0.0:
			_veh_scale = GP.damp(_veh_scale, 0.36 * w.cam_zoom, 2.5, delta)
			var ws := flat.length()
			if ws > 1.2 and w.cam_zoom < 1.25:           # (not while defending: you strafe and aim then)
				var k := clampf((ws - 1.2) / 3.0, 0.0, 1.0)
				yaw = GP.damp_angle(yaw, atan2(-flat.x, -flat.z), 1.3 * k, delta)
	# lazy yaw follow while moving forward (vehicles only: spd stays 0 on foot)
	if delta > 0.0:
		var move_k := clampf((spd - 1.5) / 7.0, 0.0, 1.0)
		var turn_rate := 1.1 * move_k
		yaw = GP.damp_angle(yaw, target.global_rotation.y, turn_rate, delta)
		# look-ahead in velocity direction (+ a constant forward bias so portrait shows the road ahead)
		var la := vel * 0.32
		if la.length() > 5.5:
			la = la.normalized() * 5.5
		_look_ahead = GP.damp_v3(_look_ahead, la, 2.5, delta)
		_speed_zoom = GP.damp(_speed_zoom, clampf(absf(spd) / maxs, 0.0, 1.0), 1.5, delta)
		focus = GP.damp_v3(focus, tpos, 10.0, delta)
		focus.y = GP.damp(focus.y, tpos.y, 4.0, delta)
		_shake = move_toward(_shake, 0.0, delta * 1.6)
	var fwd_bias := Basis(Vector3.UP, yaw) * Vector3(0, 0, -2.0)
	var f := focus + _look_ahead + fwd_bias
	var dist := _zoom * _veh_scale * (1.0 + 0.14 * _speed_zoom)
	var pitch := deg_to_rad(pitch_deg)
	var cam_yaw := yaw
	# cinematic blend
	if _cine_target != null:
		_cine_time += delta
		var tp := _cine_pos
		if _cine_target is Node3D and is_instance_valid(_cine_target):
			tp = (_cine_target as Node3D).global_position
		elif _cine_target is Vector3:
			tp = _cine_target
		_cine_pos = tp
		var tin := clampf(_cine_time / 0.9, 0.0, 1.0)
		var tout := clampf((_cine_total - _cine_time) / 0.9, 0.0, 1.0)
		_cine_w = smoothstep(0.0, 1.0, minf(tin, tout))
		_cine_yaw += orbit_speed * delta
		if _cine_time >= _cine_total:
			_cine_target = null
			_cine_w = 0.0
		f = f.lerp(tp, _cine_w)
		cam_yaw = lerp_angle(yaw, _cine_yaw, _cine_w)
		dist = lerpf(dist, cine_distance, _cine_w)
		pitch = lerpf(pitch, deg_to_rad(cine_pitch_deg), _cine_w)
	var offset := Basis(Vector3.UP, cam_yaw) * Vector3(0, sin(pitch) * dist, cos(pitch) * dist)
	var shake_v := Vector3.ZERO
	if _shake > 0.0:
		var t := Time.get_ticks_msec() * 0.001
		shake_v = Vector3(sin(t * 41.0), sin(t * 37.0 + 1.0), sin(t * 29.0 + 2.0)) * _shake * 0.6
	global_position = f
	camera.global_position = f + offset + shake_v
	camera.look_at(f + shake_v * 0.5, Vector3.UP)
	camera.fov = fov + 4.0 * _speed_zoom
