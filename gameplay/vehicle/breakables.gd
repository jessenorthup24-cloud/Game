class_name Breakables
extends Node3D
## Small things your vehicle can plough through: bushes, flower beds, fences and yard mailboxes
## (the town decor registers them as it batches them, TownDecor.breakables). Hitting one at speed
## smashes it: it vanishes in a burst of leaves / petals / splinters with a crunch, the car loses a
## little speed and the camera bumps. They quietly grow back once you're well away.

const CELL := 10.0
const REGROW_AFTER := 45.0
const REGROW_DIST := 45.0
const RADIUS := {"bush": 0.9, "flowers": 0.6, "fence": 1.25, "mailbox": 0.45}
const SLOW := {"bush": 0.94, "flowers": 0.99, "fence": 0.88, "mailbox": 0.93}

var player: PlayerVehicle
var decor: Object
var _grid := {}            # Vector2i -> Array of breakable dicts
var _broken: Array = []
var _regrow_t := 2.0

func setup(p: PlayerVehicle, d: Object) -> void:
	player = p
	decor = d
	if decor == null:
		return
	for b in decor.breakables:
		var k := _cell(b.pos)
		if not _grid.has(k):
			_grid[k] = []
		_grid[k].append(b)

func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))

func _physics_process(delta: float) -> void:
	if player == null or not is_instance_valid(player) or GP.on_foot:
		return
	var spd := absf(player.speed)
	if spd < 1.5:
		return
	var pos := player.global_position
	var half: float = player.model.size.x * 0.5 if player.model else 0.9
	var reach: float = player.half_length()
	var fwd := -player.global_transform.basis.z
	var c := _cell(pos)
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var list: Array = _grid.get(c + Vector2i(dx, dz), [])
			for b in list:
				if b.broken:
					continue
				var rel: Vector3 = b.pos - pos
				rel.y = 0.0
				var along := absf(rel.dot(fwd))
				var side := absf(rel.dot(Vector3(-fwd.z, 0, fwd.x)))
				var r: float = RADIUS.get(b.kind, 0.8)
				if along < reach + r and side < half + r:
					_smash(b, fwd * spd)
	_regrow_t -= delta
	if _regrow_t <= 0.0:
		_regrow_t = 2.0
		_regrow()

func _smash(b: Dictionary, vel: Vector3) -> void:
	b.broken = true
	b.t = Time.get_ticks_msec() * 0.001
	_broken.append(b)
	var mmi: MultiMeshInstance3D = b.mmi
	if is_instance_valid(mmi):
		mmi.multimesh.set_instance_transform(b.idx, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), (b.pos as Vector3) - Vector3.UP * 5.0))
	var body: Node = b.get("body")
	if body and is_instance_valid(body):
		(body as CollisionObject3D).collision_layer = 0
	var p: Vector3 = b.pos
	var dir := vel.normalized()
	match b.kind:
		"bush":
			_debris(p + Vector3.UP * 0.6, dir, Color("#5aa548"), Color("#3f8f3f"), 26, Vector3(0.24, 0.08, 0.18), 5.0)
			_debris(p + Vector3.UP * 0.4, dir, Color("#7a5230"), Color("#5b3a20"), 6, Vector3(0.06, 0.06, 0.45), 4.0)
			GP.sfx("bush_rustle", p, -2.0, randf_range(0.9, 1.15))
		"flowers":
			_debris(p + Vector3.UP * 0.3, dir, Color("#ff6f9c"), Color("#ffc145"), 18, Vector3(0.11, 0.03, 0.11), 3.5)
			GP.sfx("bush_rustle", p, -8.0, 1.3)
		"fence":
			_debris(p + Vector3.UP * 0.6, dir, Color("#b07a45"), Color("#7d522c"), 12, Vector3(0.12, 0.08, 0.8), 6.5)
			GP.sfx("wood_snap", p, 0.0, randf_range(0.9, 1.1))
		"mailbox":
			_debris(p + Vector3.UP * 0.9, dir, Color("#3aa6a0"), Color("#fffaf0"), 14, Vector3(0.18, 0.12, 0.16), 5.5)
			GP.sfx("traffic_cone_hit_01", p, -2.0, 0.9)
	player.speed *= float(SLOW.get(b.kind, 0.95))
	if b.kind != "flowers":
		Events.player_bumped.emit(0.25 if b.kind == "bush" else 0.45)
		GP.haptic(30, 0.5)

## A burst of tumbling bits flung forward and up, colours mixed between a and b.
func _debris(at: Vector3, dir: Vector3, a: Color, b: Color, n: int, size: Vector3, speed: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = n
	p.lifetime = 1.1
	p.explosiveness = 0.95
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.9
	bm.material = m
	p.mesh = bm
	p.direction = (dir * 0.8 + Vector3.UP).normalized()
	p.spread = 55.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -12, 0)
	p.damping_min = 0.5
	p.damping_max = 1.5
	p.angular_velocity_min = -600
	p.angular_velocity_max = 600
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var g := Gradient.new()
	g.set_color(0, a)
	g.set_color(1, b)
	p.color_initial_ramp = g
	add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(1.6).timeout.connect(p.queue_free)

func _regrow() -> void:
	var now := Time.get_ticks_msec() * 0.001
	var me := GP.actor_pos(player)
	for b in _broken.duplicate():
		if now - float(b.t) < REGROW_AFTER or GP.flat_dist(b.pos, me) < REGROW_DIST:
			continue
		var mmi: MultiMeshInstance3D = b.mmi
		if is_instance_valid(mmi):
			mmi.multimesh.set_instance_transform(b.idx, b.xf)
		var body: Node = b.get("body")
		if body and is_instance_valid(body):
			(body as CollisionObject3D).collision_layer = GP.LAYER_PROPS
		b.broken = false
		_broken.erase(b)
