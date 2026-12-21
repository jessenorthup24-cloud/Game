extends SceneTree
## Bakes res://world/minimap.png from the town layout. Run: godot --headless --script res://world/tests/bake_minimap.gd
func _initialize() -> void:
	var town: TownWorld = load("res://world/Town.tscn").instantiate()
	town.time_scale = 0.0
	root.add_child(town)
	await process_frame
	var img := MinimapBaker.bake(town, 512)
	img.save_png("res://world/minimap.png")
	print("MINIMAP SAVED")
	quit()
