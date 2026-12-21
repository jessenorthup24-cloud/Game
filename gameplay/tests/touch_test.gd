extends "res://game/main.gd"
## Touch input test: injects screen touch/drag events and checks auto-gas + steering + release brake.
var t := 0.0
var _save_backup = null
func _ready() -> void:
	if FileAccess.file_exists(Game.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(Game.SAVE_PATH)
	Game.seen_howto = true   # keep the How-to-play storybook from pausing tests
	super._ready()
	traffic.enabled = false
	traffic.clear_all()
func _exit_tree() -> void:
	if _save_backup != null:
		var f := FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE)
		f.store_string(_save_backup)
func _touch(pressed: bool, pos: Vector2, idx := 0) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx; e.pressed = pressed; e.position = pos
	player._unhandled_input(e); cam._unhandled_input(e)
func _drag(pos: Vector2, idx := 0) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx; e.position = pos
	player._unhandled_input(e); cam._unhandled_input(e)
var _step := 0
func _physics_process(delta: float) -> void:
	t += delta
	var c := Vector2(360, 1200)
	if _step == 0 and t > 0.3:
		_touch(true, c); _step = 1
	elif _step == 1 and t > 2.5:
		print("[touch] held 2.2s kmh=%.1f steer=%.2f" % [player.kmh, player.steer]); _drag(c + Vector2(8, 0)); _step = 2
	elif _step == 2 and t > 2.8:
		print("[touch] dead zone drag 8px steer=%.2f" % player.steer); _drag(c + Vector2(60, 0)); _step = 3
	elif _step == 3 and t > 3.4:
		print("[touch] drag +60px steer=%.2f yaw=%.2f" % [player.steer, player.rotation.y]); _drag(c + Vector2(300, 0)); _step = 4
	elif _step == 4 and t > 4.0:
		print("[touch] drag +300px steer=%.2f (full)" % player.steer); _drag(c + Vector2(200, 0)); _step = 5
	elif _step == 5 and t > 4.6:
		print("[touch] back to +200 (floating anchor) steer=%.2f" % player.steer); _drag(c + Vector2(-120, 0)); _step = 6
	elif _step == 6 and t > 5.4:
		print("[touch] drag left steer=%.2f" % player.steer); _touch(false, c + Vector2(-120, 0)); _step = 7
	elif _step == 7 and t > 5.5:
		print("[touch] released kmh=%.1f" % player.kmh); _step = 8
	elif _step == 8 and t > 9.0:
		print("[touch] after 3.5s coast kmh=%.1f steer=%.2f braking=%s" % [player.kmh, player.steer, player.braking])
		Input.action_press("reverse"); _step = 9
	elif _step == 9 and t > 11.0:
		print("[touch] reverse 2s kmh=%.1f speed=%.1f" % [player.kmh, player.speed]); Input.action_release("reverse")
		Input.action_press("horn"); _step = 10
	elif _step == 10 and t > 11.2:
		Input.action_release("horn"); get_tree().quit()
