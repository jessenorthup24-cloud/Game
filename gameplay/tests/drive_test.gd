extends "res://game/main.gd"
## Scripted drive: accelerate, steer, hit a wall, shoot screenshots via shot.sh.
var t := 0.0
func _ready() -> void:
	Game.seen_howto = true   # keep the How-to-play storybook from pausing tests
	super._ready()
	player.autopilot = _ap
func _ap(delta: float) -> Dictionary:
	t += delta
	if t < 4.0: return {"throttle": 1.0, "steer": 0.0}
	if t < 6.0: return {"throttle": 1.0, "steer": 1.0}
	if t < 9.0: return {"throttle": 1.0, "steer": -0.3}
	return {"throttle": 0.0, "steer": 0.0}
func _physics_process(_d: float) -> void:
	if Engine.get_physics_frames() % 30 == 0:
		print("t=%.1f pos=%s kmh=%.1f yaw=%.2f skid=%.2f" % [t, player.global_position, player.kmh, player.rotation.y, player.skid])
func _process(_d: float) -> void:
	if Engine.get_process_frames() % 120 == 0:
		print("[traffic] cars=", traffic.cars.size(), " ready_models=", VehicleDB.ready_traffic_models().size(), " peds=", peds.beans.size())
