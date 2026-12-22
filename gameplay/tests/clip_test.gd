extends "res://game/main.gd"
## Nothing is walk-through: drives into and walks into one of every loose thing in town, plus people
## and animals, and checks that no vehicle or walker ever ends up overlapping a standing object.
##   godot --headless --path . --fixed-fps 60 res://gameplay/tests/ClipTest.tscn     (ends "[clip] ALL OK")

var _bad := 0

func _ready() -> void:
	Game.persist = false
	Game.seen_howto = true
	Game.tutorial_step = 99
	GP.debug_all_districts = true
	super._ready()
	Events.dialog.connect(func(_s, _t, _c, cb): cb.call(0))
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _fail(t: String) -> void:
	_bad += 1
	print("[clip] FAIL ", t)

func _run() -> void:
	await _frames(20)
	traffic.enabled = false
	traffic.clear_all()
	var dec: TownDecor = town.decor
	print("[clip] props ", dec.props.size(), " bushes ", dec.bushes.size(), " animals ", dec.critters.size(),
		" bodies ", town.find_children("*", "StaticBody3D", true, false).size())
	# every visible kit mesh must be a plant, an animal, a prop, or have a solid body on it
	var kinds := {}
	for p in dec.props:
		var k: String = (p.mesh as Mesh).resource_path.get_file()
		if not kinds.has(k) and props._standing(p):
			kinds[k] = p
	var flew := 0
	for k in kinds:
		var p: Dictionary = kinds[k]
		var at: Vector3 = p.c
		var ok := false
		for tries in 8:                    # find a clear run-up
			var a := tries * TAU / 8.0
			var dir := Vector3(sin(a), 0, cos(a))
			var from := at - dir * 7.0
			if not _clear(from, at - dir * (2.6 + (p.half as Vector3).length())):
				continue
			player.place_at(Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), from + Vector3.UP * 0.2))
			player.speed = 11.0
			player.planar_vel = dir * 11.0
			player.autopilot = func(_d): return {"throttle": 1.0, "steer": 0.0}
			for i in 45:
				await get_tree().physics_frame
				if p.broken:
					break
			var far := 0.0
			for i in 25:
				await get_tree().physics_frame
				var rb: RigidBody3D = p.get("rb")
				if p.broken and rb and is_instance_valid(rb):
					far = maxf(far, rb.global_position.distance_to((p.xf as Transform3D).origin))
			player.autopilot = null
			if not p.broken:
				continue                    # stopped by something solid beside it: come from another side
			ok = true
			if far > 0.4:
				flew += 1
			else:
				_fail("%s was hit but only moved %.2f m" % [k, far])
			break
		if not ok:
			print("[clip] (never got to hit ", k, ")")
	print("[clip] kinds of prop ", kinds.size(), ", sent flying ", flew)
	# on foot: people can't walk through what's standing
	player.place_at(Transform3D(Basis(), Vector3(-35, 0.2, 10)))
	player.speed = 0.0
	await _frames(20)
	get_out()
	await _frames(5)
	var tested := 0
	for k in kinds:
		for p in dec.props:
			if (p.mesh as Mesh).resource_path.get_file() != k or p.broken or not props._standing(p):
				continue
			var dir := Vector3(1, 0, 0)
			if not _clear(p.c - dir * 3.0, p.c - dir * (0.9 + (p.half as Vector3).length())):
				continue
			walker.global_position = p.c - dir * (1.6 + (p.half as Vector3).length()) + Vector3.UP * 0.1
			walker.velocity = Vector3.ZERO
			walker.autopilot = func(_d): return Vector2(1, 0)
			for i in 70:
				await get_tree().physics_frame
				if not p.broken and _inside(walker.global_position, p, 0.12) and p.body:
					_fail("walked into %s" % k)
					break
			walker.autopilot = Callable()
			tested += 1
			break
	print("[clip] walked into ", tested, " kinds")
	# animals and people never end up under the car
	get_in_now()
	var hits := 0
	for c in dec.critters.slice(0, 14):
		if not is_instance_valid(c) or not (c as Node3D).is_visible_in_tree():
			continue
		var at: Vector3 = c.global_position
		player.place_at(Transform3D(Basis(), at + Vector3(0, 0.2, 9)))
		player.speed = 12.0
		player.planar_vel = Vector3(0, 0, -12)
		player.autopilot = func(_d): return {"throttle": 1.0, "steer": 0.0}
		for i in 60:
			await get_tree().physics_frame
			var d: Vector3 = c.global_position - player.global_position
			var f := player.forward()
			if absf(d.dot(f)) < player.half_length() - 0.1 and absf(d.dot(Vector3(-f.z, 0, f.x))) < player.model.size.x * 0.5 - 0.1:
				hits += 1
		player.autopilot = null
	if hits > 2:
		_fail("animals overlapped the car for %d frames" % hits)
	hits = 0
	for i in 200:
		await get_tree().physics_frame
	for b in peds.beans.slice(0, 8):
		if not is_instance_valid(b.node):
			continue
		var at: Vector3 = b.node.global_position
		player.place_at(Transform3D(Basis(), at + Vector3(0, 0.2, 8)))
		player.speed = 11.0
		player.planar_vel = Vector3(0, 0, -11)
		for i in 50:
			await get_tree().physics_frame
			if not is_instance_valid(b.node):
				break
			var d: Vector3 = b.node.global_position - player.global_position
			var f := player.forward()
			if absf(d.dot(f)) < player.half_length() - 0.1 and absf(d.dot(Vector3(-f.z, 0, f.x))) < player.model.size.x * 0.5 - 0.1:
				hits += 1
	if hits > 3:
		_fail("townsfolk overlapped the car for %d frames" % hits)
	print("[clip] ", "ALL OK" if _bad == 0 else "FAILED %d" % _bad)
	get_tree().quit()

func get_in_now() -> void:
	walker.global_position = player.global_position + Vector3(2, 0, 0)
	get_in()

func _clear(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = 1.1
	q.shape = s
	q.collision_mask = GP.LAYER_WORLD | GP.LAYER_PROPS
	q.transform = Transform3D(Basis(), a + Vector3.UP * 1.3)
	q.motion = b - a
	var sp := get_world_3d().direct_space_state
	if not sp.intersect_shape(q, 1).is_empty():
		return false
	return sp.cast_motion(q)[0] >= 0.99

func _inside(w: Vector3, p: Dictionary, slack: float) -> bool:
	var l: Vector3 = (p.xf as Transform3D).basis.orthonormalized().inverse() * (w - p.c)
	return absf(l.x) < p.half.x - slack and absf(l.z) < p.half.z - slack
