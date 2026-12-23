extends Node3D
## A handful of cute "bean" townsfolk strolling near parks, shops and houses. They waddle,
## wave back when honked at and hop out of the way of the car. Count grows with restorations.

const KINDS := ["park", "crowd", "shop", "market", "beach", "house", "bus_stop", "post_office"]
const NEAR_MIN := 18.0
const NEAR_MAX := 60.0            # close enough that you actually meet them
const DESPAWN := 85.0

var player: PlayerVehicle
var beans: Array = []      # {node, a:Vector3, b:Vector3, t:float, speed, dir, wait, hop_cd}
var _spots: Array = []
var _t := 0.0
var enabled := true

## Townsfolk head indoors (zombie events): everyone fades away, nobody new comes out until resumed.
func pause_crowd(on: bool) -> void:
	enabled = not on
	if on:
		for b in beans:
			var n: Node3D = b.node
			if is_instance_valid(n):
				var tw := n.create_tween()
				tw.tween_property(n, "scale", Vector3.ONE * 0.01, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
				tw.tween_callback(n.queue_free)
		beans.clear()
var _rng := RandomNumberGenerator.new()

func setup(p: PlayerVehicle) -> void:
	player = p
	_rng.randomize()
	_collect_spots()
	Events.player_honked.connect(_on_honk)
	Events.district_unlocked.connect(func(_d): _collect_spots())

func _collect_spots() -> void:
	_spots.clear()
	var unlocked := GP.unlocked_districts()
	for k in KINDS:
		for s in GP.spots(k):
			if unlocked.has(s.get("district", GP.district_at(s.pos))):
				_spots.append(s)

func target_count() -> int:
	var n := clampi(8 + Game.restorations.size(), 8, 22)
	return n / 2 if Game.settings.get("quality", "high") == "low" else n   # battery saver: half the crowd

func _process(delta: float) -> void:
	if player == null:
		return
	_t -= delta
	if _t <= 0.0:
		_t = 1.2
		_manage()
	var now := Time.get_ticks_msec() * 0.001
	for b in beans:
		var n: Node3D = b.node
		if not is_instance_valid(n):
			continue
		b.hop_cd -= delta
		# step aside when the car gets close
		var q := PropPhysics.incoming(n.global_position, 0.7) if b.hop_cd <= 0.0 else {}
		if not q.is_empty():
			b.hop_cd = 0.8
			var f: Vector3 = (q.vel as Vector3).normalized()
			var side := Vector3(-f.z, 0, f.x)
			var off := (n.global_position - (q.pos as Vector3)).dot(side)
			_hop(n, side * (1.0 if off >= 0.0 else -1.0) * (float(q.hw) + 1.4 - absf(off)))
			continue
		# you're standing in the way: wait a moment, then turn back
		if GP.on_foot:
			var me := GP.actor_pos(player)
			var ahead := (b.b if b.dir > 0 else b.a) as Vector3 - n.global_position
			ahead.y = 0.0
			if GP.flat_dist(me, n.global_position) < 0.95 and ahead.dot(me - n.global_position) > 0.0 and b.wait <= 0.0:
				b.wait = 1.2
				b.dir = -b.dir
				continue
		if b.wait > 0.0:
			b.wait -= delta
			n.rotation.z = 0.0
			continue
		var target: Vector3 = b.b if b.dir > 0 else b.a
		var to := target - n.global_position
		to.y = 0
		if to.length() < 0.3:
			b.dir = -b.dir
			b.wait = _rng.randf_range(1.0, 4.0)
			continue
		var step: Vector3 = to.normalized() * float(b.speed) * delta
		n.global_position += step
		n.rotation.y = GP.damp_angle(n.rotation.y, atan2(-to.x, -to.z), 8.0, delta)
		if not (n is Citizen):
			n.rotation.z = sin(now * 9.0 + b.phase) * 0.09    # bean waddle (citizens have a real walk cycle)

func _manage() -> void:
	if not enabled:
		return
	var pp := GP.actor_pos(player)
	var cam := get_viewport().get_camera_3d()
	var er: Node = get_parent().get("errands")
	for b in beans.duplicate():
		if not is_instance_valid(b.node) or GP.flat_dist(b.node.global_position, pp) > DESPAWN:
			if is_instance_valid(b.node):
				b.node.queue_free()
			beans.erase(b)
	if _spots.is_empty():
		return
	var tries := 0
	while beans.size() < target_count() and tries < 8:
		tries += 1
		var s: Dictionary = _spots[_rng.randi() % _spots.size()]
		var d := GP.flat_dist(s.pos, pp)
		if d < NEAR_MIN or d > NEAR_MAX:
			continue
		if d < 42.0 and cam and cam.is_position_in_frustum(s.pos):
			continue                          # nobody pops up in front of your eyes
		var yaw: float = float(s.get("yaw", 0.0))
		var along := Basis(Vector3.UP, yaw) * Vector3.RIGHT
		# spots are where cars stop: stroll on the pavement beside them, not in the road
		var at: Vector3 = er.pavement_spot(s) if er else s.pos
		var into: Vector3 = at - s.pos
		at += into.normalized() * _rng.randf_range(0.0, 1.6) + along * _rng.randf_range(-2, 2)
		var a: Vector3 = at - along * _rng.randf_range(2.0, 6.0)
		var bpt: Vector3 = at + along * _rng.randf_range(2.0, 6.0)
		# only stroll where there's nothing in the way (planters, shelters, benches, walls, cars)
		var clear := _clear_walk(a, bpt)
		if clear.is_empty():
			continue
		a = clear[0]
		bpt = clear[1]
		var n := Markers.bean(-1, 1.0, str(s.get("district", GP.district_at(s.pos))))
		add_child(n)
		n.global_position = a
		if n is Citizen:
			n.be_solid()
		var bean := {"node": n, "a": a, "b": bpt, "dir": 1, "speed": _rng.randf_range(0.9, 1.5), "wait": _rng.randf_range(0.0, 2.0), "hop_cd": 0.0, "phase": _rng.randf() * TAU}
		beans.append(bean)
		n.scale = Vector3.ONE * 0.01
		var tw := n.create_tween()
		tw.tween_property(n, "scale", Vector3.ONE * 1.3, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## A walkable stretch from a toward b: [a, b'] where b' stops short of the first obstacle, or [] if
## a itself is inside something or the clear stretch is too short to bother walking.
func _clear_walk(a: Vector3, b: Vector3) -> Array:
	var space := get_viewport().world_3d.direct_space_state if get_viewport() else null
	if space == null:
		return [a, b]
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.5
	q.shape = cap
	q.collision_mask = GP.LAYER_WORLD | GP.LAYER_PLAYER | GP.LAYER_TRAFFIC | GP.LAYER_PROPS
	q.transform = Transform3D(Basis(), a + Vector3.UP * 0.95)
	if not space.intersect_shape(q, 1).is_empty():
		return []
	q.motion = Vector3(b.x - a.x, 0, b.z - a.z)
	var r := space.cast_motion(q)
	var safe: float = r[0] if r.size() > 0 else 1.0
	if safe < 1.0:
		b = a + (b - a) * maxf(0.0, safe - 0.6 / maxf((b - a).length(), 0.01))
	if GP.flat_dist(a, b) < 2.0:
		return []
	return [a, b]

func _hop(n: Node3D, offset: Vector3) -> void:
	var from := n.global_position
	var c := _clear_walk(from, from + offset * 1.3)     # don't jump into a planter or a wall
	if c.is_empty():
		offset = Vector3.ZERO
	else:
		var room := GP.flat_dist(from, c[1])
		offset = offset.normalized() * minf(offset.length(), room)
	var tw := n.create_tween()
	tw.tween_method(func(t: float):
		if is_instance_valid(n):
			n.global_position = from + offset * t + Vector3.UP * sin(t * PI) * 0.9
	, 0.0, 1.0, 0.35)

func _on_honk(pos: Vector3) -> void:
	var waved := 0
	for b in beans:
		var n: Node3D = b.node
		if not is_instance_valid(n) or GP.flat_dist(n.global_position, pos) > 16.0 or waved >= 4:
			continue
		waved += 1
		b.wait = 1.2
		var to := pos - n.global_position
		n.rotation.y = atan2(-to.x, -to.z)
		if n.has_method("cheer"):
			n.cheer()
		var y := n.position.y
		var tw := n.create_tween()
		tw.tween_interval(0.1 * waved)
		tw.tween_property(n, "position:y", y + 0.6, 0.15).set_ease(Tween.EASE_OUT)
		tw.tween_property(n, "position:y", y, 0.15).set_ease(Tween.EASE_IN)
		var s := Markers.icon_sprite("heart", 0.9)
		n.add_child(s)
		s.position.y = 2.0
		var tw2 := s.create_tween()
		tw2.tween_property(s, "position:y", 2.8, 1.0)
		tw2.parallel().tween_property(s, "modulate:a", 0.0, 1.0).set_delay(0.4)
		tw2.tween_callback(s.queue_free)
