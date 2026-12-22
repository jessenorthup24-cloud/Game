extends Node
## QA: finds anything that sits on or clips into a road's driving surface. Samples the tarmac on a
## grid along every road segment (inset from the kerb) and tests each visible mesh and multimesh
## instance's oriented bounding box against it. Prints one line per offender (grouped by parent).
## RESTORED=1 restores every site first (checks the "after" states). Street-parked cars at the kerb
## and drive-through pickup rings are on the road on purpose and are reported separately.
var f := 0
var main: Node

func _ready() -> void:
	Game.persist = false; Game.seen_howto = true; Game.tutorial_step = 99
	GP.debug_all_districts = true
	main = load("res://game/Main.tscn").instantiate()
	add_child(main)

func _process(_d: float) -> void:
	f += 1
	if f == 2 and OS.get_environment("RESTORED") == "1":
		for id in main.town.sites:
			main.town.set_restored(id, true, false)
	if f != 4:
		return
	var roads = main.town.roads
	var pts := []
	for seg in roads.seg_list:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var w: float = seg[2]
		var dir := (b - a)
		dir.y = 0
		var len := dir.length()
		if len < 0.5:
			continue
		dir /= len
		var side := Vector3(-dir.z, 0, dir.x)
		var t := 0.5
		while t < len:
			var x := -w * 0.5 + 0.5
			while x <= w * 0.5 - 0.5:
				pts.append(a + dir * t + side * x)
				x += 1.0
			t += 1.0
	var boxes := []        # [inverse transform, aabb, label]
	var skip_roots := [main.player, main.walker, main.get_node_or_null("Traffic"), main.get_node_or_null("Pedestrians")]
	for mi in main.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or not m.is_visible_in_tree() or _under(m, skip_roots) or _is_road(m):
			continue
		var wbb := m.global_transform * m.mesh.get_aabb()
		boxes.append([m.global_transform, m.mesh.get_aabb(), _label(m) + " box=" + str(wbb.position.snapped(Vector3(0.1,0.1,0.1))) + "+" + str(wbb.size.snapped(Vector3(0.1,0.1,0.1)))])
	for mm in main.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := mm as MultiMeshInstance3D
		if mmi.multimesh == null or not mmi.is_visible_in_tree() or _under(mmi, skip_roots):
			continue
		var ab := mmi.multimesh.mesh.get_aabb()
		for k in mmi.multimesh.instance_count:
			boxes.append([mmi.global_transform * mmi.multimesh.get_instance_transform(k), ab, "MM:" + mmi.multimesh.mesh.resource_name])
	var hits := {}
	for bx in boxes:
		var xf: Transform3D = bx[0]
		var ab: AABB = bx[1]
		var wb := xf * ab
		if wb.position.y > 3.0 or wb.end.y <= RoadBuilder.ROAD_Y + 0.005:
			continue          # high above (arches, signs), or flat under the tarmac (plaza paving, pier deck)
		var inv := xf.affine_inverse()
		var c := Vector2(wb.get_center().x, wb.get_center().z)
		var r := Vector2(wb.size.x, wb.size.z).length() * 0.5 + 1.0
		for p in pts:
			if absf(p.x - c.x) > r or absf(p.z - c.y) > r:
				continue
			var lp: Vector3 = inv * Vector3(p.x, wb.position.y + 0.001 + 0.0, p.z)
			if lp.x > ab.position.x and lp.x < ab.end.x and lp.z > ab.position.z and lp.z < ab.end.z:
				var key: String = bx[2]
				if not hits.has(key):
					hits[key] = [0, p]
				hits[key][0] += 1
	var intended := 0
	for k in hits.keys():
		if k.begins_with("ParkedCars/") or k.contains("Pickups/") or k.begins_with("st_"):
			intended += 1
			hits.erase(k)
	print("ROAD_OVERLAP intended (kerb parking, pickups): ", intended)
	for k in hits:
		print("ROAD_OVERLAP ", k, " samples=", hits[k][0], " at ", (hits[k][1] as Vector3).snapped(Vector3(0.1, 0.1, 0.1)))
	print("ROAD_OVERLAP_DONE offenders=", hits.size(), " samples=", pts.size(), " boxes=", boxes.size())
	get_tree().quit()

func _under(n: Node, roots: Array) -> bool:
	for r in roots:
		if r and is_instance_valid(r) and (r == n or (r as Node).is_ancestor_of(n)):
			return true
	return false

func _is_road(m: MeshInstance3D) -> bool:
	var nm := str(m.name).to_lower() + str(m.get_parent().name).to_lower()
	return nm.contains("road") or nm.contains("walk") or nm.contains("plate") or nm.contains("crosswalk") or nm.contains("marking") or nm.contains("ground") or nm.contains("terrain")

func _label(m: Node) -> String:
	var parts := []
	var n := m
	for i in 3:
		if n == null:
			break
		parts.push_front(str(n.name))
		n = n.get_parent()
	var mesh := (m as MeshInstance3D).mesh
	return "/".join(parts) + " [" + (mesh.resource_name if mesh else "") + "]"
