class_name PlayerVehicle
extends CharacterBody3D
## Cozy arcade car. Hover-style ground following (never flips, climbs kerbs), floating-mode
## horizontal slide collisions (never sticks), one-thumb touch: hold = auto-gas, drag = steer.

signal bumped(strength: float)
signal vehicle_changed(id: String)

const GRAVITY := 22.0
const CLEARANCE := 0.38          # collider starts this high: kerbs below it are climbed by the rays
const STEP_MAX := 0.75
const DEAD_ZONE := 12.0
const FULL_LOCK := 110.0

var vehicle_id := ""
var model: VehicleModel
var fx: VehicleFX
var visual: Node3D
var input_enabled := true
var autopilot: Variant = null        # Callable(delta) -> {throttle, steer} for scripted tests/cinematics

# stats
var max_speed := 17.0                # m/s
var accel := 6.0
var yaw_rate_max := 2.0
var rev_speed := 5.5

# state
var speed := 0.0                     # signed forward speed (m/s)
var planar_vel := Vector3.ZERO
var steer := 0.0                     # smoothed -1..1 (+ = right)
var throttle := 0.0
var reversing := false
var braking := false
var vy := 0.0
var grounded := true
var skid := 0.0
## 0..1: how far into a drift we are. Cars slide out when you turn hard at speed: the tail steps out,
## the tyres smoke and leave marks, and it settles back when you ease off the turn.
var drift := 0.0
var offroad := false
var kmh := 0.0

# touch
var _touch_index := -1
var _touch_start := Vector2.ZERO
var _touch_pos := Vector2.ZERO
var _touch_steer := 0.0
var _held_index := -1
var back_steer := 0.0                # thumb slid sideways on the Back button (HUD)

# visuals
var _pitch := 0.0
var _roll := 0.0
var _ground_pitch := 0.0
var _ground_roll := 0.0
var _bob := 0.0
var _bob_v := 0.0
var _last_long_speed := 0.0
var _long_acc := 0.0
var _yaw_rate := 0.0
var _bump_cd := 0.0
var _offroad_t := 0.0
var _speed_emit_t := 0.0
var _dist_acc := 0.0
var _dist_t := 0.0
var _stuck_t := 0.0
var _stuck_ref := Vector3.ZERO
var _fall_t := 0.0
var _last_ground_y := 0.0
var _gear := 1
var _night_t := 0.0
var _col_shape: CollisionShape3D
var engine: Node = null              # engine sound player (Agent C's, or pack-compatible)
var _ray_q: PhysicsRayQueryParameters3D
var _beeper: Node = null
var _skid_snd_cd := 0.0
var _roll_snd: Node = null

func _ready() -> void:
	collision_layer = GP.LAYER_PLAYER
	collision_mask = GP.LAYER_WORLD | GP.LAYER_TRAFFIC
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	wall_min_slide_angle = 0.0
	safe_margin = 0.04
	add_to_group("player")
	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	fx = VehicleFX.new()
	fx.name = "FX"
	add_child(fx)
	_col_shape = CollisionShape3D.new()
	add_child(_col_shape)
	_ray_q = PhysicsRayQueryParameters3D.new()
	_ray_q.collision_mask = GP.LAYER_WORLD
	_ray_q.exclude = [get_rid()]
	if vehicle_id == "":
		set_vehicle(Game.current_vehicle)

# ------------------------------------------------------------------ setup
## Two-wheelers get a rider: style + where the hips sit (model space, -Z forward, y up from the ground).
const RIDERS := {
	"bike_012": ["pedal", Vector3(0.0, 0.93, 0.26)],    # Red Bicycle
	"bike_011": ["seat", Vector3(0.0, 0.74, 0.12)],     # Mint Scooter
	"bike_009": ["seat", Vector3(0.0, 0.86, 0.04)],     # Delivery Moto
	"bike_005": ["race", Vector3(0.0, 0.98, 0.38)],     # Neon Light Cycle
}
var rider: Citizen = null

func _add_rider() -> void:
	rider = null
	if not model.is_bike:
		return
	var mid := str(VehicleDB.model_entry(vehicle_id).get("id", ""))
	var cfg: Array = RIDERS.get(mid, ["seat", Vector3(0, model.size.y * 0.62, model.wheel_base * 0.12)])
	rider = Citizen.make(-1, 1.0, "", "casual2_male")
	if rider == null:
		return
	model.add_child(rider)
	rider.ride(cfg[0], cfg[1])

func set_vehicle(id: String) -> void:
	vehicle_id = id
	if model:
		model.queue_free()
	model = VehicleModel.new()
	model.name = "Model"
	visual.add_child(model)
	model.setup(id, Color(0.98, 0.55, 0.45), true)
	model.enable_xray()
	fx.setup(model)
	_add_rider()
	# collider: rounded capsule along Z sized to the model, lifted above kerb height
	var w := clampf(model.size.x * 0.92, 0.6, 3.2)
	var l := clampf(model.size.z * 0.94, 1.6, 14.0)
	var top := clampf(model.size.y, 1.0, 4.0)
	var r := minf(w * 0.5, (top - CLEARANCE) * 0.5 + 0.2)
	r = maxf(r, 0.3)
	var cap := CapsuleShape3D.new()
	cap.radius = r
	cap.height = maxf(l, r * 2.0 + 0.01)
	_col_shape.shape = cap
	_col_shape.rotation = Vector3(PI / 2, 0, 0)
	_col_shape.position = Vector3(model.center.x, CLEARANCE + r, model.center.z)
	var st := VehicleDB.stats(id)
	max_speed = st.top_speed / 3.6
	accel = lerpf(4.0, 8.0, st.accel)
	var wb_factor := clampf(2.8 / maxf(model.wheel_base, 1.0), 0.65, 1.15)
	yaw_rate_max = lerpf(1.55, 2.3, st.handling) * wb_factor
	if model.is_bike:
		yaw_rate_max *= 1.1
	rev_speed = 4.6
	_setup_engine()
	vehicle_changed.emit(id)

func _setup_engine() -> void:
	if engine:
		engine.queue_free()
		engine = null
	var etype := VehicleDB.engine_type(vehicle_id)
	var scr_path := "res://audio/engine_sound.gd"
	if not ResourceLoader.exists(scr_path):
		return
	var e: Node = load(scr_path).new()
	if e.has_method("engine_for"):
		etype = e.engine_for(etype)
	e.set("engine", etype)
	e.name = "Engine"
	add_child(e)
	engine = e

func _update_reverse_beeper() -> void:
	var heavy := model != null and model.size.z > 6.0
	var want := reversing and heavy
	if want and _beeper == null:
		var a := get_node_or_null("/root/Audio")
		if a and a.has_method("loop_player"):
			_beeper = a.loop_player("reverse_beeper_loop", self, true, -10.0)
	elif not want and _beeper != null:
		if is_instance_valid(_beeper):
			_beeper.queue_free()
		_beeper = null

# ------------------------------------------------------------------ input
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and (event.pressed or event.index == _held_index):
		_held_index = -1
	if not input_enabled:
		return
	if event is InputEventScreenTouch:
		if event.pressed and _touch_index == -1:
			_touch_index = event.index
			_touch_start = event.position
			_touch_pos = event.position
			_touch_steer = 0.0
		elif not event.pressed and event.index == _touch_index:
			_touch_index = -1
			_touch_steer = 0.0
	elif event is InputEventScreenDrag and _touch_index == -1 and event.index == _held_index:
		# this thumb was driving before a photo took the wheel, and it's still down: carry on with it
		_held_index = -1
		_touch_index = event.index
		_touch_start = event.position
		_touch_pos = event.position
		_touch_steer = 0.0
	elif event is InputEventScreenDrag and event.index == _touch_index:
		_touch_pos = event.position
		var full := FULL_LOCK / maxf(float(Game.settings.get("steer_sensitivity", 1.0)), 0.3)     # more sensitive = less travel
		full = maxf(full, DEAD_ZONE + 20.0)
		var dx := _touch_pos.x - _touch_start.x
		# Floating anchor: never make the thumb travel past full lock to come back.
		if absf(dx) > full:
			_touch_start.x = _touch_pos.x - signf(dx) * full
			dx = signf(dx) * full
		var mag := clampf((absf(dx) - DEAD_ZONE) / (full - DEAD_ZONE), 0.0, 1.0)
		_touch_steer = signf(dx) * ease(mag, 1.3)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_UNPAUSED:
		release_touch()
		_held_index = -1

func release_touch() -> void:
	_held_index = _touch_index
	_touch_index = -1
	_touch_steer = 0.0

# ------------------------------------------------------------------ physics
func _physics_process(delta: float) -> void:
	if model == null:
		return
	var want_throttle := 0.0
	var want_steer := 0.0
	var want_brake := false
	var want_reverse := false
	if autopilot is Callable:
		var ap: Dictionary = autopilot.call(delta)
		want_throttle = ap.get("throttle", 0.0)
		want_steer = ap.get("steer", 0.0)
		want_reverse = ap.get("reverse", false)
		want_brake = ap.get("brake", false)
	elif input_enabled:
		if _touch_index != -1:
			want_throttle = 1.0
			want_steer = _touch_steer
		if Input.is_action_pressed("accelerate"):
			want_throttle = 1.0
		var ks := Input.get_axis("steer_left", "steer_right")
		if absf(ks) > 0.01:
			want_steer = ks
		want_reverse = Input.is_action_pressed("reverse")
		if want_reverse:                 # Back beats the gas, and you can steer while you back out
			want_throttle = 0.0
			if _touch_index == -1 and absf(ks) < 0.01:
				want_steer = back_steer
		want_brake = Input.is_action_pressed("brake")
		if Input.is_action_just_pressed("horn"):
			honk()
	_drive(delta, want_throttle, want_steer, want_brake, want_reverse)

func _drive(delta: float, want_throttle: float, want_steer: float, want_brake: bool, want_reverse: bool) -> void:
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	# --- steering smoothing (returns to centre a bit faster; two-wheelers roll in a little gentler)
	var steer_rate := 5.0 if absf(want_steer) > absf(steer) else 7.0
	if model.is_bike:
		steer_rate *= 0.8
	steer = move_toward(steer, want_steer, steer_rate * delta)
	# --- longitudinal
	reversing = false
	braking = false
	var target := 0.0
	if want_reverse and not (want_throttle > 0.0):
		if speed > 0.6:
			speed = move_toward(speed, 0.0, 14.0 * delta)
			braking = true
		else:
			speed = move_toward(speed, -rev_speed, 5.0 * delta)
			reversing = true
	elif want_brake and speed > 0.3:
		speed = move_toward(speed, 0.0, 13.0 * delta)
		braking = true
	elif want_brake:
		speed = move_toward(speed, -rev_speed, 5.0 * delta)
		reversing = speed < -0.3
	elif want_throttle > 0.0:
		target = max_speed * want_throttle
		if not model.is_bike:            # ease off by itself in a hard turn, so junctions can be made
			target *= lerpf(1.0, 0.6, clampf((absf(steer) - 0.45) / 0.55, 0.0, 1.0))
		if speed < -0.3:
			speed = move_toward(speed, 0.0, 14.0 * delta)
			braking = true
		elif speed < target:
			var t := clampf(speed / max_speed, 0.0, 1.0)
			var curve := 1.0 - 0.75 * t * t        # gentle top end
			speed = minf(target, speed + accel * curve * delta)
		else:
			speed = move_toward(speed, target, 12.0 * delta)
	else:
		# lift: brake firmly to a stop (letting go of the screen should feel like stopping)
		var dec := 9.0 + absf(speed) * 0.3
		speed = move_toward(speed, 0.0, dec * delta)
		braking = absf(speed) > 0.5
	if offroad:
		speed = move_toward(speed, clampf(speed, -max_speed * 0.75, max_speed * 0.75), 4.0 * delta)
	throttle = GP.damp(throttle, want_throttle if not reversing else 0.5, 6.0, delta)
	# --- yaw
	var vabs := absf(speed)
	var intent := maxf(vabs, want_throttle * 3.5 + (2.0 if want_reverse else 0.0))
	var low := clampf(intent / 3.5, 0.0, 1.0)
	var high := lerpf(1.0, 0.55, clampf(vabs / max_speed, 0.0, 1.0))
	var dir := 1.0 if speed >= -0.2 else -1.0
	var yaw_rate := -steer * yaw_rate_max * low * high * dir
	if model.is_bike:
		# A two-wheeler can't pivot on the spot: its turn rate grows with real speed (not throttle intent),
		# and it banks into and out of a turn over ~0.2 s instead of snapping onto the new heading.
		low = clampf(vabs / 3.0, 0.0, 1.0)
		var bike_target := -steer * yaw_rate_max * low * high * dir
		yaw_rate = GP.damp(_yaw_rate, bike_target, 5.5, delta)
	# --- drift: hard steering at speed lets the back end go (cars only)
	var want_drift := 0.0
	if not model.is_bike and speed > 0.0:
		var fast := clampf((vabs / max_speed - 0.35) / 0.3, 0.0, 1.0)
		var hard := clampf((absf(steer) - 0.55) / 0.35, 0.0, 1.0)
		want_drift = fast * hard
	drift = GP.damp(drift, want_drift, 6.0 if want_drift > drift else 2.5, delta)
	yaw_rate *= 1.0 + drift * 0.35            # the nose swings in further than the car is travelling
	if drift > 0.2:
		speed = move_toward(speed, speed * 0.97, absf(speed) * 0.08 * delta)   # a slide scrubs a little speed
	_yaw_rate = yaw_rate
	rotate_y(yaw_rate * delta)
	fwd = -global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	# --- planar velocity with a touch of slip
	var desired := fwd * speed
	var grip := 9.0 if not model.is_bike else 12.0
	grip = lerpf(grip, 3.5, drift)           # sliding: momentum carries on while the car points into the turn
	planar_vel = planar_vel.lerp(desired, 1.0 - exp(-grip * delta))
	var slip := 0.0
	if planar_vel.length() > 2.0:
		slip = absf(planar_vel.normalized().cross(fwd).y)
	skid = GP.damp(skid, clampf(slip * 6.0 + (absf(steer) * vabs / max_speed - 0.75) * 2.5 + drift, 0.0, 1.0), 10.0, delta)
	# --- vertical: hover follow
	var ground := _sample_ground()
	if ground.hit:
		var gy: float = ground.y
		if global_position.y > gy + 0.05:
			vy -= GRAVITY * delta
			global_position.y = maxf(gy, global_position.y + vy * delta)
			if global_position.y <= gy + 0.001:
				_land(vy)
				vy = 0.0
			grounded = global_position.y <= gy + 0.15
		else:
			if gy - global_position.y > 0.02 and vy < -3.0:
				_land(vy)
			global_position.y = gy if gy - global_position.y > 0.3 else GP.damp(global_position.y, gy, 30.0, delta)
			vy = 0.0
			grounded = true
		_last_ground_y = gy
		_ground_pitch = GP.damp_angle(_ground_pitch, ground.pitch, 14.0, delta)
		_ground_roll = GP.damp_angle(_ground_roll, ground.roll, 14.0, delta)
		_fall_t = 0.0
	else:
		vy -= GRAVITY * delta
		global_position.y += vy * delta
		grounded = false
		_fall_t += delta
		if _fall_t > 1.2 or global_position.y < -25.0:
			respawn()
			return
	# --- horizontal move with soft collisions
	var pre := planar_vel
	velocity = planar_vel
	move_and_slide()
	var post := get_real_velocity()
	post.y = 0.0
	var max_impact := 0.0
	var impact_n := Vector3.ZERO
	var other: Object = null
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var n := c.get_normal()
		n.y = 0.0
		if n.length() < 0.3:
			continue
		n = n.normalized()
		var imp := -pre.dot(n)
		if imp > max_impact:
			max_impact = imp
			impact_n = n
			other = c.get_collider()
	if max_impact > 0.5:
		# small bounce, keep sliding along the wall
		var bounce := impact_n * max_impact * 0.35
		planar_vel = post + bounce
		speed = planar_vel.dot(fwd)
		if absf(speed) > absf(pre.dot(fwd)):
			speed = pre.dot(fwd)
		if max_impact > 2.0 and _bump_cd <= 0.0:
			_bump(max_impact, other)
	else:
		planar_vel = post
	_bump_cd -= delta
	# --- bookkeeping
	kmh = absf(speed) * 3.6
	_speed_emit_t -= delta
	if _speed_emit_t <= 0.0:
		_speed_emit_t = 0.1
		Events.speed_changed.emit(kmh)
	var moved := post.length() * delta
	_dist_acc += moved
	_dist_t += delta
	if _dist_t > 2.0:
		if _dist_acc > 0.5:
			Events.drive_distance.emit(_dist_acc)
		_dist_acc = 0.0
		_dist_t = 0.0
	_check_stuck(delta, want_throttle > 0.0 or want_reverse)
	_offroad_t -= delta
	if _offroad_t <= 0.0:
		_offroad_t = 0.25
		var rp := GP.nearest_road(global_position)
		offroad = GP.flat_dist(rp, global_position) > 5.5 and rp != global_position
	_update_visuals(delta)

func _sample_ground() -> Dictionary:
	var space := get_world_3d().direct_space_state
	var hl := model.size.z * 0.38
	var hw := maxf(model.size.x * 0.38, 0.25)
	var b := global_transform.basis
	var right := b.x
	right.y = 0
	right = right.normalized()
	var fwd := -b.z
	fwd.y = 0
	fwd = fwd.normalized()
	var base := global_position
	var pts := [base + fwd * hl, base - fwd * hl, base - right * hw, base + right * hw]
	var hs := []
	var any := false
	var sum := 0.0
	var cnt := 0
	for p in pts:
		_ray_q.from = p + Vector3.UP * STEP_MAX
		_ray_q.to = p + Vector3.DOWN * 4.0
		var r := space.intersect_ray(_ray_q)
		if r.is_empty():
			hs.append(null)
		else:
			hs.append(r.position.y)
			sum += r.position.y
			cnt += 1
			any = true
	if not any:
		return {"hit": false}
	var avg := sum / cnt
	for i in 4:
		if hs[i] == null:
			hs[i] = avg
	var pitch := atan2(hs[0] - hs[1], hl * 2.0)
	var roll := atan2(hs[3] - hs[2], hw * 2.0)
	return {"hit": true, "y": maxf(avg, (hs[0] + hs[1]) * 0.5), "pitch": clampf(pitch, -0.35, 0.35), "roll": clampf(roll, -0.3, 0.3)}

func _land(v: float) -> void:
	var s := clampf(-v / 10.0, 0.0, 1.0)
	_bob_v -= s * 2.5
	if s > 0.35:
		GP.sfx("jump_land_01" if s > 0.6 else "kerb_hit", global_position, -8.0 + s * 4.0)
		GP.haptic(25, 0.3)

func _bump(impact: float, other: Object) -> void:
	_bump_cd = 0.45
	var s := clampf(impact / 14.0, 0.1, 1.0)
	_bob_v += 1.2 * s
	_roll += (randf() - 0.5) * 0.08 * s
	var snd := "bump_0%d" % (randi() % 3 + 1) if s < 0.35 else "body_hit_0%d" % (randi() % 4 + 1)
	GP.sfx(snd, global_position, -6.0 + s * 6.0, randf_range(0.9, 1.1))
	GP.haptic(int(20 + 40 * s), 0.25 + 0.4 * s)
	bumped.emit(s)
	Events.player_bumped.emit(s)
	if other and other is Node and (other as Node).has_method("on_bumped"):
		other.on_bumped(self)

func _check_stuck(delta: float, trying: bool) -> void:
	if not trying:
		_stuck_t = 0.0
		_stuck_ref = global_position
		return
	_stuck_t += delta
	if global_position.distance_to(_stuck_ref) > 1.5:
		_stuck_t = 0.0
		_stuck_ref = global_position
	elif _stuck_t > 7.0:
		_stuck_t = 0.0
		Events.toast.emit("Oops! Back on the road.", "car")
		var was_reversing := reversing
		respawn()
		if not was_reversing:
			rotate_y(PI)    # we were pushing into something (e.g. a district roadblock): face away from it
			reset_physics_interpolation()

func honk() -> void:
	GP.sfx(VehicleDB.horn(vehicle_id), global_position, 0.0)
	_bob_v += 0.4
	Events.player_honked.emit(global_position)
	GP.haptic(15, 0.2)

# ------------------------------------------------------------------ visuals
func _update_visuals(delta: float) -> void:
	var long_acc := (speed - _last_long_speed) / maxf(delta, 0.001)
	_last_long_speed = speed
	_long_acc = GP.damp(_long_acc, long_acc, 6.0, delta)
	var lat := speed * _yaw_rate     # lateral acceleration, m/s^2 (+ = turning left)
	var lean_target: float
	if model.is_bike:
		# lean INTO the turn by the angle that balances it: tan(lean) = a_lat / g  (+ roll = lean left)
		# (scaled and capped at ~25 deg: from the high camera a full racing lean looks like a fall)
		lean_target = clampf(atan(lat / 9.8) * 0.6, -0.32, 0.32)
		if absf(speed) < 0.3 and throttle < 0.1:
			lean_target = 0.1          # parked: rests over to the left, on a foot / kickstand
		elif rider and VehicleDB.stats(vehicle_id).top_speed < 40.0 and throttle > 0.5 and absf(speed) < 5.0:
			lean_target += sin(Time.get_ticks_msec() * 0.009) * 0.04   # rocking on the pedals pulling away
	else:
		lean_target = clampf(-lat * 0.008, -0.06, 0.06)   # body roll leans out of the turn
	var pitch_target := clampf(_long_acc * 0.006, -0.05, 0.04)
	_roll = GP.damp(_roll, lean_target, 6.0 if model.is_bike else 7.0, delta)
	_pitch = GP.damp(_pitch, pitch_target, 6.0, delta)
	# suspension spring
	var k := 140.0
	var c := 9.0
	_bob_v += (-k * _bob - c * _bob_v) * delta
	_bob += _bob_v * delta
	_bob = clampf(_bob, -0.25, 0.25)
	var idle_shake := 0.0
	if absf(speed) < 0.5 and not model.is_bike:
		idle_shake = sin(Time.get_ticks_msec() * 0.045) * 0.004
	visual.position = Vector3(0, _bob * 0.35 + idle_shake, 0)
	visual.rotation = Vector3(_ground_pitch + _pitch + _bob * 0.15, 0, _ground_roll + _roll)
	var steer_ang := -steer * 0.5
	if model.is_bike:
		steer_ang *= lerpf(0.9, 0.15, clampf(absf(speed) / 10.0, 0.0, 1.0))   # bars barely turn at speed: the lean steers
	model.animate(delta, speed, steer_ang)
	if rider:
		rider.set_ride_speed(speed)
	model.set_brake(braking or reversing)
	_night_t -= delta
	if _night_t <= 0.0:
		_night_t = 1.0
		model.set_lights(GP.is_night())
	fx.update_fx(throttle, speed, offroad, skid)
	_update_engine(delta)

func _update_engine(_delta: float) -> void:
	if engine == null:
		return
	if engine.has_method("drive"):
		engine.drive(kmh, max_speed * 3.6, throttle if not braking else 0.0)
	# tyre chirp when a skid starts
	if skid > 0.6 and _skid_snd_cd <= 0.0 and kmh > 25.0 and not offroad:
		_skid_snd_cd = 2.5
		GP.sfx("skid_short_0%d" % (randi() % 3 + 1), global_position, -14.0)
	_skid_snd_cd -= _delta
	_update_reverse_beeper()
	# surface roll: grass/dirt rumble when off the road
	if _roll_snd == null:
		var a := get_node_or_null("/root/Audio")
		if a and a.has_method("loop_player") and a.has_method("has_sound") and a.has_sound("grass_roll_loop"):
			_roll_snd = a.loop_player("grass_roll_loop", self, true, -80.0)
	if _roll_snd and is_instance_valid(_roll_snd):
		var want := -80.0
		if offroad and kmh > 4.0:
			want = lerpf(-18.0, -6.0, clampf(kmh / 50.0, 0.0, 1.0))
		_roll_snd.volume_db = move_toward(_roll_snd.volume_db, want, 120.0 * _delta)

# ------------------------------------------------------------------ public
func respawn() -> void:
	var p := GP.nearest_road(global_position)
	place_at(Transform3D(global_transform.basis, p + Vector3.UP * 0.3))
	VehicleFX.poof(get_parent(), p + Vector3.UP, Color(1, 1, 1, 0.9))
	GP.sfx("unlock_chirp", p)

func place_at(xf: Transform3D) -> void:
	var yaw := xf.basis.get_euler().y
	global_transform = Transform3D(Basis(Vector3.UP, yaw), xf.origin)
	speed = 0.0
	planar_vel = Vector3.ZERO
	vy = 0.0
	_fall_t = 0.0
	_stuck_t = 0.0
	reset_physics_interpolation()

func forward() -> Vector3:
	var f := -global_transform.basis.z
	f.y = 0
	return f.normalized()

func half_length() -> float:
	return model.size.z * 0.5 if model else 2.2
