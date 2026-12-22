extends Node
## Bakes res://world/minimap.png from the town layout. Run: godot --headless --path . res://world/tests/BakeMinimap.tscn
func _ready() -> void:
	Game.persist = false
	var town: TownWorld = load("res://world/Town.tscn").instantiate()
	town.time_scale = 0.0
	add_child(town)
	await get_tree().process_frame
	MinimapBaker.bake(town).save_png("res://world/minimap.png")
	print("MINIMAP SAVED")
	get_tree().quit()
