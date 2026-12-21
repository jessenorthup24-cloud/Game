extends Node
## Flow QA (Agent C): Boot -> Title -> press Play -> Main. Run with shot.sh for ~360 frames.

var f := 0

func _ready() -> void:
	Game.persist = false
	Game.tutorial_step = 0
	Game.first_run = true
	var driver := Node.new()
	driver.set_script(load("res://ui/tests/flow_driver.gd"))
	get_tree().root.add_child.call_deferred(driver)
	get_tree().change_scene_to_file.call_deferred("res://ui/boot/Boot.tscn")
