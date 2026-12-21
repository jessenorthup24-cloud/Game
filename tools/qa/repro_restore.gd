extends Node
## Director QA: reproduce "restore first project from Town menu on a fresh save".
var f := 0
var tab: Node
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Game.persist = false
	Game.coins = 150; Game.restorations = []; Game.first_run = true; Game.tutorial_step = 0
	add_child(load("res://game/Main.tscn").instantiate())
func _car() -> Node3D:
	return get_tree().get_first_node_in_group("player") as Node3D
func _process(_d: float) -> void:
	f += 1
	if f == 60:
		Events.request_open_menu.emit("town")
	if f == 100:
		for n in get_tree().root.find_children("*", "", true, false):
			if n.has_method("_on_restore"):
				tab = n
		print("tab: ", tab)
		tab._on_restore("square_fountain")
	if f % 15 == 0:
		var c := _car()
		var cam := get_viewport().get_camera_3d()
		print("f=%d paused=%s car=%s cam=%s" % [f, get_tree().paused, c.global_position if c else "none", cam.global_position if cam else "none"])
