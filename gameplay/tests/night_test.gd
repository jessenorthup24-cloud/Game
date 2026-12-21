extends "res://gameplay/tests/vis_test.gd"
func _ready() -> void:
	super._ready()
	town.set_time_of_day(float(OS.get_environment("TOD")) if OS.get_environment("TOD") != "" else 0.9)
