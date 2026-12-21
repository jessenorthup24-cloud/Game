extends Node
var f := 0
var title_f := -1
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
func _process(_d: float) -> void:
	f += 1
	var cs := get_tree().current_scene
	if cs and cs.has_method("_on_play") and title_f < 0:
		title_f = f
	if title_f > 0 and f == title_f + 90 and cs and cs.has_method("_on_play"):
		print("FLOW: pressing Play on ", cs.name)
		cs._on_play()
	if f % 60 == 0 and cs:
		print("FLOW frame ", f, " scene ", cs.name)
