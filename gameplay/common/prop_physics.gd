class_name PropPhysics
extends Node3D
## Nothing in town is walk-through. Every moving thing (your car, you on foot, traffic, people,
## zombies, animals) is a "pusher", and what it touches reacts:
##   plants      bend out of the way and spring back (plant.gdshader; bushes also rustle and shed leaves)
##   loose props fences, bins, benches, cones, crates, signs, mailboxes, rocks... stand solid for people,
##               and become a real physics body the moment a vehicle hits them: they go flying, tumble,
##               and can be shoved around afterwards. You can kick the light ones over on foot.
##   people and animals step or hop out of the way (push_out)
## Buildings, trees, lamp posts, big boulders and containers are simply solid (TownDecor colliders).
## Knocked props quietly return once you're well away. TownDecor registers everything in decor.props.

const CELL := 10.0
const REGROW_AFTER := 40.0
const REGROW_DIST := 60.0
const MAX_LIVE := 44              # flying / fallen bodies at once (phones); the oldest tidies itself away
const KICK_MASS := 13.0           # the heaviest thing you can knock over on foot
const SHADER_PUSHERS := 8

## Refilled every physics frame: {node, pos, fwd, hl, hw, vel, kind}. kind: car, walker, person
static var pushers: Array = []
static var _inst: PropPhysics

var main: Node
var decor: Object
var _grid := {}                   # Vector2i -> Array of prop dicts
var _bushes := {}                 # Vector2i -> Array of bush / flower dicts
var _live: Array = []             # knocked props, oldest first
var _tick := 0.0
var _shapes := {}                 # mesh -> PackedVector3Array hull
var _warm: Array = []
var _rustle_cd := 0.0
var _mats: Array = []

func setup(m: Node, d: Object) -> void:
	main = m
	decor = d
	_inst = self
	pushers = []
	if decor == null:
		return
	for p in decor.props:
		_add(_grid, p)
		if p.mesh and not _warm.has(p.mesh):
			_warm.append(p.mesh)
	for b in decor.bushes:
		_add(_bushes, b)
	_mats = decor.plant_mats.values()

func _add(grid: Dictionary, p: Dictionary) -> void:
	var k := _cell(p.xf.origin)
	if not grid.has(k):
		grid[k] = []
	grid[k].append(p)

static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))

# ------------------------------------------------------------------ who is moving
func _collect() -> void:
	pushers.clear()
	if main == null or main.player == null or not is_instance_valid(main.player):
		return
	var car: PlayerVehicle = main.player
	if car.model:
		pushers.append({"node": car, "pos": car.global_position, "fwd": car.forward(), "hl": car.half_length(),
			"hw": car.model.size.x * 0.5, "vel": car.planar_vel, "kind": "car", "player": true})
		var tow: Variant = main.jobs.get("_tow_car") if main.jobs else null
		if tow is VehicleModel and is_instance_valid(tow):
			pushers.append({"node": tow, "pos": tow.global_position, "fwd": _flat_fwd(tow), "hl": tow.size.z * 0.5,
				"hw": tow.size.x * 0.5, "vel": car.planar_vel, "kind": "car"})
	var me := GP.actor_pos(car)
	if main.walker and is_instance_valid(main.walker):
		var w: PlayerWalker = main.walker
		pushers.append({"node": w, "pos": w.global_position, "fwd": _flat_fwd(w), "hl": 0.34, "hw": 0.34,
			"vel": Vector3(w.velocity.x, 0, w.velocity.z), "kind": "walker"})
	if main.traffic:
		for c in main.traffic.cars:
			var n: Node3D = c.node
			if not is_instance_valid(n) or GP.flat_dist(n.global_position, me) > 80.0 or n.scale.x < 0.9:
				continue
			var f := _flat_fwd(n)
			pushers.append({"node": n, "pos": n.global_position, "fwd": f, "hl": c.model.size.z * 0.5,
				"hw": c.model.size.x * 0.5, "vel": f * float(c.speed), "kind": "car"})
	for g in ["townsfolk", "zombie", "critter"]:
		for n in get_tree().get_nodes_in_group(g):
			if n is Node3D and GP.flat_dist(n.global_position, me) < 40.0:
				pushers.append({"node": n, "pos": n.global_position, "fwd": _flat_fwd(n), "hl": 0.35, "hw": 0.35,
					"vel": Vector3.ZERO, "kind": "person"})

static func _flat_fwd(n: Node3D) -> Vector3:
	var f := -n.global_transform.basis.z
	f.y = 0.0
	return f.normalized() if f.length() > 0.001 else Vector3.FORWARD

## Where something of radius r standing at p has to be so that no vehicle (and, unless `cars_only`,
## not you either) overlaps it. Returns p itself when nothing is touching.
static func push_out(p: Vector3, r: float, cars_only := false) -> Vector3:
	for q in pushers:
		if q.kind == "person" or (cars_only and q.kind != "car"):
			continue
		var d: Vector3 = p - q.pos
		if absf(d.y) > 2.5:
			continue
		var f: Vector3 = q.fwd
		var s := Vector3(-f.z, 0, f.x)
		var a := d.dot(f)
		var b := d.dot(s)
		var ex: float = q.hl + r - absf(a)
		var ey: float = q.hw + r - absf(b)
		if ex <= 0.0 or ey <= 0.0:
			continue
		# out through the nearer side; cars at speed always push you sideways, never along with them
		if ey < ex or (q.vel as Vector3).length() > 3.0:
			p += s * ey * (1.0 if b >= 0.0 else -1.0)
		else:
			p += f * ex * (1.0 if a >= 0.0 else -1.0)
	return p

## The fastest vehicle about to reach p (within `secs`), or {}: people and animals hop clear of it.
static func incoming(p: Vector3, secs := 0.6) -> Dictionary:
	for q in pushers:
		if q.kind != "car":
			continue
		var v: Vector3 = q.vel
		var sp := v.length()
		if sp < 2.0:
			continue
		var dir := v / sp
		var d: Vector3 = p - q.pos
		var a := d.dot(dir)
		if a < 0.0 or a > float(q.hl) + 0.8 + sp * secs:
			continue
		if absf(d.dot(Vector3(-dir.z, 0, dir.x))) < float(q.hw) + 0.8:
			return q
	return {}

# ------------------------------------------------------------------ every frame
func _physics_process(delta: float) -> void:
	_collect()
	_rustle_cd -= delta
	if not _warm.is_empty():
		_hull(_warm.pop_back())            # one a frame, so the first crash never hitches
	for q in pushers:
		if q.kind == "person":
			continue
		_touch(q, delta)
	_feed_plants()
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.5
		_tidy()

func _touch(q: Dictionary, delta: float) -> void:
	var v: Vector3 = q.vel
	var sp := v.length()
	if sp < 0.4:
		return
	var c := _cell(q.pos)
	var f: Vector3 = q.fwd
	var s := Vector3(-f.z, 0, f.x)
	var ahead := v * delta * 1.5               # catch it just before we'd overlap
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var k := c + Vector2i(dx, dz)
			for p in _grid.get(k, []):
				if p.broken or (q.kind == "walker" and p.mass > KICK_MASS):
					continue
				var o: Vector3 = p.c
				var rel: Vector3 = o - q.pos
				if absf(rel.y) > 1.6 or rel.length_squared() > 160.0:
					continue
				rel -= ahead
				var bx: Vector3 = (p.xf as Transform3D).basis.x.normalized()
				var bz := Vector3(-bx.z, 0, bx.x)
				var hf: Vector3 = p.half
				var ex := absf(bx.dot(f)) * hf.x + absf(bz.dot(f)) * hf.z
				var ey := absf(bx.dot(s)) * hf.x + absf(bz.dot(s)) * hf.z
				if absf(rel.dot(f)) < float(q.hl) + ex + 0.05 and absf(rel.dot(s)) < float(q.hw) + ey + 0.05:
					if _standing(p):
						_knock(p, q, sp)
			if q.kind == "car" or _rustle_cd <= 0.0:
				for b in _bushes.get(k, []):
					var rel: Vector3 = b.xf.origin - q.pos
					var inside: bool = absf(rel.dot(f)) < float(q.hl) + b.r * 0.6 and absf(rel.dot(s)) < float(q.hw) + b.r * 0.6
					if inside and not b.touched:
						b.touched = true
						_rustle(b, q, sp)
					elif not inside and b.touched and rel.length() > float(q.hl) + b.r + 1.0:
						b.touched = false

func _standing(p: Dictionary) -> bool:
	if p.node == null:
		return true
	if not is_instance_valid(p.node):
		p.broken = true                    # its job is over
		return false
	return (p.node as Node3D).is_visible_in_tree()

# ------------------------------------------------------------------ plants
func _feed_plants() -> void:
	var a := PackedVector4Array()
	var b := PackedVector4Array()
	var me := GP.actor_pos(main.player) if main and main.player else Vector3.ZERO
	var list := pushers.filter(func(q): return GP.flat_dist(q.pos, me) < 42.0)
	if list.size() > SHADER_PUSHERS:
		list.sort_custom(func(x, y): return GP.flat_dist(x.pos, me) < GP.flat_dist(y.pos, me))
		list.resize(SHADER_PUSHERS)
	for q in list:
		var f: Vector3 = q.fwd
		var hw: float = q.hw
		var core := maxf(float(q.hl) - hw, 0.0)
		var wake := clampf((q.vel as Vector3).length() * 0.45, 0.25, 7.0)
		var back := -f if (q.vel as Vector3).dot(f) >= -0.1 else f
		var nose: Vector3 = q.pos - back * core
		var tail: Vector3 = q.pos + back * (core + wake)
		a.append(Vector4(nose.x, nose.y, nose.z, hw))
		b.append(Vector4(tail.x, tail.y, tail.z, clampf(core * 2.0 / (core * 2.0 + wake), 0.0, 0.98)))
	while a.size() < SHADER_PUSHERS:
		a.append(Vector4.ZERO)
		b.append(Vector4.ZERO)
	for m in _mats:
		(m as ShaderMaterial).set_shader_parameter("push_n", list.size())
		(m as ShaderMaterial).set_shader_parameter("focus", me)
		(m as ShaderMaterial).set_shader_parameter("push_a", a)
		(m as ShaderMaterial).set_shader_parameter("push_b", b)

func _rustle(b: Dictionary, q: Dictionary, sp: float) -> void:
	var p: Vector3 = b.xf.origin
	if q.kind != "car":
		_rustle_cd = 0.5
		GP.sfx("bush_rustle", p, -14.0, randf_range(1.1, 1.4))
		return
	if b.kind == "bush":
		_debris(p + Vector3.UP * 0.6, (q.vel as Vector3).normalized(), Color("#5aa548"), Color("#3f8f3f"), int(clampf(sp * 1.4, 5, 20)), Vector3(0.22, 0.07, 0.16), 2.0 + sp * 0.22)
		GP.sfx("bush_rustle", p, -4.0, randf_range(0.9, 1.15))
		if q.get("player", false):
			main.player.speed *= 0.97
			GP.haptic(15, 0.25)
	elif sp > 4.0:
		_debris(p + Vector3.UP * 0.3, (q.vel as Vector3).normalized(), Color("#ff6f9c"), Color("#ffc145"), 5, Vector3(0.1, 0.03, 0.1), 2.5)

# ------------------------------------------------------------------ knocking things over
func _hull(mesh: Mesh) -> PackedVector3Array:
	if mesh == null:
		return PackedVector3Array()
	if not _shapes.has(mesh):
		var sh := mesh.create_convex_shape(true, true)
		_shapes[mesh] = sh.points if sh else PackedVector3Array()
	return _shapes[mesh]

func _knock(p: Dictionary, q: Dictionary, sp: float) -> void:
	p.broken = true
	p.t = Time.get_ticks_msec() * 0.001
	var xf: Transform3D = p.xf
	if p.node and p.mesh:
		xf = (p.node as Node3D).global_transform
	var rb := RigidBody3D.new()
	rb.mass = p.mass
	rb.collision_layer = GP.LAYER_DEBRIS
	rb.collision_mask = GP.LAYER_WORLD | GP.LAYER_PLAYER | GP.LAYER_TRAFFIC | GP.LAYER_PROPS | GP.LAYER_DEBRIS | GP.LAYER_PEOPLE
	rb.continuous_cd = true
	rb.linear_damp = 0.25
	rb.angular_damp = 0.7
	var pm := PhysicsMaterial.new()
	pm.friction = 0.75
	pm.bounce = 0.28
	rb.physics_material_override = pm
	var sc: float = p.scale
	var cs := CollisionShape3D.new()
	var pts := _hull(p.mesh)
	if pts.size() >= 4:
		var scaled := PackedVector3Array()
		for v in pts:
			scaled.append(v * sc)
		var hull := ConvexPolygonShape3D.new()
		hull.points = scaled
		cs.shape = hull
	else:
		var bx := BoxShape3D.new()
		bx.size = (p.half as Vector3) * 2.0
		cs.shape = bx
		cs.position = p.mid
	rb.add_child(cs)
	if p.mesh:
		var mi := MeshInstance3D.new()
		mi.mesh = p.mesh
		mi.scale = Vector3.ONE * sc
		rb.add_child(mi)
	add_child(rb)
	rb.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin + Vector3.UP * 0.05)
	_show(p, false)
	p.rb = rb
	_live.append(p)
	# the hit: away from the vehicle, up and out to the side it was standing on, lighter things faster
	var v: Vector3 = q.vel
	var dir := v / maxf(sp, 0.01)
	var side := Vector3(-dir.z, 0, dir.x)
	var off: float = (xf.origin - (q.pos as Vector3)).dot(side)
	var light := clampf(1.25 - p.mass / 140.0, 0.45, 1.2)
	var up := 1.2 + sp * 0.24 * light
	if q.kind == "walker":
		light *= 0.7
		up = 0.9
	rb.linear_velocity = dir * sp * light + side * signf(off) * minf(1.0 + absf(off), 2.0) * sp * 0.12 + Vector3.UP * up
	var spin := side.normalized() * -(2.0 + sp * 0.45) * light
	rb.angular_velocity = spin.rotated(Vector3.UP, randf_range(-0.7, 0.7)) + Vector3.UP * randf_range(-3.0, 3.0)
	_react(p, q, sp, xf.origin, dir)

## Sound, bits and a nudge to the camera for each sort of thing.
func _react(p: Dictionary, q: Dictionary, sp: float, at: Vector3, dir: Vector3) -> void:
	var hard := clampf(sp / 14.0, 0.15, 1.0)
	var vol := -9.0 + hard * 8.0 - clampf(GP.flat_dist(at, GP.actor_pos(main.player)) * 0.1, 0.0, 12.0)
	match str(p.kind):
		"fence":
			_debris(at + Vector3.UP * 0.6, dir, Color("#b07a45"), Color("#7d522c"), int(4 + hard * 8), Vector3(0.1, 0.07, 0.5), 3.0 + sp * 0.25)
			GP.sfx("wood_snap", at, vol, randf_range(0.9, 1.15))
		"wood", "bench", "crate":
			_debris(at + Vector3.UP * 0.4, dir, Color("#b07a45"), Color("#7d522c"), int(3 + hard * 5), Vector3(0.09, 0.06, 0.35), 2.5 + sp * 0.2)
			GP.sfx("wood_snap", at, vol - 2.0, randf_range(0.7, 0.95))
		"rock":
			_debris(at + Vector3.UP * 0.2, dir, Color("#a39a8c"), Color("#7d766b"), 5, Vector3(0.1, 0.1, 0.1), 2.5)
			GP.sfx("kerb_hit", at, vol, randf_range(0.8, 1.2))
		"food":
			_debris(at + Vector3.UP * 0.3, dir, Color("#ff8c42"), Color("#ffc145"), 8, Vector3(0.12, 0.1, 0.12), 3.0)
			GP.sfx("bush_rustle", at, vol, 0.8)
		_:
			GP.sfx("traffic_cone_hit_01", at, vol, clampf(1.25 - p.mass * 0.006, 0.65, 1.2) * randf_range(0.93, 1.07))
	if q.get("player", false):
		main.player.speed *= clampf(1.0 - p.mass / 900.0, 0.86, 0.995)
		Events.player_bumped.emit(clampf(p.mass / 90.0, 0.12, 0.6) * hard)
		GP.haptic(int(18 + 25 * hard), 0.25 + 0.35 * hard)

func _show(p: Dictionary, on: bool) -> void:
	if p.mmi and is_instance_valid(p.mmi):
		(p.mmi as MultiMeshInstance3D).multimesh.set_instance_transform(p.idx, p.xf if on else Transform3D(Basis().scaled(Vector3.ONE * 0.0001), (p.xf as Transform3D).origin - Vector3.UP * 5.0))
	elif p.node and is_instance_valid(p.node):
		(p.node as Node3D).visible = on
	if p.body and is_instance_valid(p.body):
		(p.body as CollisionObject3D).collision_layer = GP.LAYER_PROPS if on else 0

## Stand things back up once nobody is around to see it, and never keep too many bodies about.
func _tidy() -> void:
	var now := Time.get_ticks_msec() * 0.001
	var me := GP.actor_pos(main.player)
	for p in _live.duplicate():
		var away := GP.flat_dist((p.xf as Transform3D).origin, me)
		var rb: RigidBody3D = p.get("rb")
		if rb and is_instance_valid(rb):
			if rb.global_position.y < -6.0 or GP.flat_dist(rb.global_position, me) > 120.0:
				rb.queue_free()
				p.rb = null
		if now - float(p.t) > REGROW_AFTER and away > REGROW_DIST and (p.rb == null or not is_instance_valid(p.rb) or GP.flat_dist(rb.global_position, me) > 35.0):
			_restore(p)
	var bodies := _live.filter(func(p): return p.get("rb") != null and is_instance_valid(p.rb))
	for i in maxi(0, bodies.size() - MAX_LIVE):
		var old: Dictionary = bodies[i]
		var rb: RigidBody3D = old.rb
		old.rb = null
		rb.freeze = true
		rb.collision_layer = 0
		for c in rb.get_children():
			if c is MeshInstance3D:
				var tw := (c as Node3D).create_tween()
				tw.tween_property(c, "scale", Vector3.ONE * 0.01, 0.3)
				tw.tween_callback(rb.queue_free)

func _restore(p: Dictionary) -> void:
	_live.erase(p)
	if p.get("rb") != null and is_instance_valid(p.rb):
		(p.rb as Node).queue_free()
	p.rb = null
	if p.node != null and not is_instance_valid(p.node):
		return
	_show(p, true)
	p.broken = false

## A burst of tumbling bits flung forward and up, colours mixed between a and b.
func _debris(at: Vector3, dir: Vector3, a: Color, b: Color, n: int, size: Vector3, speed: float) -> void:
	if GP.flat_dist(at, GP.actor_pos(main.player)) > 60.0:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = maxi(n, 1)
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
