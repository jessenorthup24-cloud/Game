class_name Critters
extends Node3D
## The animals about town (farm paddock, pond ducks, gulls on the sand). They potter, look round when
## you come near, and hop or flutter out of the way: you can never drive or walk through one.

var main: Node
var list: Array = []          # {node, home, r, bird, t, hop, vel, face}

func setup(m: Node, nodes: Array) -> void:
	main = m
	for n in nodes:
		var mi := n as MeshInstance3D
		if mi == null or not is_instance_valid(mi):
			continue
		mi.add_to_group("critter")
		var s: Vector3 = mi.mesh.get_aabb().size * mi.scale.x
		list.append({"node": mi, "home": mi.global_position, "r": clampf(maxf(s.x, s.z * 0.6) * 0.5, 0.3, 1.2),
			"bird": s.y < 0.9 * 1.3 and s.z < 1.4, "t": randf() * 6.0, "hop": 0.0, "vel": Vector3.ZERO, "goal": mi.global_position})

func _physics_process(delta: float) -> void:
	if main == null or main.player == null:
		return
	var me := GP.actor_pos(main.player)
	for c in list:
		var n: MeshInstance3D = c.node
		if not is_instance_valid(n) or not n.is_visible_in_tree():
			continue
		var p := n.global_position
		if GP.flat_dist(p, me) > 45.0:
			continue
		var home: Vector3 = c.home
		var ground := home.y
		var flat := Vector3(p.x, ground, p.z)
		var q := PropPhysics.incoming(flat, 0.55)
		if not q.is_empty() and c.hop <= 0.0:
			var s := Vector3(-(q.fwd as Vector3).z, 0, (q.fwd as Vector3).x)
			var side := signf((flat - (q.pos as Vector3)).dot(s))
			c.vel = s * (side if side != 0.0 else 1.0) * (6.5 if c.bird else 5.0)
			c.hop = 0.55
			GP.sfx("plush_squeak", p, -14.0, 1.6 if c.bird else 0.6)
		var goal: Vector3 = c.goal
		c.t -= delta
		if c.hop > 0.0:
			c.hop = maxf(0.0, c.hop - delta)
			flat += (c.vel as Vector3) * delta
			if c.hop == 0.0:
				c.goal = flat
				c.t = 3.0
		elif c.t <= 0.0:
			c.t = randf_range(2.5, 7.0)
			c.goal = home + Vector3(randf_range(-2.5, 2.5), 0, randf_range(-2.5, 2.5))
		else:
			var to := goal - flat
			to.y = 0.0
			if to.length() > 0.2:
				flat += to.normalized() * minf(0.7 * delta, to.length())
				n.rotation.y = lerp_angle(n.rotation.y, atan2(to.x, to.z), 1.0 - exp(-3.0 * delta))
		flat = PropPhysics.push_out(flat, c.r)
		var air := sin(clampf(c.hop / 0.55, 0.0, 1.0) * PI) * (1.6 if c.bird else 0.7)
		n.global_position = Vector3(flat.x, ground + air, flat.z)
