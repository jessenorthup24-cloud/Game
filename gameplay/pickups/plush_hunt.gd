class_name PlushHunt
extends Node3D
## 50 lost Squishies (squishy plush toys) hidden around town (data/plushies.json, models in assets/plush/plush.glb):
## tucked behind houses and shops, in back yards, under trees, round the edges of the docks and
## hangars. Ten per district, only in districts you've opened. Nothing marks them on the map; a soft
## squeak gives away one that's nearby, and they glint now and then. Walk up to one (or roll up slowly
## in a vehicle) to take it home: coins, and a celebration every tenth. The Album's Plushies page
## shows who you've found.
##
## Hiding places are worked out from the town layout with a fixed seed, so a plush is always in the
## same place for everyone and across sessions.

const GLB := "res://assets/plush/plush.glb"
const SCALE := 2.6                # the pack is ~40 cm; these read at about a metre from the follow camera
const FOOT_RADIUS := 1.6
const DRIVE_RADIUS := 3.2
const SQUEAK_RANGE := 15.0
const MIN_APART := 22.0

var player: Node3D
var _scene: PackedScene
var _meshes := {}                 # id -> Mesh
var _spots := {}                  # id -> Vector3
var _nodes := {}                  # id -> Node3D
var _t := 0.0
var _squeak_t := 3.0

func setup(p: Node3D) -> void:
	player = p
	_scene = load(GLB)
	if _scene:
		var inst: Node = _scene.instantiate()
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			_meshes[str(mi.name)] = (mi as MeshInstance3D).mesh
		inst.free()
	_plan()
	_spawn_all()
	Events.district_unlocked.connect(func(_d): _spawn_all())

# ------------------------------------------------------------------ hiding places
func _plan() -> void:
	var town: Node = GP.town()
	if town == null:
		return
	var by_district := {}
	for row in Game.table("plushies"):
		if not by_district.has(row.district):
			by_district[row.district] = []
		by_district[row.district].append(str(row.id))
	var taken: Array = []
	for s in GP.spots("sticker"):
		taken.append(s.pos)
	for d in by_district:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("plush-" + str(d))
		var cands := _candidates(town, str(d), rng)
		var ids: Array = by_district[d]
		var placed := []
		for c in cands:
			if placed.size() >= ids.size():
				break
			var ok := true
			for o in placed + taken:
				if GP.flat_dist(o, c) < (MIN_APART if placed.has(o) else 8.0):
					ok = false
					break
			if ok:
				placed.append(c)
		# a crowded district: relax the spacing for the rest
		for c in cands:
			if placed.size() >= ids.size():
				break
			if not placed.has(c):
				var near := false
				for o in placed:
					if GP.flat_dist(o, c) < 9.0:
						near = true
				if not near:
					placed.append(c)
		for i in mini(ids.size(), placed.size()):
			_spots[ids[i]] = placed[i]

## Behind and beside buildings and under trees: off the road, on open ground, inside the district.
func _candidates(town: Node, district: String, rng: RandomNumberGenerator) -> Array:
	var raw := []
	for l in town.lots:
		if str(l.district) != district:
			continue
		var p := Vector3(l.pos.x, 0, l.pos.y)
		var yaw: float = l.yaw
		var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
		var right := Vector3(-fwd.z, 0, fwd.x)
		var sz: Vector2 = l.size
		raw.append(p - fwd * (sz.y * 0.5 + 1.4) + right * rng.randf_range(-sz.x * 0.35, sz.x * 0.35))   # back yard
		raw.append(p + right * (sz.x * 0.5 + 1.3) * (1.0 if rng.randf() < 0.5 else -1.0) - fwd * rng.randf_range(0.0, sz.y * 0.3))   # side passage
	if town.decor:
		for tc in town.decor.tree_cols:
			var c: Vector2 = tc[0]
			if float(tc[1]) < 4.0:
				var a := rng.randf() * TAU
				raw.append(Vector3(c.x, 0, c.y) + Vector3(cos(a), 0, sin(a)) * (float(tc[1]) + 0.9))
	# shuffle deterministically, then keep the ones that are actually reachable and hidden-ish
	for i in range(raw.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = raw[i]
		raw[i] = raw[j]
		raw[j] = tmp
	var out := []
	for q in raw:
		var v: Vector3 = q
		if town.get_district_at(v) != district:
			continue
		if town.roads.distance_to_road(Vector2(v.x, v.z)) < 2.5:
			continue
		if not _clear(v):
			continue
		out.append(v)
	return out

func _clear(p: Vector3) -> bool:
	var space := get_viewport().world_3d.direct_space_state if get_viewport() else null
	if space == null:
		return true
	var q := PhysicsShapeQueryParameters3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.8
	q.shape = sh
	q.collision_mask = GP.LAYER_WORLD
	q.transform = Transform3D(Basis(), p + Vector3.UP * 0.9)
	return space.intersect_shape(q, 1).is_empty()

# ------------------------------------------------------------------ the toys
func _spawn_all() -> void:
	var unlocked := GP.unlocked_districts()
	for row in Game.table("plushies"):
		var id := str(row.id)
		if _nodes.has(id) or Game.plushies.has(id) or not _spots.has(id):
			continue
		if not unlocked.has(str(row.district)) and not GP.debug_all_districts:
			continue
		var n := _make(id)
		if n == null:
			continue
		add_child(n)
		n.global_position = _spots[id]
		_nodes[id] = n

func _make(id: String) -> Node3D:
	var mesh: Mesh = _meshes.get(id)
	if mesh == null:
		return null
	var root := Node3D.new()
	root.name = "Plush_" + id
	var mi := MeshInstance3D.new()
	mi.name = "Toy"
	mi.mesh = mesh
	mi.scale = Vector3.ONE * SCALE
	var h := float(hash(id) % 1000) / 1000.0
	mi.rotation = Vector3(0, h * TAU, (h - 0.5) * 0.3)        # plonked down, a little askew
	mi.visibility_range_end = 120.0
	root.add_child(mi)
	root.set_meta("t", h * 10.0)
	return root

func _process(delta: float) -> void:
	_t += delta
	var me := GP.actor_pos(player) if player else Vector3.ZERO
	var nearest := ""
	var nd := INF
	for id in _nodes:
		var n: Node3D = _nodes[id]
		var toy := n.get_node("Toy") as Node3D
		var t: float = float(n.get_meta("t")) + delta
		n.set_meta("t", t)
		toy.position.y = absf(sin(t * 1.3)) * 0.04          # a soft little bob
		var d := GP.flat_dist(n.global_position, me)
		if d < nd:
			nd = d
			nearest = id
		if fmod(t, 7.0) < delta and d < 60.0:
			VehicleFX.sparkle(self, n.global_position + Vector3.UP * 1.0, Color(1.0, 0.9, 0.6), 6)
	# hide and seek: a squeak from the nearest one when you're close
	_squeak_t -= delta
	if nearest != "" and nd < SQUEAK_RANGE and _squeak_t <= 0.0:
		_squeak_t = randf_range(4.0, 7.0)
		GP.sfx("plush_squeak", _nodes[nearest].global_position, -6.0, randf_range(0.9, 1.15))
	if nearest == "":
		return
	var on_foot := GP.on_foot
	var slow := on_foot or (player is PlayerVehicle and (player as PlayerVehicle).kmh < 25.0)
	if slow and nd < (FOOT_RADIUS if on_foot else DRIVE_RADIUS):
		_collect(nearest)

func _collect(id: String) -> void:
	var n: Node3D = _nodes[id]
	_nodes.erase(id)
	var row := Game.find_row("plushies", id)
	GP.sfx("plush_squeak", n.global_position, 0.0, 1.1)
	UIKit.play("sticker")
	GP.haptic(40, 0.6)
	VehicleFX.sparkle(self, n.global_position + Vector3.UP * 1.0, Color(1.0, 0.75, 0.85), 24)
	var toy := n.get_node("Toy") as Node3D
	var tw := n.create_tween()
	tw.tween_property(toy, "position:y", 1.8, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(toy, "rotation:y", toy.rotation.y + TAU, 0.7)
	tw.tween_property(toy, "scale", Vector3.ONE * 0.05, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(n.queue_free)
	Game.find_plush(id)
	var total := Game.table("plushies").size()
	Events.toast.emit("Found %s! %d of %d Squishies" % [str(row.get("name", "a Squishy")), Game.plushies.size(), total], "heart")

## Tests / debug: where they hide.
func spot_of(id: String) -> Variant:
	return _spots.get(id)

func remaining() -> Array:
	return _nodes.keys()
