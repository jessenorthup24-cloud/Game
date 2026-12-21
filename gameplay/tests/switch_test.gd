extends "res://game/main.gd"
## Drives each temp/real catalog vehicle in turn, switching in place with the poof (shot.sh friendly).
var ids := ["ladybug", "red_bicycle", "fire_engine", "double_decker", "teal_formula", "old_red_tractor"]
var t := 0.0
var k := 0
var _save_backup = null
func _ready() -> void:
	if FileAccess.file_exists(Game.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(Game.SAVE_PATH)
	if not FileAccess.file_exists(VehicleDB.CATALOG):
		VehicleDB.catalog_path = "res://gameplay/tests/_tmpveh/catalog.json"
		VehicleDB.reload()
	Game.seen_howto = true   # keep the How-to-play storybook from pausing tests
	super._ready()
	traffic.enabled = false
	player.set_vehicle(ids[0])
	player.autopilot = _ap
func _exit_tree() -> void:
	if _save_backup != null:
		var f := FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE)
		f.store_string(_save_backup)
func _ap(delta: float) -> Dictionary:
	t += delta
	var per := float(OS.get_environment("PER")) if OS.get_environment("PER") != "" else 3.0
	if t > per * (k + 1) and k + 1 < ids.size():
		k += 1
		_on_switch_vehicle(ids[k])
		var m := player.model
		print("[switch] %s size=%s wheels=%d wb=%.2f bike=%s maxkmh=%.0f" % [ids[k], m.size, m.wheels.size(), m.wheel_base, m.is_bike, player.max_speed * 3.6])
	return {"throttle": 1.0, "steer": 0.35 * sin(t * 0.8)}
