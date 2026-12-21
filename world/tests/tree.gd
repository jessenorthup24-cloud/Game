extends SceneTree
func _initialize() -> void:
	for f in ["res://assets/vehicles/aircraft_001.gltf","res://assets/vehicles/car_033.gltf"]:
		var n = load(f).instantiate()
		print(f, " ", n.name); n.print_tree_pretty()
	quit()
