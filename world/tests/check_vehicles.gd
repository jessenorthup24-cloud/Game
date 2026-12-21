extends SceneTree
func _initialize() -> void:
	var cat = JSON.parse_string(FileAccess.get_file_as_string("res://assets/vehicles/catalog.json"))
	var bad := 0
	for i in range(0, cat.size(), 25):
		var v = cat[i]
		var ps: PackedScene = load(v.file)
		var n := ps.instantiate()
		for w in v.wheels:
			if n.get_node_or_null(w) == null: bad += 1; print("missing ", v.id, " ", w)
		if n.get_node_or_null("Body") == null: bad += 1; print("no body ", v.id)
		n.free()
	print("CHECK DONE bad=", bad)
	quit()
