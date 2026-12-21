extends "res://gameplay/tests/vis_test.gd"
func _ready() -> void:
	Game.seen_howto = true   # keep the How-to-play storybook from pausing tests
	super._ready()
	town.set_time_of_day(float(OS.get_environment("TOD")) if OS.get_environment("TOD") != "" else 0.9)
