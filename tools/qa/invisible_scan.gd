extends Node
## QA: find "invisible walls": solid world colliders (things a car bumps into) with no visible mesh there.
##   godot --headless --path . res://tools/qa/InvisibleScan.tscn       (RESTORED=1: after every restoration)
## Samples a grid over the whole map at bumper height; a point inside a collider is "invisible" when no
## visible mesh's bounding box (grown by 0.4 m) covers it. Reports one line per collider, largest first.


var f := 0
var main: Node

func _ready() -> void:
	Game.persist = false
	Game.seen_howto = true
	Game.tutorial_step = 99
	if OS.get_environment("RESTORED") == "":
		Game.restorations = []
	main = load("res://game/Main.tscn").instantiate()
	add_child(main)
	main.traffic.enabled = false

func _physics_process(_d: float) -> void:
	f += 1
	if f == 30 and OS.get_environment("RESTORED") != "":
		for r in Game.table("restorations"):
			Game.complete_restoration(r.id)
	if f == 120:
		main.traffic.clear_all()
	if f == 140:
		_scan()
		get_tree().quit()

func _scan() -> void:
	# visible mesh boxes, bucketed on a 16 m grid for speed
	var buckets := {}
	for mi in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or not m.is_visible_in_tree():
			continue
		_add_box(buckets, m.global_transform * m.mesh.get_aabb())
	for mm in get_tree().root.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := mm as MultiMeshInstance3D
		if mmi.multimesh == null or mmi.multimesh.mesh == null or not mmi.is_visible_in_tree():
			continue
		var base: AABB = mmi.multimesh.mesh.get_aabb()
		for i in mmi.multimesh.instance_count:
			_add_box(buckets, mmi.global_transform * mmi.multimesh.get_instance_transform(i) * base)
	# walk every solid world collider and sample its volume at bumper height
	var rows := []
	for b in get_tree().root.find_children("*", "StaticBody3D", true, false):
		var body := b as StaticBody3D
		if (body.collision_layer & GP.LAYER_WORLD) == 0 or not body.is_inside_tree():
			continue
		for cs in body.get_children():
			if not (cs is CollisionShape3D) or cs.disabled or cs.shape == null:
				continue
			var shape: Shape3D = cs.shape
			var local := shape.get_debug_mesh().get_aabb()
			var xf: Transform3D = cs.global_transform
			var total := 0
			var bare := 0
			var at := Vector3.ZERO
			var ix := local.position.x + 0.5
			while ix < local.end.x:
				var iz := local.position.z + 0.5
				while iz < local.end.z:
					for iy in [local.position.y + 0.1, local.get_center().y, local.end.y - 0.1]:
						var w := xf * Vector3(ix, iy, iz)
						if w.y < 0.25 or w.y > 2.2:
							continue
						total += 1
						if not _covered(buckets, w):
							bare += 1
							at = w
					iz += 1.0
				ix += 1.0
			if total > 0 and bare >= 3 and float(bare) / total > 0.3:
				rows.append({"n": bare, "frac": float(bare) / total, "at": at, "node": body, "shape": shape})
	rows.sort_custom(func(a, b): return a.n > b.n)
	print("[inv] %d colliders are partly invisible" % rows.size())
	for r in rows.slice(0, 70):
		var c: Node = r.node
		var desc: String = r.shape.get_class()
		if r.shape is BoxShape3D: desc += " %s" % (r.shape as BoxShape3D).size.snapped(Vector3(0.1, 0.1, 0.1))
		print("[inv] %4d pts (%3d%%) at %s  %s  <- %s" % [r.n, int(r.frac * 100), Vector3(r.at).snapped(Vector3(0.5, 0.5, 0.5)), desc, str(c.get_path()).replace("/root/InvisibleScan/Main/", "").right(70)])

func _add_box(buckets: Dictionary, b: AABB) -> void:
	b = b.grow(0.4)
	var x0 := int(floor(b.position.x / 16.0))
	var x1 := int(floor(b.end.x / 16.0))
	var z0 := int(floor(b.position.z / 16.0))
	var z1 := int(floor(b.end.z / 16.0))
	if (x1 - x0) * (z1 - z0) > 400:
		return     # ground planes / sky: not evidence of a visible obstacle
	for i in range(x0, x1 + 1):
		for j in range(z0, z1 + 1):
			var k := Vector2i(i, j)
			if not buckets.has(k):
				buckets[k] = []
			buckets[k].append(b)

func _covered(buckets: Dictionary, p: Vector3) -> bool:
	var k := Vector2i(int(floor(p.x / 16.0)), int(floor(p.z / 16.0)))
	for b in buckets.get(k, []):
		if (b as AABB).has_point(p):
			return true
	return false
