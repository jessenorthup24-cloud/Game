extends Node
## QA: list every kit item the town uses with its size and how many there are (tools/qa/PropInventory.tscn).
func _ready() -> void:
	Game.persist = false
	var town: TownWorld = load("res://world/Town.tscn").instantiate()
	town.time_scale = 0.0
	add_child(town)
	await get_tree().process_frame
	var n := {}
	for key in town.decor.mm_batches:
		var it: String = key.get_slice("|", 0)
		var s: float = (town.decor.mm_batches[key][0] as Transform3D).basis.get_scale().x
		if not n.has(it): n[it] = [0, 0, s]
		n[it][0] += town.decor.mm_batches[key].size()
	for mi in town.find_children("*", "MeshInstance3D", true, false):
		var p: String = (mi as MeshInstance3D).mesh.resource_path if (mi as MeshInstance3D).mesh else ""
		if p.contains("props/meshes/"):
			var it := p.get_file().get_basename()
			if not n.has(it): n[it] = [0, 0, (mi as Node3D).scale.x]
			n[it][1] += 1
	for it in n:
		var i := PropLibrary.info(it)
		var sz := PropLibrary.size(it) * float(n[it][2])
		print("[inv] %s batch=%d single=%d size=%.2f,%.2f,%.2f %s / %s" % [it, n[it][0], n[it][1], sz.x, sz.y, sz.z, i.get("category", ""), i.get("label", "")])
	print("[inv] bodies ", town.find_children("*", "StaticBody3D", true, false).size())
	get_tree().quit()
