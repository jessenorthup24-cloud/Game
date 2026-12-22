extends "res://game/main.gd"
## Cost of the physics-everything system: script + physics ms per frame while driving through town.
func _ready() -> void:
	Game.persist = false
	Game.seen_howto = true
	Game.tutorial_step = 99
	var t := Time.get_ticks_msec()
	super._ready()
	print("[perf] load ", Time.get_ticks_msec() - t, " ms")
	player.autopilot = func(_d): return {"throttle": 0.6, "steer": sin(Time.get_ticks_msec() * 0.0004) * 0.4}
	for i in 240:
		await get_tree().physics_frame
	for on in [true, false, true]:
		props.set_physics_process(on)
		var s := 0.0
		for i in 300:
			await get_tree().physics_frame
			s += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		print("[perf] prop physics ", on, "  physics frame ", snappedf(s / 300.0 * 1000.0, 0.01), " ms   bodies active ", Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS))
	get_tree().quit()
