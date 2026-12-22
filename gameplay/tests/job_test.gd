extends "res://game/main.gd"
## Headless integration test: for every job type, create an offer, accept it and let an autopilot
## drive the route through all stages. Prints a line per event. Run with --fixed-fps 60.

const ORDER := ["parcel", "taxi", "tow", "icecream", "fire", "patrol", "bus", "farm", "haul", "cruise"]
var _i := -1
var _job_t := 0.0
var _results := {}
var _route := PackedVector3Array()
var _route_t := 0.0
var _done := false
var _stuck_t := 0.0
var _moved_t := 0.0
var _moved_from := Vector3.ZERO
var _recover_t := 0.0
var _recover_steer := 1.0

var _save_backup = null

func _ready() -> void:
	# never pollute the shared user save with test rewards
	if FileAccess.file_exists(Game.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(Game.SAVE_PATH)
	Game.seen_howto = true          # the storybook would pause the tree
	Game.tutorial_step = 99
	GP.debug_all_districts = OS.get_environment("ALLD") != "0"
	if OS.get_environment("TMPVEH") == "1" and not FileAccess.file_exists(VehicleDB.CATALOG):
		VehicleDB.catalog_path = "res://gameplay/tests/_tmpveh/catalog.json"
		VehicleDB.reload()
	super._ready()
	traffic.enabled = OS.get_environment("TRAFFIC") == "1"
	if not traffic.enabled: traffic.clear_all()
	Events.job_started.connect(func(j): print("[job] started ", j.type, " stages=", j.stage_count, " coins=", j.coins, " xp=", j.xp, " dist=", int(j.distance_m)))
	Events.job_stage_changed.connect(func(j): print("[job]   stage ", j.stage, "/", j.stage_count, " ", j.stage_text, " t=%.1f" % j.elapsed))
	Events.job_completed.connect(_on_done)
	Events.objective_changed.connect(func(t, _i2): if t != "" and not t.contains("·"): print("[obj] ", t))
	player.autopilot = _ap
	_next.call_deferred()

func _next() -> void:
	_i += 1
	if _i >= ORDER.size():
		print("[test] RESULTS ", _results)
		var bad := []
		for k in _results:
			if not str(_results[k]).begins_with("OK"):
				bad.append(k)
		print("[test] ALL JOBS OK" if bad.is_empty() else "[test] FAILED " + str(bad))
		print("[test] nodes=", get_tree().get_node_count(), " traffic=", traffic.cars.size(), " offers=", jobs.offers.size())
		_done = true
		get_tree().quit()
		return
	var type: String = ORDER[_i]
	jobs.force_types = [type]
	var offer: Dictionary = jobs._make_offer(type)
	if offer.is_empty():
		print("[test] could not make offer for ", type)
		_results[type] = "NO_OFFER"
		_next()
		return
	jobs._add_offer(offer)
	# drive to the pin first? teleport next to it to save time
	player.place_at(Transform3D(Basis.IDENTITY, offer.pos + Vector3(0, 0.3, 0)))
	_job_t = 0.0
	await get_tree().create_timer(0.3).timeout
	Events.request_accept_job.emit(offer.id)

func _on_done(j: Dictionary, r: Dictionary) -> void:
	print("[job] COMPLETED ", j.type, " in %.1fs bumps=%d reward=%s" % [j.elapsed, j.bumps, r])
	_results[j.type] = "OK %.0fs %s" % [j.elapsed, r]
	_next.call_deferred()

func _ap(delta: float) -> Dictionary:
	if jobs.active.is_empty():
		return {"throttle": 0.0, "steer": 0.0}
	_job_t += delta
	if _job_t > 200.0:
		print("[test] TIMEOUT ", jobs.active.type, " stage ", jobs.active.stage, " pos=", player.global_position, " target=", jobs.active.target)
		_results[jobs.active.type] = "TIMEOUT stage %d" % jobs.active.stage
		jobs.cancel()
		_next.call_deferred()
		return {}
	var tgt: Vector3 = jobs.active.target
	# like a player: if the nose is against something (a parked car, a kerb post), back up on a turn and retry
	if _recover_t > 0.0:
		_recover_t -= delta
		return {"throttle": 0.0, "steer": _recover_steer, "reverse": true}
	# "stuck" = pushing but not getting anywhere (a car nosed into a parked car jitters at 2-6 km/h)
	_moved_t += delta
	if _moved_t > 2.5:
		var gone := GP.flat_dist(player.global_position, _moved_from)
		_moved_from = player.global_position
		_moved_t = 0.0
		if gone < 2.5 and player.throttle > 0.5:
			_stuck_t = 99.0
	if (player.kmh < 3.0 and player.throttle > 0.5) or _stuck_t > 50.0:
		_stuck_t += delta
		if _stuck_t > 1.5:
			_stuck_t = 0.0
			_recover_t = 1.3
			_recover_steer = -1.0 if randf() < 0.5 else 1.0
			_route_t = 0.0
	else:
		_stuck_t = 0.0
	_route_t -= delta
	if _route_t <= 0.0:
		_route_t = 1.0
		_route = GP.route(player.global_position, tgt)
	# pure pursuit on the route
	var pp := player.global_position
	var aim := tgt
	var best := 0
	var bd := INF
	for k in _route.size():
		var d := GP.flat_dist(_route[k], pp)
		if d < bd:
			bd = d
			best = k
	for k in range(best, _route.size()):
		var rel := _route[k] - pp
		rel.y = 0
		if rel.length() > 9.0 and (rel.dot(player.forward()) > 0.0 or rel.length() > 20.0):
			aim = _route[k]
			break
	if GP.flat_dist(tgt, pp) < 22.0:
		aim = tgt
	var to := aim - pp
	var fwd := player.forward()
	var ang := atan2(fwd.cross(to.normalized()).y, fwd.dot(to.normalized()))
	var steer := clampf(-ang * 2.0, -1.0, 1.0)
	var dist := GP.flat_dist(tgt, pp)
	var st: Dictionary = jobs._stages[jobs.active.stage]
	var thr := 1.0
	if st.kind != "gate":
		if dist < 6.0 + player.kmh * 0.5 and st.kind != "slow":
			thr = 0.0
			if player.kmh < 4.0 and dist > float(st.radius) * 0.5:
				thr = 0.25
		elif st.kind == "slow" and dist < 14.0:
			thr = 0.35 if player.kmh < 15.0 else 0.0
	if absf(ang) > 1.2 and player.kmh > 20.0:
		thr = 0.0
	if int(_job_t * 60) % 300 == 0:
		print("[ap] t=%.0f %s stage=%d pos=%s kmh=%.0f dist=%.1f thr=%.2f steer=%.2f ang=%.2f photo=%s near_traffic=%.1f" % [_job_t, jobs.active.type, jobs.active.stage, player.global_position, player.kmh, dist, thr, steer, ang, pickups._busy, _near_traffic()])
	return {"throttle": thr, "steer": steer, "brake": thr == 0.0 and dist < 8.0}

func _process(_d: float) -> void:
	if Engine.get_process_frames() % 3000 == 0:
		print("[frame] ", Engine.get_process_frames(), " phys=", Engine.get_physics_frames(), " t=", Time.get_ticks_msec())

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		print("[test] notification ", what, " frames=", Engine.get_process_frames())
		_restore_save()

func _exit_tree() -> void:
	_restore_save()

func _restore_save() -> void:
	if _save_backup != null:
		var f := FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(_save_backup)
			f.close()
	elif FileAccess.file_exists(Game.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.SAVE_PATH))

func _near_traffic() -> float:
	var bd := 999.0
	for c in traffic.cars:
		bd = minf(bd, c.node.global_position.distance_to(player.global_position))
	return bd
