extends Node
## QA (Agent C): Main + restore the fountain via the shared UI flow, then open the Town menu.
var f := 0
func _ready() -> void:
	Game.persist = false
	Game.tutorial_step = 99
	Game.seen_howto = true
	Game.first_run = false
	Game.restorations = []
	add_child(load("res://game/Main.tscn").instantiate())
	process_mode = Node.PROCESS_MODE_ALWAYS
func _process(_d: float) -> void:
	f += 1
	if f == 40:
		Game.add_coins(300)
	if f == 70:
		print("restore: ", UIKit.restore_project("square_fountain", self))
	if f == 250:
		Events.request_open_menu.emit("town")
