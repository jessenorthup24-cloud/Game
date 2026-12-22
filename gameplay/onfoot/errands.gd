extends Node
## On-foot errands and chatting.
## Errand givers (a "!" over their head) stand outside shops, farms, docks, yards and hangars in open
## districts. Walk up, talk, and help: carry their boxes / crates / hay / suitcases to a door or a
## truck. Items are picked up by walking into them and put down by walking into the drop zone.
## Regular townsfolk can be chatted with ("Say hi"). Data: data/errands.json, data/chatter.json.

const MAX_GIVERS := 4
const TALK_RANGE := 2.8
const CHAT_RANGE := 2.4
const PICK_RANGE := 1.3
const DROP_RANGE := 2.3
const COOLDOWN := 240.0
const GIVE_UP_RANGE := 160.0

var main: Node
var givers := {}                 # errand id -> {tpl, spot, npc, bubble, pos}
var cooldown := {}               # errand id -> seconds left
var active := {}                 # running errand: {tpl, giver, items:[Node3D], target:Vector3, done, count, props:[...]}
var _interact := ["", ""]        # [kind, label]
var _talk_target: Variant = null
var _refill_t := 2.0
var _t := 0.0

func setup(m: Node) -> void:
	main = m
	Events.request_walker_interact.connect(_on_interact)
	Events.district_unlocked.connect(func(_d): _refill_t = 0.5)

# ------------------------------------------------------------------ givers
func _refill() -> void:
	if givers.size() >= MAX_GIVERS or main.town == null or not main.town.has_method("get_spots"):
		return
	var pool := []
	for t in Game.table("errands"):
		var id: String = t.id
		if givers.has(id) or cooldown.get(id, 0.0) > 0.0 or (not active.is_empty() and active.tpl.id == id):
			continue
		if not Game.is_district_unlocked(t.district) and not GP.debug_all_districts:
			continue
		pool.append(t)
	pool.shuffle()
	for t in pool:
		if givers.size() >= MAX_GIVERS:
			break
		var spots: Array = main.town.get_spots(t.spot, t.district)
		if spots.is_empty():
			spots = main.town.get_spots(t.spot)
		if spots.is_empty():
			continue
		var sp: Dictionary = spots[randi() % spots.size()]
		if _spot_taken(sp.pos):
			continue
		_spawn_giver(t, sp)

func _spot_taken(p: Vector3) -> bool:
	for g in givers.values():
		if (g.pos as Vector3).distance_to(p) < 12.0:
			return true
	return not active.is_empty() and (active.giver_pos as Vector3).distance_to(p) < 12.0

func _spawn_giver(t: Dictionary, sp: Dictionary) -> void:
	var npc := Citizen.make(-1, 1.0, "", str(t.get("stem", "")))
	add_child(npc)
	var pos: Vector3 = sp.pos
	npc.global_position = pos
	npc.rotation.y = float(sp.get("yaw", 0.0))
	var bubble := Label3D.new()
	bubble.text = "!"
	bubble.font_size = 160
	bubble.outline_size = 36
	bubble.modulate = Color("#ffc145")
	bubble.outline_modulate = Color("#2d3142")
	bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bubble.no_depth_test = true
	bubble.pixel_size = 0.006
	add_child(bubble)
	bubble.global_position = pos + Vector3.UP * 2.6
	givers[t.id] = {"tpl": t, "spot": sp, "npc": npc, "bubble": bubble, "pos": pos}

func _remove_giver(id: String, fade := true) -> void:
	if not givers.has(id):
		return
	var g: Dictionary = givers[id]
	givers.erase(id)
	if is_instance_valid(g.bubble):
		g.bubble.queue_free()
	if is_instance_valid(g.npc):
		if fade:
			var tw: Tween = g.npc.create_tween()
			tw.tween_interval(3.0)
			tw.tween_property(g.npc, "scale", Vector3.ONE * 0.01, 0.4)
			tw.tween_callback(g.npc.queue_free)
		else:
			g.npc.queue_free()

# ------------------------------------------------------------------ frame
func _process(delta: float) -> void:
	_t += delta
	for id in cooldown.keys():
		cooldown[id] -= delta
		if cooldown[id] <= 0.0:
			cooldown.erase(id)
	_refill_t -= delta
	if _refill_t <= 0.0:
		_refill_t = 6.0
		_refill()
	for g in givers.values():
		if is_instance_valid(g.bubble):
			g.bubble.global_position = (g.pos as Vector3) + Vector3.UP * (2.6 + sin(_t * 3.0) * 0.12)
	if not active.is_empty():
		_tick_errand()
	_update_interact()

func _walker() -> PlayerWalker:
	return main.walker if main and main.walker and is_instance_valid(main.walker) else null

func _update_interact() -> void:
	var w := _walker()
	var kind := ""
	var label := ""
	_talk_target = null
	if w and not w.carrying:
		var best := TALK_RANGE
		for id in givers:
			var d: float = GP.flat_dist(givers[id].pos, w.global_position)
			if d < best:
				best = d
				kind = "talk"
				label = "Talk to %s" % givers[id].tpl.giver.get_slice(" ", 0)
				_talk_target = id
		if kind == "" and main.peds:
			var bd := CHAT_RANGE
			for b in main.peds.beans:
				if is_instance_valid(b.node) and GP.flat_dist(b.node.global_position, w.global_position) < bd:
					bd = GP.flat_dist(b.node.global_position, w.global_position)
					kind = "chat"
					label = "Say hi"
					_talk_target = b
	if kind != _interact[0] or label != _interact[1]:
		_interact = [kind, label]
		Events.walker_interact_changed.emit(kind, label)

# ------------------------------------------------------------------ talking
func _on_interact() -> void:
	var w := _walker()
	if w == null:
		return
	match _interact[0]:
		"talk":
			if _talk_target is String and givers.has(_talk_target):
				_talk(_talk_target)
		"chat":
			if _talk_target is Dictionary:
				_chat(_talk_target)

func _face(n: Node3D, at: Vector3) -> void:
	var to := at - n.global_position
	n.rotation.y = atan2(-to.x, -to.z)

func _talk(id: String) -> void:
	var g: Dictionary = givers[id]
	var t: Dictionary = g.tpl
	_face(g.npc, _walker().global_position)
	if not active.is_empty():
		Events.dialog.emit(t.giver, "Looks like your hands are full with another errand. Come back after!", ["OK"], func(_i): pass)
		return
	if main.jobs and not main.jobs.active.is_empty():
		Events.dialog.emit(t.giver, "Finish your %s first, then come and see me!" % str(main.jobs.active.get("title", "job")), ["OK"], func(_i): pass)
		return
	var reward := "  (+%d coins, +%d XP)" % [_coins(t), _xp(t)]
	Events.dialog.emit(t.giver, str(t.ask) + reward, ["Sure, I'll help!", "Maybe later"], func(i: int) -> void:
		if i == 0 and givers.has(id):
			_start(id))

func _chat(b: Dictionary) -> void:
	var n: Node3D = b.node
	_face(n, _walker().global_position)
	b.wait = maxf(float(b.get("wait", 0.0)), 3.5)
	if n.has_method("cheer"):
		n.cheer()
	var lines: Array = (Game.data.get("chatter", {}) as Dictionary).get(GP.district_at(n.global_position), [])
	if lines.is_empty():
		lines = ["Hello there!"]
	Events.dialog.emit("Neighbor", str(lines[randi() % lines.size()]), ["Bye!"], func(_i): pass)
	Game.add_stat("chats")

func _coins(t: Dictionary) -> int:
	return int(round(float(t.get("coins", 60)) * (1.0 + 0.04 * (Game.level - 1)) / 5.0) * 5)

func _xp(t: Dictionary) -> int:
	return int(t.get("xp", 25))

# ------------------------------------------------------------------ an errand
func _start(id: String) -> void:
	var g: Dictionary = givers[id]
	var t: Dictionary = g.tpl
	var sp: Dictionary = g.spot
	_remove_giver(id, false)
	# the giver stays put (no "!") while you help
	var npc := Citizen.make(-1, 1.0, "", str(t.get("stem", "")))
	add_child(npc)
	npc.global_position = g.pos
	_face(npc, _walker().global_position)
	var road := GP.nearest_road(g.pos)
	var along := Vector3(road.z - g.pos.z, 0, g.pos.x - road.x).normalized()     # parallel to the road
	if along.length() < 0.1:
		along = Vector3.RIGHT
	var props := [npc]
	var target: Vector3
	if t.target == "door" and sp.has("building"):
		var b: Vector3 = sp.building
		var into := Vector3(b.x - g.pos.x, 0, b.z - g.pos.z).normalized()
		target = g.pos + into * 2.2 - along * 3.0
		props.append(_door_mat(target))
	else:
		# a parked truck / van / cart at the kerb; drop zone at its back
		var truck := _parked_truck(road, along, t.target == "cart")
		props.append(truck)
		var half: float = truck.get_meta("half_len", 2.5)
		target = truck.global_position + along * (half + 1.6)
		target.y = g.pos.y
	var ring := _ring()
	add_child(ring)
	ring.global_position = target + Vector3.UP * 0.05
	props.append(ring)
	var items := []
	for i in int(t.get("count", 4)):
		var it := _make_item(str(t.get("item", "box")))
		add_child(it)
		var jitter := Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6))
		it.global_position = g.pos + along * (3.5 + (i % 3) * 0.9) + jitter
		it.global_position.y = g.pos.y
		it.rotation.y = randf() * TAU
		items.append(it)
	active = {"tpl": t, "giver": npc, "giver_pos": g.pos, "items": items, "target": target, "count": 0,
		"total": items.size(), "props": props, "stack": 0}
	_announce()
	UIKit.play("confirm")

func _announce() -> void:
	var t: Dictionary = active.tpl
	var noun := _plural(str(t.item), int(active.total))
	var w := _walker()
	var holding := w != null and w.carrying != null
	Events.objective_changed.emit("%s: %d / %d %s %s" % [t.giver.get_slice(" ", 0), active.count, active.total, noun,
		"(walk into the ring to put it down)" if holding else "(walk into one to pick it up)"], "box")
	Events.nav_target_changed.emit(active.target if holding else _nearest_item())

func _plural(item: String, n: int) -> String:
	var names := {"box": "boxes", "parcel": "parcels", "sack": "sacks", "crate": "crates", "bucket": "buckets",
		"suitcase": "suitcases", "hay": "hay bales", "toolbox": "toolboxes"}
	return names.get(item, item + "s") if n != 1 else item

func _nearest_item() -> Variant:
	var w := _walker()
	var best: Variant = null
	var bd := INF
	for it in active.items:
		if is_instance_valid(it) and it.get_meta("loose", true):
			var d: float = GP.flat_dist(it.global_position, w.global_position) if w else 0.0
			if d < bd:
				bd = d
				best = it.global_position
	return best

func _tick_errand() -> void:
	var w := _walker()
	var me := GP.actor_pos(main.player)
	if GP.flat_dist(me, active.giver_pos) > GIVE_UP_RANGE:
		Events.toast.emit("%s will finish up another day." % active.tpl.giver.get_slice(" ", 0), "retry")
		_end(false)
		return
	if w == null:
		return
	if w.carrying == null:
		for it in active.items:
			if is_instance_valid(it) and it.get_meta("loose", true) and GP.flat_dist(it.global_position, w.global_position) < PICK_RANGE:
				it.set_meta("loose", false)
				w.hold(it)
				GP.sfx("pickup", w.global_position, -6.0)
				_announce()
				break
	elif GP.flat_dist(w.global_position, active.target) < DROP_RANGE:
		var it: Node3D = w.drop()
		if it.get_parent() == null:
			add_child(it)
		var k: int = active.stack
		it.global_position = active.target + Vector3((k % 2) * 0.55 - 0.27, 0.0 + floor(k / 4.0) * 0.5, (int(k / 2.0) % 2) * 0.55 - 0.27)
		it.set_meta("loose", false)
		it.set_meta("placed", true)
		active.stack += 1
		active.count += 1
		UIKit.play("tap")
		GP.haptic(20, 0.3)
		if active.count >= active.total:
			_complete()
		else:
			_announce()

## Put a carried errand item down where you stand (getting back in the car with it).
func drop_here() -> void:
	var w := _walker()
	if w == null or w.carrying == null:
		return
	var it: Node3D = w.drop()
	if it.get_parent() == null:
		add_child(it)
	it.global_position = Vector3(w.global_position.x, w.global_position.y, w.global_position.z)
	it.set_meta("loose", true)

func _complete() -> void:
	var t: Dictionary = active.tpl
	var c := _coins(t)
	var x := _xp(t)
	Game.add_coins(c)
	Game.add_xp(x)
	Game.add_stat("errands")
	var npc: Node3D = active.giver
	if is_instance_valid(npc):
		_face(npc, GP.actor_pos(main.player))
		if npc.has_method("cheer"):
			npc.cheer()
	Events.dialog.emit(t.giver, str(t.thanks) + "  (+%d coins, +%d XP)" % [c, x], ["You're welcome!"], func(_i): pass)
	Events.toast.emit("Errand done! +%d coins" % c, "coin")
	UIKit.play("confirm")
	_end(true)

func _end(done: bool) -> void:
	var t: Dictionary = active.tpl
	cooldown[t.id] = COOLDOWN if done else 60.0
	var w := _walker()
	if w and w.carrying:
		var it: Node3D = w.drop()
		it.queue_free()
	var junk: Array = active.props + active.items
	active = {}
	Events.objective_changed.emit("", "")
	Events.nav_target_changed.emit(null)
	for n in junk:
		if is_instance_valid(n):
			var tw: Tween = n.create_tween()
			tw.tween_interval(4.0)
			tw.tween_property(n, "scale", Vector3.ONE * 0.01, 0.4)
			tw.tween_callback(n.queue_free)

# ------------------------------------------------------------------ props
func _parked_truck(road: Vector3, along: Vector3, small: bool) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var pick := ""
	for m in VehicleDB.ready_traffic_models():
		var e := VehicleDB.model_entry(m)
		var z: float = e.size.z
		if (small and z < 4.6) or (not small and z >= 4.6):
			pick = m
			break
	var vm := VehicleModel.new()
	root.add_child(vm)
	vm.setup(pick)
	var side := Vector3(along.z, 0, -along.x)
	# kerb-side lane, pointing along the road
	root.global_position = road + side * 2.4
	root.rotation.y = atan2(-along.x, -along.z) + PI
	root.set_meta("half_len", vm.size.z * 0.5)
	var body := StaticBody3D.new()
	body.collision_layer = GP.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(vm.size.x * 0.9, vm.size.y, vm.size.z * 0.9)
	cs.shape = bx
	cs.position = Vector3(0, vm.size.y * 0.5, 0)
	body.add_child(cs)
	root.add_child(body)
	return root

func _door_mat(p: Vector3) -> Node3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.6, 1.0)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("#ff6f59")
	mi.material_override = m
	add_child(mi)
	mi.global_position = p + Vector3.UP * 0.03
	return mi

func _ring() -> Node3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = DROP_RANGE - 0.35
	tm.outer_radius = DROP_RANGE
	tm.rings = 32
	mi.mesh = tm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("#3aa6a0")
	m.emission_enabled = true
	m.emission = Color("#3aa6a0")
	m.emission_energy_multiplier = 0.6
	mi.material_override = m
	mi.scale = Vector3(1, 0.15, 1)
	return mi

static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	return m

## Simple carryable item meshes.
func _make_item(kind: String) -> Node3D:
	var root := Node3D.new()
	root.set_meta("loose", true)
	var mi := MeshInstance3D.new()
	root.add_child(mi)
	match kind:
		"sack", "bucket", "hay":
			var cm := CylinderMesh.new()
			match kind:
				"sack": cm.top_radius = 0.2; cm.bottom_radius = 0.26; cm.height = 0.55; mi.material_override = _mat(Color("#e9dcc2"))
				"bucket": cm.top_radius = 0.2; cm.bottom_radius = 0.16; cm.height = 0.34; mi.material_override = _mat(Color("#4d96ff"))
				"hay": cm.top_radius = 0.3; cm.bottom_radius = 0.3; cm.height = 0.6; mi.material_override = _mat(Color("#e8c15a")); mi.rotation.z = PI / 2
			mi.mesh = cm
			mi.position.y = cm.height * 0.5 if kind != "hay" else 0.3
		_:
			var bm := BoxMesh.new()
			match kind:
				"crate": bm.size = Vector3(0.55, 0.45, 0.45); mi.material_override = _mat(Color("#b07a45"))
				"parcel": bm.size = Vector3(0.45, 0.3, 0.35); mi.material_override = _mat(Color("#d8a96a"))
				"suitcase": bm.size = Vector3(0.6, 0.42, 0.22); mi.material_override = _mat([Color("#ff6f59"), Color("#6c63ff"), Color("#3aa6a0")][randi() % 3])
				"toolbox": bm.size = Vector3(0.55, 0.28, 0.25); mi.material_override = _mat(Color("#e63946"))
				_: bm.size = Vector3(0.5, 0.4, 0.4); mi.material_override = _mat(Color("#c99a5b"))
			mi.mesh = bm
			mi.position.y = bm.size.y * 0.5
	return root
