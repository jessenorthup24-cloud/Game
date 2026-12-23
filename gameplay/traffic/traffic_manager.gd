extends Node3D
## Ambient traffic on the town lane graph. Cars keep right (~1.8 m), pursue lane waypoints,
## slow/stop behind the player and each other, honk back when honked at. Density grows with restorations.

const LANE_OFFSET := 1.8
const DESPAWN_DIST := 190.0
const SPAWN_MIN := 38.0
const SPAWN_MAX := 150.0

var player: PlayerVehicle
var cars: Array = []
var _pts := PackedVector3Array()
var _adj := {}                 # point idx -> Array[int]
var _allowed := {}             # point idx -> bool (in unlocked district)
var _models: Array = []
var _spawn_t := 0.0
var _avoid_t := 0.0
var _rng := RandomNumberGenerator.new()
var enabled := true

func setup(p: PlayerVehicle, _b = null) -> void:
	player = p
	_rng.randomize()
	# background loading waits until the town is built: loading on other threads while the main thread is
	# still loading and freeing models is asking for a crash
	get_tree().create_timer(0.5).timeout.connect(func() -> void: VehicleDB.warm_traffic_pool(10))
	_build_graph()
	Events.player_honked.connect(_on_honk)
	Events.district_unlocked.connect(func(_d): _refresh_allowed())
	Events.restoration_completed.connect(func(_d): _spawn_t = 0.0)

func _build_graph() -> void:
	var t := GP.town()
	if t == null or not t.has_method("get_road_graph"):
		return
	var g: Dictionary = t.get_road_graph()
	_pts = g.get("points", PackedVector3Array())
	_adj.clear()
	for e in g.get("edges", []):
		var a := int(e.x) if e is Vector2i else int(e[0])
		var b := int(e.y) if e is Vector2i else int(e[1])
		if a == b or a >= _pts.size() or b >= _pts.size():
			continue
		if not _adj.has(a):
			_adj[a] = []
		if not _adj.has(b):
			_adj[b] = []
		_adj[a].append(b)
		_adj[b].append(a)
	_refresh_allowed()

func _refresh_allowed() -> void:
	_allowed.clear()
	var unlocked := GP.unlocked_districts()
	for i in _pts.size():
		_allowed[i] = unlocked.has(GP.district_at(_pts[i]))

func target_count() -> int:
	var n := clampi(7 + Game.restorations.size() * 2, 7, 24)
	return n / 2 if Game.settings.get("quality", "high") == "low" else n   # battery saver: half the traffic

func _physics_process(delta: float) -> void:
	_refresh_obstacles(delta)
	if player == null or _pts.is_empty() or not enabled:
		return
	_player_still = _player_still + delta if player.kmh < 1.0 else 0.0
	_spawn_t -= delta
	if _spawn_t <= 0.0:
		_spawn_t = 1.0
		_manage_population()
	_avoid_t -= delta
	var do_avoid := _avoid_t <= 0.0
	if do_avoid:
		_avoid_t = 0.1
	for c in cars:
		if do_avoid:
			c.desired = _desired_speed(c)
		_drive(c, delta)

func _manage_population() -> void:
	var pp := player.global_position
	for c in cars.duplicate():
		if GP.flat_dist(c.node.global_position, pp) > DESPAWN_DIST:
			c.node.queue_free()
			cars.erase(c)
	var want := target_count()
	var tries := 0
	while cars.size() < want and tries < 6:
		tries += 1
		var i := _rng.randi() % _pts.size()
		if not _allowed.get(i, false) or not _adj.has(i):
			continue
		var d := GP.flat_dist(_pts[i], pp)
		if d < SPAWN_MIN or d > SPAWN_MAX:
			continue
		var ok := true
		for c in cars:
			if c.node.global_position.distance_to(_pts[i]) < 14.0:
				ok = false
				break
		if ok:
			_spawn(i)

func _spawn(i: int) -> void:
	_models = VehicleDB.ready_traffic_models()
	if _models.is_empty() and not VehicleDB.traffic_models().is_empty():
		return      # still loading in the background
	var nbrs: Array = _adj[i]
	var j: int = nbrs[_rng.randi() % nbrs.size()]
	var start := _lane_point(i, j, true)
	for o in _obstacles:
		if is_instance_valid(o) and GP.flat_dist((o as Node3D).global_position, start) < 7.0:
			return          # don't pop into existence on top of a parked car
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.collision_layer = GP.LAYER_TRAFFIC
	body.collision_mask = 0
	body.add_to_group("traffic")
	body.set_script(load("res://gameplay/traffic/traffic_car.gd"))
	add_child(body)
	var mdl := VehicleModel.new()
	body.add_child(mdl)
	var tints := [Color(0.55, 0.75, 0.95), Color(0.98, 0.8, 0.45), Color(0.6, 0.85, 0.6), Color(0.9, 0.6, 0.75), Color(0.95, 0.95, 0.9)]
	mdl.setup(_models[_rng.randi() % _models.size()] if not _models.is_empty() else "", tints[_rng.randi() % tints.size()])
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(mdl.size.x * 0.9, maxf(mdl.size.y - 0.3, 0.8), mdl.size.z * 0.92)
	cs.shape = box
	cs.position = Vector3(mdl.center.x, 0.3 + box.size.y * 0.5, mdl.center.z)
	body.add_child(cs)
	var c := {"node": body, "model": mdl, "from": i, "to": j, "speed": 0.0, "desired": 8.0,
		"cruise": _rng.randf_range(7.0, 9.5), "blocked": 0.0, "len": mdl.size.z, "lights_t": 0.0}
	var a := _lane_point(i, j, true)
	var dir := (_pts[j] - _pts[i])
	dir.y = 0
	body.global_position = a
	body.rotation.y = atan2(-dir.x, -dir.z)
	body.set_meta("car", c)
	c.target = _lane_point(i, j, false)
	cars.append(c)
	mdl.set_lights(GP.is_night())
	body.scale = Vector3.ONE * 0.01
	var tw := body.create_tween()
	tw.tween_property(body, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _lane_point(a: int, b: int, at_start: bool) -> Vector3:
	var d := _pts[b] - _pts[a]
	d.y = 0
	d = d.normalized()
	var right := Vector3(-d.z, 0, d.x)
	return (_pts[a] if at_start else _pts[b]) + right * LANE_OFFSET

func _next_node(c: Dictionary) -> void:
	var at: int = c.to
	var prev: int = c.from
	var opts := []
	for n in _adj.get(at, []):
		if n != prev and _allowed.get(n, false):
			opts.append(n)
	if opts.is_empty():
		opts = [prev]
	# prefer going roughly straight a little more often
	var cur_dir := (_pts[at] - _pts[prev]).normalized()
	var best: int = opts[_rng.randi() % opts.size()]
	if _rng.randf() < 0.45:
		var bd := -2.0
		for n in opts:
			var dd := cur_dir.dot((_pts[n] - _pts[at]).normalized())
			if dd > bd:
				bd = dd
				best = n
	c.from = at
	c.to = best
	c.target = _lane_point(at, best, false)
	# corner point: average of incoming end and outgoing start offsets for a smooth turn
	c.corner = (_lane_point(prev, at, false) + _lane_point(at, best, true)) * 0.5

func _desired_speed(c: Dictionary) -> float:
	var n: Node3D = c.node
	var fwd := -n.global_transform.basis.z
	fwd.y = 0
	fwd = fwd.normalized()
	var pos := n.global_position
	var look: float = 7.0 + c.speed * 0.9 + c.len * 0.5
	var want: float = c.cruise
	# player ahead?
	var rel := player.global_position - pos
	rel.y = 0
	var ahead := rel.dot(fwd)
	var side := absf(rel.dot(Vector3(-fwd.z, 0, fwd.x)))
	if ahead > 0.0 and ahead < look + player.half_length() and side < 2.8 and not _player_parked():   # parked: they drive round
		want = minf(want, maxf(0.0, (ahead - c.len * 0.5 - player.half_length() - 2.0) * 0.8))
	# people in the road: you on foot (traffic never runs you down), and townsfolk crossing
	for q in PropPhysics.pushers:
		if q.kind == "car":
			continue
		var pr: Vector3 = q.pos - pos
		var pa := pr.dot(fwd)
		if pa > 0.0 and pa < look + 1.0 and absf(pr.dot(Vector3(-fwd.z, 0, fwd.x))) < 1.7:
			want = minf(want, maxf(0.0, (pa - c.len * 0.5 - 1.8) * 0.9))
	# other cars ahead in our lane
	if c.blocked < 4.0:
		for o in cars:
			if o == c:
				continue
			var on: Node3D = o.node
			var r := on.global_position - pos
			r.y = 0
			var ah := r.dot(fwd)
			if ah <= 0.0 or ah > look + 3.0:
				continue
			var sd := absf(r.dot(Vector3(-fwd.z, 0, fwd.x)))
			if sd < 2.2:
				var ofwd := -on.global_transform.basis.z
				if ofwd.dot(fwd) > -0.3:     # not oncoming
					want = minf(want, maxf(0.0, (ah - (c.len + o.len) * 0.5 - 2.0) * 0.8))
	return want

## You're out of the car, or you've been standing still for a bit: nobody should queue behind you for ever.
var _player_still := 0.0
func _player_parked() -> bool:
	return GP.on_foot or _player_still > 2.5

## Parked cars, errand trucks and your own parked car: steer out round them like a real driver.
var _obstacles: Array = []
var _obst_t := 0.0

func _refresh_obstacles(delta: float) -> void:
	_obst_t -= delta
	if _obst_t > 0.0:
		return
	_obst_t = 1.5
	_obstacles.clear()
	for o in get_tree().get_nodes_in_group("road_obstacle"):
		if o is Node3D and (o as Node3D).is_visible_in_tree():
			_obstacles.append(o)

## A point to aim at that passes beside the nearest obstacle in our path, or null if the way is clear.
func _dodge_point(c: Dictionary, pos: Vector3, fwd: Vector3) -> Variant:
	var right := Vector3(-fwd.z, 0, fwd.x)
	var my_half := 1.0
	var best: Variant = null
	var best_ah := INF
	var list: Array = _obstacles.duplicate()
	if _player_parked() and is_instance_valid(player):
		list.append(player)          # your car, parked while you walk
	for o in list:
		if not is_instance_valid(o):
			continue
		var on: Node3D = o
		var r := on.global_position - pos
		r.y = 0.0
		var ah := r.dot(fwd)
		var half: Vector2 = on.get_meta("half", Vector2(1.0, 2.3)) if on != player else Vector2(1.0, player.half_length())
		if ah < -half.y or ah > 16.0 + c.speed:
			continue
		var sd := r.dot(right)
		var clear := half.x + my_half + 0.7
		if absf(sd) >= clear or ah >= best_ah:
			continue
		best_ah = ah
		var side := -signf(sd) if absf(sd) > 0.05 else -1.0     # pass on the far side (towards the centre line)
		best = pos + fwd * maxf(ah + half.y + c.len * 0.5, 4.0) + right * (sd + side * clear)
	return best

func _drive(c: Dictionary, delta: float) -> void:
	var n: Node3D = c.node
	if not is_instance_valid(n):
		return
	var pos := n.global_position
	var tgt: Vector3 = c.target
	if c.has("corner"):
		if GP.flat_dist(pos, c.corner) < 2.5:
			c.erase("corner")
		else:
			tgt = c.corner
	var fwd0 := -n.global_transform.basis.z
	fwd0.y = 0.0
	var dodge: Variant = _dodge_point(c, pos, fwd0.normalized())
	c.dodging = dodge != null
	if dodge != null:
		tgt = dodge
		if GP.flat_dist(pos, c.target) < 2.5:
			_next_node(c)
			return
	var to := tgt - pos
	to.y = 0
	if to.length() < 2.5 and not c.has("corner"):
		_next_node(c)
		return
	var want_yaw := atan2(-to.x, -to.z)
	var yaw_err := wrapf(want_yaw - n.rotation.y, -PI, PI)
	# target right behind us (a U-turn at a dead end): commit to one turning direction, or the
	# error flips between +PI and -PI every frame and the car drives off the wrong way for good
	if absf(yaw_err) > 2.4:
		if not c.has("uturn"):
			c.uturn = signf(yaw_err) if absf(yaw_err) < 3.0 else -1.0
		yaw_err = absf(yaw_err) * float(c.uturn)
	else:
		c.erase("uturn")
	var turn_slow := clampf(1.0 - absf(yaw_err) * 0.8, 0.22, 1.0)
	var desired: float = c.desired * turn_slow
	if absf(yaw_err) > 1.3:
		desired = minf(desired, 2.2)        # sharp turn or U-turn: crawl round it instead of looping off
	if c.get("dodging", false):
		desired = minf(desired, 4.5)        # ease off while pulling out round something
	if desired < 0.3:
		c.blocked += delta
	else:
		c.blocked = maxf(0.0, c.blocked - delta * 2.0)
	c.speed = move_toward(c.speed, desired, (6.0 if desired < c.speed else 2.5) * delta)
	var turn_rate := 2.2 if absf(yaw_err) < 1.3 else 3.2
	n.rotation.y += clampf(yaw_err, -turn_rate * delta, turn_rate * delta) * clampf(c.speed / 2.0, 0.0, 1.0)
	if c.speed < 0.5 and absf(yaw_err) > 0.2:
		n.rotation.y += clampf(yaw_err, -0.8 * delta, 0.8 * delta)
	var fwd := -n.global_transform.basis.z
	fwd.y = 0
	var np: Vector3 = pos + fwd.normalized() * c.speed * delta
	# follow road height
	var hy: float = lerpf(_pts[c.from].y, _pts[c.to].y, clampf(1.0 - GP.flat_dist(pos, _pts[c.to]) / maxf(GP.flat_dist(_pts[c.from], _pts[c.to]), 0.1), 0.0, 1.0))
	np.y = GP.damp(pos.y, hy, 8.0, delta)
	n.global_position = np
	var near := GP.flat_dist(np, player.global_position) < 90.0
	var mdl: VehicleModel = c.model
	if near:
		mdl.animate(delta, c.speed, clampf(yaw_err, -0.4, 0.4))
		mdl.set_brake(c.desired < c.speed - 0.5 or c.speed < 0.3)
	c.lights_t -= delta
	if c.lights_t <= 0.0:
		c.lights_t = 2.0
		mdl.set_lights(GP.is_night())

func _on_honk(pos: Vector3) -> void:
	var best: Dictionary = {}
	var bd := 18.0
	for c in cars:
		var d := GP.flat_dist(c.node.global_position, pos)
		if d < bd and d > 0.5:
			bd = d
			best = c
	if not best.is_empty():
		var n: Node3D = best.node
		get_tree().create_timer(0.45).timeout.connect(func():
			if is_instance_valid(n):
				n.call("friendly_honk"))

## Empty the streets for a while (zombie events): cars shrink away and none spawn until resumed.
func pause_traffic(on: bool) -> void:
	enabled = not on
	if on:
		for c in cars:
			var n: Node3D = c.node
			if is_instance_valid(n):
				var tw := n.create_tween()
				tw.tween_property(n, "scale", Vector3.ONE * 0.01, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
				tw.tween_callback(n.queue_free)
		cars.clear()

func clear_all() -> void:
	for c in cars:
		if is_instance_valid(c.node):
			c.node.queue_free()
	cars.clear()
