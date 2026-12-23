class_name DefendJob
extends Node3D
## "Defend the house": a giver lends you their district's foam blaster (Gear.BLASTERS) and the
## zombies come shambling out of the ground in waves, heading for the front door. The blaster picks
## the nearest zombie in range and fires on its own; you just move to keep them in reach. Zombies that
## reach the door knock on it (the home's health goes down); stand too close and they'll shove you.
## Clear every wave with the home standing to win; a home in great shape earns a tip.
##
## Zombies are the Quaternius zombie characters (Citizen with a zombie stem), rising out of the
## ground and going poof in a puff of smoke when tagged out.

const SPAWN_MIN := 14.0         # close enough to see them climb out on a phone screen
const SPAWN_MAX := 22.0
const DOOR_REACH := 1.5
const SHOVE_REACH := 1.25
const KNOCK_DAMAGE := 5.0

var er: Node                 # the errands node
var a: Dictionary            # the active errand dict
var gun: Dictionary
var gun_id := "popper"
var home := Vector3.ZERO     # the door the zombies want
var hp := 100.0
var tier := 0
var waves: Array[int] = []
var wave := -1
var to_spawn := 0
var spawn_t := 0.0
var break_t := 2.5
var zombies: Array = []
var darts: Array = []
var fire_t := 0.0
var spawn_points: Array = []
var tagged := 0
var won := false
var lost := false
var _label: Label3D
var _groan_t := 2.0

func setup(errands: Node, active: Dictionary) -> void:
	er = errands
	a = active
	gun_id = str(a.tpl.get("blaster", "popper"))
	gun = Gear.blaster(gun_id)
	var gp: Vector3 = a.giver_pos
	home = gp + (a.into as Vector3) * 0.6
	home.y = gp.y
	tier = maxi(0, TownLayout.DISTRICT_ORDER.find(str(a.tpl.get("district", "square"))))
	var base: Array = a.tpl.get("waves", [3, 5, 7])
	for n in base:
		waves.append(int(n) + tier)
	a.total = waves.size()
	a.count = 0
	a.par = 0.0
	# the giver steps aside, by the door
	var npc: Node3D = a.giver
	if is_instance_valid(npc):
		npc.global_position = gp + (a.along as Vector3) * 1.6 + (a.into as Vector3) * 0.4
	_find_spawn_points()
	_update_label()
	_mood(true)
	break_t = 3.5            # let the fog roll in before the first ones climb out

## The event's mood: the streets empty, a green-tinted fog rolls in, and it all lifts afterwards.
var _mood_on := false
func _mood(on: bool) -> void:
	if on == _mood_on:
		return
	_mood_on = on
	var main: Node = er.main
	if main.traffic and main.traffic.has_method("pause_traffic"):
		main.traffic.pause_traffic(on)
	if main.peds and main.peds.has_method("pause_crowd"):
		main.peds.pause_crowd(on)
	var town: Node = main.town
	if town and town.has_method("set_spooky"):
		var from: float = town.spooky
		var tw: Tween = town.create_tween()       # lives on the town: keeps going after this job is gone
		tw.tween_method(func(v: float) -> void: town.set_spooky(v), from, 1.0 if on else 0.0, 3.0 if on else 4.0).set_trans(Tween.TRANS_SINE)
	if on:
		GP.sfx("zombie_groan_2", home, -4.0, 0.7)

func cleanup() -> void:
	_mood(false)
	for z in zombies:
		if is_instance_valid(z.body):
			z.body.queue_free()
	zombies.clear()
	for d in darts:
		if is_instance_valid(d.node):
			d.node.queue_free()
	darts.clear()

## Mostly on the roads (they're open), in a ring around the house.
func _find_spawn_points() -> void:
	for i in 24:
		var ang := i * TAU / 24.0 + randf() * 0.2
		var r := randf_range(SPAWN_MIN + 2.0, SPAWN_MAX)
		var p := home + Vector3(cos(ang), 0, sin(ang)) * r
		var q := GP.nearest_road(p)
		if GP.flat_dist(q, p) < 8.0:
			p = q
		p.y = home.y
		var d := GP.flat_dist(p, home)
		if d < SPAWN_MIN or d > SPAWN_MAX + 6.0:
			continue
		if not er._is_free(p, Vector3(0.4, 0.8, 0.4)):
			continue
		if not _clear_line(p, home):
			continue
		spawn_points.append(p)
	if spawn_points.is_empty():
		for i in 6:
			var ang := i * TAU / 6.0
			spawn_points.append(home + Vector3(cos(ang), 0, sin(ang)) * 18.0)

## Nothing solid between a spawn point and the door (the house itself, right at the door, is fine).
func _clear_line(from: Vector3, to: Vector3) -> bool:
	var space := get_viewport().world_3d.direct_space_state if get_viewport() else null
	if space == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.8, to + Vector3.UP * 0.8, GP.LAYER_WORLD | GP.LAYER_PROPS)
	var hit := space.intersect_ray(q)
	return hit.is_empty() or GP.flat_dist(hit.position, to) < 3.0

func _alive() -> int:
	var n := 0
	for z in zombies:
		if z.state != "dead":
			n += 1
	return n

func objective_text() -> String:
	var title := str(a.tpl.get("title", "Defend the house"))
	if won:
		return title
	var w := clampi(wave + 1, 1, waves.size())
	var left := _alive() + to_spawn
	if left <= 0 and wave < 0:
		return "%s\nGet ready, here they come" % title
	return "%s\nWave %d/%d  ·  %d left  ·  door %d%%" % [title, w, waves.size(), left, int(ceil(hp))]

func zombies_about() -> bool:
	return zombies.any(func(z): return z.state == "walk" or z.state == "knock" or z.state == "hit")

func goal_point() -> Variant:
	var best: Variant = null
	var bd := INF
	for z in zombies:
		if z.state == "walk" or z.state == "knock" or z.state == "hit":
			var d := GP.flat_dist(z.body.global_position, home)
			if d < bd:
				bd = d
				best = (z.body as Node3D).global_position
	return best if best != null else home

## The home's health lives in the objective banner; the door flashes when it's knocked.
func _update_label() -> void:
	pass

# ------------------------------------------------------------------ waves
func _process(delta: float) -> void:
	if a.is_empty() or won or lost:
		return
	if wave < 0 or (to_spawn == 0 and _alive() == 0):
		break_t -= delta
		if break_t <= 0.0:
			if wave + 1 >= waves.size():
				_win()
				return
			wave += 1
			to_spawn = waves[wave]
			spawn_t = 0.3
			a.count = wave
			Events.toast.emit("Wave %d of %d: here they come!" % [wave + 1, waves.size()], "shield-check")
			er._say(["Here they come!", "More of them!", "Last wave, hold on!"][mini(wave, 2) if wave < waves.size() - 1 else 2], 2.0)
			er._announce()
			break_t = 4.0
	if to_spawn > 0:
		spawn_t -= delta
		if spawn_t <= 0.0:
			spawn_t = randf_range(1.0, 2.0) / (1.0 + tier * 0.12)
			to_spawn -= 1
			_spawn_zombie()
	_groan_t -= delta
	if _groan_t <= 0.0:
		_groan_t = randf_range(2.0, 4.5)
		var live := zombies.filter(func(z): return z.state == "walk")
		if not live.is_empty():
			var z: Dictionary = live[randi() % live.size()]
			GP.sfx("zombie_groan_%d" % (randi() % 3 + 1), z.body.global_position, -8.0, randf_range(0.85, 1.15))
	_fire(delta)

func _spawn_zombie() -> void:
	var at: Vector3 = spawn_points[randi() % spawn_points.size()]
	at += Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
	var body := CharacterBody3D.new()
	body.collision_layer = GP.LAYER_PEOPLE
	body.collision_mask = GP.LAYER_WORLD | GP.LAYER_PROPS | GP.LAYER_PLAYER | GP.LAYER_PEOPLE | GP.LAYER_TRAFFIC
	body.add_to_group("zombie")
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.6
	cs.shape = cap
	cs.position.y = 0.8
	body.add_child(cs)
	var cit := Citizen.make(-1, randf_range(0.92, 1.02), "", ["zombie_male", "zombie_female"][randi() % 2])
	body.add_child(cit)
	add_child(body)
	body.global_position = at
	var to := home - at
	body.rotation.y = atan2(-to.x, -to.z)
	cit.position.y = -1.7
	var tw := cit.create_tween()
	tw.tween_interval(0.35)
	tw.tween_property(cit, "position:y", 0.0, 1.0).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_ground_burst(at)
	GP.sfx("zombie_rise", at, -6.0, randf_range(0.9, 1.1))
	var hp_max := 2.0 + tier * 0.5
	zombies.append({"body": body, "cit": cit, "hp": hp_max, "state": "rise", "t": 1.1,
		"speed": randf_range(1.05, 1.35) + wave * 0.1 + tier * 0.05, "last": at, "stuck": 0.0, "side": 0.0, "knock_t": 0.8,
		"best": GP.flat_dist(at, home), "best_t": 0.0})
	er._announce(true)

# ------------------------------------------------------------------ zombies
func _physics_process(delta: float) -> void:
	if a.is_empty():
		return
	var w: PlayerWalker = er._walker()
	for z in zombies.duplicate():
		if not is_instance_valid(z.body):
			zombies.erase(z)          # tagged out and gone
			continue
		if z.state == "dead":
			continue                  # tumbling (a RigidBody3D now)
		var b: CharacterBody3D = z.body
		z.t = float(z.t) - delta
		match z.state:
			"rise":
				if z.t <= 0.0:
					z.state = "walk"
			"hit":
				b.velocity.x = move_toward(b.velocity.x, 0.0, 10.0 * delta)
				b.velocity.z = move_toward(b.velocity.z, 0.0, 10.0 * delta)
				b.velocity.y = -2.0
				b.move_and_slide()
				if z.t <= 0.0:
					z.state = "walk"
			"walk", "knock":
				if lost:
					continue
				_zombie_brain(z, w, delta)
			"dead":
				pass
	# darts
	for d in darts.duplicate():
		if not is_instance_valid(d.node):
			darts.erase(d)
			continue
		var n: Node3D = d.node
		n.global_position += d.vel * delta
		d.life = float(d.life) - delta
		var hit := false
		for z in zombies:
			if z.state == "dead" or z.state == "rise" or d.hits.has(z.body):
				continue
			var c: Vector3 = (z.body as Node3D).global_position + Vector3.UP * 1.0
			if n.global_position.distance_to(c) < 0.6 + (0.3 if float(gun.splash) > 0.0 else 0.0):
				if float(gun.splash) > 0.0:
					_burst(n.global_position)
				else:
					_damage(z, float(gun.dmg), d.vel)
				d.hits.append(z.body)
				hit = true
				if not gun.pierce:
					break
		if (hit and not gun.pierce) or d.life <= 0.0:
			if d.life <= 0.0 and float(gun.splash) > 0.0 and not hit:
				_burst(n.global_position)
			darts.erase(d)
			n.queue_free()

func _zombie_brain(z: Dictionary, w: PlayerWalker, delta: float) -> void:
	var b: CharacterBody3D = z.body
	var pos := b.global_position
	var target := home
	var near_player := w != null and GP.flat_dist(w.global_position, pos) < 2.6
	if near_player:
		target = w.global_position
	var to := Vector3(target.x - pos.x, 0, target.z - pos.z)
	var dist := to.length()
	var reach := SHOVE_REACH if near_player else DOOR_REACH
	z.knock_t = float(z.knock_t) - delta
	if dist <= reach:
		z.state = "knock"
		b.velocity = Vector3(0, -2.0, 0)
		b.move_and_slide()
		b.rotation.y = lerp_angle(b.rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-8.0 * delta))
		if z.knock_t <= 0.0:
			z.knock_t = 1.4
			(z.cit as Citizen).play_once("Punch", 1.3)
			get_tree().create_timer(0.35).timeout.connect(func() -> void: _land_knock(z, near_player))
		return
	z.state = "walk"
	# hopelessly stuck behind something: burrow down and pop up again on a clear path
	var dh := GP.flat_dist(pos, home)
	if dh < float(z.best) - 0.5:
		z.best = dh
		z.best_t = 0.0
	else:
		z.best_t = float(z.best_t) + delta
	if float(z.best_t) > 6.0 and not near_player:
		_reroute(z)
		return
	var dir := to / maxf(dist, 0.001)
	# unstick: if we haven't moved for a while, side-step around whatever is in the way
	z.stuck = float(z.stuck) + delta
	if z.stuck > 1.2:
		var moved := GP.flat_dist(pos, z.last)
		z.last = pos
		z.stuck = 0.0
		if moved < 0.4:
			z.side = (1.0 if randf() < 0.5 else -1.0) * 1.0
	if absf(float(z.side)) > 0.0:
		dir = (dir + Vector3(-dir.z, 0, dir.x) * float(z.side) * 1.5).normalized()
		z.side = move_toward(float(z.side), 0.0, delta * 0.8)
	var v := dir * float(z.speed)
	b.velocity = Vector3(v.x, -4.0 if not b.is_on_floor() else -0.5, v.z)
	b.move_and_slide()
	b.rotation.y = lerp_angle(b.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-6.0 * delta))

func _reroute(z: Dictionary) -> void:
	var b: CharacterBody3D = z.body
	var cit: Citizen = z.cit
	z.state = "rise"
	z.t = 2.4
	z.best_t = 0.0
	VehicleFX.poof(self, b.global_position + Vector3.UP * 0.2, Color(0.55, 0.42, 0.3, 0.85), 0.7, 10)
	var pts := spawn_points.duplicate()
	pts.sort_custom(func(p, q): return GP.flat_dist(p, home) < GP.flat_dist(q, home))
	var at: Vector3 = pts[randi() % mini(3, pts.size())]
	var tw := cit.create_tween()
	tw.tween_property(cit, "position:y", -1.8, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(b):
			return
		b.global_position = at
		z.best = GP.flat_dist(at, home)
		z.last = at
		VehicleFX.poof(self, at + Vector3.UP * 0.2, Color(0.55, 0.42, 0.3, 0.85), 0.8, 12)
		GP.sfx("zombie_rise", at, -8.0))
	tw.tween_property(cit, "position:y", 0.0, 1.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _land_knock(z: Dictionary, at_player: bool) -> void:
	if a.is_empty() or z.state != "knock" or lost or won:
		return
	var w: PlayerWalker = er._walker()
	if at_player and w and GP.flat_dist(w.global_position, z.body.global_position) < SHOVE_REACH + 0.5:
		var push := Vector3(w.global_position.x - z.body.global_position.x, 0, w.global_position.z - z.body.global_position.z)
		w.shove = push.normalized() * 7.0
		Events.player_bumped.emit(0.8)
		GP.haptic(70, 0.8)
		GP.sfx("body_hit_02", w.global_position, -6.0, 1.3)
		return
	if GP.flat_dist(home, z.body.global_position) > DOOR_REACH + 0.6:
		return
	hp = maxf(0.0, hp - KNOCK_DAMAGE)
	VehicleFX.poof(self, home + Vector3.UP * 1.0, Color(1.0, 0.85, 0.7, 0.8), 0.6, 8)
	GP.sfx("door_close_02", home, -4.0, randf_range(0.7, 0.9))
	_update_label()
	er._announce(true)
	if randf() < 0.3:
		er._say(["Eek!", "Not the door!", "Shoo! Shoo!", "Help!"][randi() % 4], 1.2)
	if hp <= 0.0:
		_lose()

func _damage(z: Dictionary, dmg: float, push: Vector3) -> void:
	if z.state == "dead":
		return
	z.hp = float(z.hp) - dmg
	var b: CharacterBody3D = z.body
	_goo(b.global_position + Vector3.UP * 1.1, Vector3(push.x, 0, push.z).normalized(), 1.0 if float(z.hp) > 0.0 else 1.8)
	GP.sfx("dart_hit", b.global_position, -6.0, randf_range(0.9, 1.2))
	if float(z.hp) <= 0.0:
		_tag_out(z, push)
		return
	z.state = "hit"
	z.t = 0.35
	var flat := Vector3(push.x, 0, push.z).normalized()
	b.velocity = flat * 2.5
	(z.cit as Citizen).play_once("RecieveHit", 1.6)

func _burst(at: Vector3) -> void:
	var col: Color = gun.col
	VehicleFX.poof(self, at, Color(col.r, col.g, col.b, 0.85), float(gun.splash) * 0.6, 20)
	VehicleFX.poof(self, at, Color(1, 1, 1, 0.8), float(gun.splash) * 0.4, 10)
	GP.sfx("dart_boom", at, -3.0, randf_range(0.9, 1.1))
	Events.player_bumped.emit(0.35)
	for z in zombies:
		if z.state == "dead" or z.state == "rise":
			continue
		var c: Vector3 = (z.body as Node3D).global_position + Vector3.UP * 0.9
		if c.distance_to(at) <= float(gun.splash):
			_damage(z, float(gun.dmg), c - at)

## Tagged out: the zombie goes limp and is thrown by the hit (a tumbling physics body playing the
## Death flop), lands, then fades out in a puff of smoke and sparkles.
func _tag_out(z: Dictionary, push := Vector3.ZERO) -> void:
	z.state = "dead"
	tagged += 1
	var b: CharacterBody3D = z.body
	var cit: Citizen = z.cit
	cit.play_once("Death", 1.6)
	var rb := RigidBody3D.new()
	rb.collision_layer = 0
	rb.collision_mask = GP.LAYER_WORLD | GP.LAYER_PROPS | GP.LAYER_PLAYER
	rb.mass = 40.0
	rb.physics_material_override = PhysicsMaterial.new()
	rb.physics_material_override.bounce = 0.25
	rb.physics_material_override.friction = 0.9
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.5
	cs.shape = cap
	cs.position.y = 0.8
	rb.add_child(cs)
	add_child(rb)
	rb.global_transform = b.global_transform
	var gx := cit.global_transform
	b.remove_child(cit)
	rb.add_child(cit)
	cit.global_transform = gx
	b.queue_free()
	z.body = rb
	var dir := Vector3(push.x, 0, push.z)
	dir = dir.normalized() if dir.length() > 0.01 else -rb.global_transform.basis.z
	rb.apply_central_impulse((dir * randf_range(3.5, 5.5) + Vector3.UP * randf_range(3.0, 4.5)) * rb.mass)
	rb.angular_velocity = Vector3.UP.cross(dir).normalized() * randf_range(4.0, 7.0) + Vector3(0, randf_range(-2, 2), 0)
	var tw := rb.create_tween()
	tw.tween_interval(1.7)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(rb):
			return
		var p := rb.global_position + Vector3.UP * 0.4
		VehicleFX.poof(self, p, Color(0.8, 0.95, 0.8, 0.95), 1.0, 18)
		VehicleFX.sparkle(self, p + Vector3.UP * 0.5, Color(1.0, 0.85, 0.4), 10)
		GP.sfx("zombie_poof", p, -4.0, randf_range(0.9, 1.15))
		rb.queue_free())
	er._announce(true)

# ------------------------------------------------------------------ effects
## Green goo: blobs fly off the hit and leave a splat on the ground that fades.
func _goo(at: Vector3, dir: Vector3, amount: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = int(14 * amount)
	p.lifetime = 0.7
	p.explosiveness = 0.95
	var sm := SphereMesh.new()
	sm.radius = 0.06
	sm.height = 0.12
	sm.radial_segments = 6
	sm.rings = 3
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.45, 0.95, 0.25)
	m.emission_enabled = true
	m.emission = Color(0.25, 0.7, 0.1)
	m.roughness = 0.2
	sm.material = m
	p.mesh = sm
	p.direction = dir + Vector3.UP * 0.5
	p.spread = 55.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0 * amount
	p.gravity = Vector3(0, -14, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)
	# the splat on the ground
	var sp := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = randf_range(0.35, 0.6) * amount
	cm.bottom_radius = cm.top_radius
	cm.height = 0.01
	cm.radial_segments = 10
	sp.mesh = cm
	var sm2 := StandardMaterial3D.new()
	sm2.albedo_color = Color(0.4, 0.85, 0.2, 0.85)
	sm2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm2.roughness = 0.15
	sp.material_override = sm2
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sp)
	sp.global_position = Vector3(at.x, home.y + 0.06, at.z) + dir * randf_range(0.6, 1.4)
	sp.scale = Vector3(1.0, 1.0, randf_range(0.6, 1.0))
	sp.rotation.y = randf() * TAU
	var tw := sp.create_tween()
	tw.tween_interval(3.5)
	tw.tween_property(sm2, "albedo_color:a", 0.0, 1.5)
	tw.tween_callback(sp.queue_free)

## A zombie bursting out of the ground: a dark crack, clods of earth, a puff of dust.
func _ground_burst(at: Vector3) -> void:
	var hole := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.75
	cm.bottom_radius = 0.75
	cm.height = 0.01
	cm.radial_segments = 9
	hole.mesh = cm
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.22, 0.16, 0.12, 0.95)
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hole.material_override = hm
	hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hole)
	hole.global_position = at + Vector3.UP * 0.06
	hole.scale = Vector3.ONE * 0.1
	var tw := hole.create_tween()
	tw.tween_property(hole, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(4.0)
	tw.tween_property(hm, "albedo_color:a", 0.0, 1.0)
	tw.tween_callback(hole.queue_free)
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 16
	p.lifetime = 0.9
	p.explosiveness = 0.9
	var bm := BoxMesh.new()
	bm.size = Vector3(0.14, 0.1, 0.12)
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.4, 0.3, 0.2)
	bm.material = dm
	p.mesh = bm
	p.direction = Vector3.UP
	p.spread = 40.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 6.0
	p.gravity = Vector3(0, -16, 0)
	p.angular_velocity_min = -400
	p.angular_velocity_max = 400
	add_child(p)
	p.global_position = at + Vector3.UP * 0.2
	get_tree().create_timer(0.3).timeout.connect(func() -> void:
		if is_instance_valid(p):
			p.emitting = true)
	get_tree().create_timer(1.8).timeout.connect(p.queue_free)
	VehicleFX.poof(self, at + Vector3.UP * 0.3, Color(0.55, 0.45, 0.35, 0.85), 1.0, 14)
	GP.sfx("zombie_rise", at, -4.0, randf_range(0.85, 1.1))

## A bright, colourful flash at the muzzle: a starburst in the blaster's colour plus confetti sparks.
func _muzzle_flash(at: Vector3, dir: Vector3) -> void:
	var col: Color = gun.col
	var flash := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.7, 0.7) * float(gun.size)
	flash.mesh = qm
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fm.albedo_texture = _star_tex()
	fm.albedo_color = col.lightened(0.3)
	flash.material_override = fm
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flash)
	flash.global_position = at + dir * 0.15
	flash.rotation.z = randf() * TAU
	var tw := flash.create_tween()
	tw.tween_property(flash, "scale", Vector3.ONE * 1.6, 0.08)
	tw.parallel().tween_property(fm, "albedo_color:a", 0.0, 0.1)
	tw.tween_callback(flash.queue_free)
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 10
	p.lifetime = 0.35
	p.explosiveness = 1.0
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.05, 0.05)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.vertex_color_use_as_albedo = true
	bm.material = pm
	p.mesh = bm
	p.direction = dir
	p.spread = 30.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0, -4, 0)
	var g := Gradient.new()
	g.set_color(0, Color("#ffe66d"))
	g.add_point(0.33, col)
	g.add_point(0.66, Color("#ff6f9c"))
	g.set_color(g.get_point_count() - 1, Color("#7dd3fc"))
	p.color_initial_ramp = g
	add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(0.6).timeout.connect(p.queue_free)
	var light := OmniLight3D.new()
	light.light_color = col.lightened(0.2)
	light.light_energy = 3.0
	light.omni_range = 3.5
	add_child(light)
	light.global_position = at
	get_tree().create_timer(0.06).timeout.connect(light.queue_free)

static var _star: Texture2D
static func _star_tex() -> Texture2D:
	if _star:
		return _star
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var v := Vector2(x - n / 2.0 + 0.5, y - n / 2.0 + 0.5) / (n / 2.0)
			var r := v.length()
			var a := atan2(v.y, v.x)
			var spikes := 0.35 + 0.65 * pow(absf(cos(a * 3.0)), 6.0)       # six-point star
			var k := clampf(1.0 - r / spikes, 0.0, 1.0)
			k = k * k + clampf(1.0 - r * 2.2, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(k, 0.0, 1.0)))
	_star = ImageTexture.create_from_image(img)
	return _star

# ------------------------------------------------------------------ the borrowed blaster
func _fire(delta: float) -> void:
	var w: PlayerWalker = er._walker()
	if w == null:
		return
	fire_t = maxf(0.0, fire_t - delta)
	var best: Dictionary = {}
	var bd := float(gun.range)
	for z in zombies:
		if z.state == "dead" or z.state == "rise":
			continue
		var d := GP.flat_dist(z.body.global_position, w.global_position)
		if d < bd:
			bd = d
			best = z
	# the camera leans a little towards the nearest zombie so the fight isn't under the banner
	var lead := Vector3.ZERO
	var nd := 24.0
	for z in zombies:
		if z.state == "walk" or z.state == "knock" or z.state == "hit" or z.state == "rise":
			var dv: Vector3 = (z.body as Node3D).global_position - w.global_position
			dv.y = 0.0
			if dv.length() < nd:
				nd = dv.length()
				lead = dv.limit_length(6.0) * 1.1
	w.cam_lead = w.cam_lead.lerp(lead, 1.0 - exp(-2.0 * delta))
	if best.is_empty():
		w.face_target = null
		return
	var target: Vector3 = (best.body as Node3D).global_position
	w.face_target = target
	var to := Vector3(target.x - w.global_position.x, 0, target.z - w.global_position.z).normalized()
	if fire_t > 0.0 or w.forward().dot(to) < 0.9:
		return
	fire_t = 1.0 / float(gun.rate)
	var muzzle := w.muzzle()
	var aim := target + Vector3.UP * 1.0
	# lead a walking target a little
	var flight := muzzle.distance_to(aim) / float(gun.speed)
	aim += Vector3(-sin(best.body.rotation.y), 0, -cos(best.body.rotation.y)) * float(best.speed) * flight * 0.8
	var base_dir := (aim - muzzle).normalized()
	var n: int = int(gun.pellets)
	for i in n:
		var off := (i - (n - 1) * 0.5) * float(gun.spread) + randf_range(-0.5, 0.5) * float(gun.spread) * 0.4
		var dir := base_dir.rotated(Vector3.UP, off)
		var node := Gear.dart(gun.col, float(gun.size))
		add_child(node)
		node.global_position = muzzle
		node.look_at(muzzle + dir, Vector3.UP)
		darts.append({"node": node, "vel": dir * float(gun.speed), "life": float(gun.range) * 1.25 / float(gun.speed), "hits": []})
	GP.sfx("dart_boom" if float(gun.splash) > 0.0 else "dart_pew", muzzle, -6.0 if n == 1 else -3.0, randf_range(0.95, 1.12))
	_muzzle_flash(muzzle, base_dir)
	if w.avatar and w.velocity.length() < 0.4:
		w.avatar.play_once("Shoot_OneHanded", 2.4, 0.25)


# ------------------------------------------------------------------ the end
func _win() -> void:
	won = true
	_mood(false)
	a.count = waves.size()
	# keep the tip honest: par is "time", so a well-defended home beats it and a battered one doesn't
	a.par = 1e9 if hp >= 75.0 else -1.0
	er._complete()

func _lose() -> void:
	lost = true
	_mood(false)
	for z in zombies:
		if z.state != "dead" and is_instance_valid(z.cit):
			(z.cit as Citizen).cheer()
	er._say("They got in! They're eating my cookies!", 3.0)
	GP.sfx("zombie_groan_2", home, 0.0, 0.8)
	get_tree().create_timer(2.5).timeout.connect(func() -> void:
		if a.is_empty():
			return
		var t: Dictionary = a.tpl
		Events.dialog.emit(t.giver, "Oh dear, they knocked the door right in. Thanks for trying! Come back in a minute and we'll have another go.", ["OK"], func(_i): pass)
		er._end(false))
