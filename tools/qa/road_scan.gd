extends Node
## QA: walk every road edge (centre + both lane edges) and list solid world colliders in the driving lane,
## before and after every restoration. Curbside ParkedCars and the pier Bounds rails are expected hits.
## Run: godot --headless --path . res://tools/qa/RoadScan.tscn
var f := 0
var main: Node
var phase := 0
func _ready() -> void:
	Game.persist = false
	GP.debug_all_districts = true
	Game.restorations = []
	main = load("res://game/Main.tscn").instantiate()
	add_child(main)
	main.traffic.enabled = false
	main.traffic.clear_all()
func _physics_process(_d: float) -> void:
	f += 1
	if f == 40:
		_scan("BEFORE restorations")
		for r in Game.table("restorations"):
			Game.complete_restoration(r.id)
	if f == 140:
		_scan("AFTER all restorations")
		get_tree().quit()
func _scan(label: String) -> void:
	var space := get_viewport().world_3d.direct_space_state
	var found := {}
	for e in TownLayout.EDGES:
		var a: Vector2 = TownLayout.NODES[e[0]]; var b: Vector2 = TownLayout.NODES[e[1]]
		var n := int(a.distance_to(b) / 2.0)
		var side := (b - a).normalized().orthogonal()
		var half: float = TownLayout.ROAD_WIDTH[e[2]] * 0.5 - 1.1
		var samples := []
		for i in range(1, n):
			for o in [0.0, half, -half]:
				samples.append(a.lerp(b, float(i) / n) + side * o)
		for p in samples:
			var q := PhysicsShapeQueryParameters3D.new()
			var sh := SphereShape3D.new(); sh.radius = 1.0
			q.shape = sh
			q.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, 1.2, p.y))
			q.collision_mask = GP.LAYER_WORLD
			for h in space.intersect_shape(q, 4):
				var c: Node = h.collider
				var key := "%s/%s/%s" % [c.get_parent().get_parent().name if c.get_parent().get_parent() else "", c.get_parent().name, c.name]
				if not found.has(key):
					var info := ""
					for ch in c.get_children():
						if ch is CollisionShape3D and ch.shape:
							var sh2 = ch.shape
							info += "%s %s rotY=%.2f " % [sh2.get_class(), (sh2.size if sh2 is BoxShape3D else Vector3(sh2.radius if "radius" in sh2 else 0, sh2.height if "height" in sh2 else 0, 0)), c.global_rotation.y]
					var near := ""
					for sib in c.get_parent().get_children():
						if sib is Node3D and sib != c and (sib as Node3D).global_position.distance_to(c.global_position) < 3.0 and not (sib is StaticBody3D):
							near += sib.name + " "
					found[key] = [e[0] + "-" + e[1], p, c.global_position.snapped(Vector3(0.1, 0.1, 0.1)), info, near.left(80)]
	print("[scan] ", label, ": ", found.size(), " blocking colliders")
	for k in found:
		print("[scan]   edge ", found[k][0], " at ", found[k][1], " -> ", k, " @", found[k][2], " | ", found[k][3], " | near: ", found[k][4])
