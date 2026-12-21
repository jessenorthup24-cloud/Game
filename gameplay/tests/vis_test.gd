extends "res://gameplay/tests/job_test.gd"
## Visual smoke test: one job type (env JOB, default parcel), autopilot, for shot.sh.
func _ready() -> void:
	var only := OS.get_environment("JOB")
	set("ORDER_OVERRIDE", only)
	Game.seen_howto = true   # keep the How-to-play storybook from pausing tests
	super._ready()

func _next() -> void:
	if _i >= 0:
		return
	_i = 0
	var type := OS.get_environment("JOB")
	if type == "":
		type = "parcel"
	jobs.force_types = [type]
	var offer: Dictionary = jobs._make_offer(type)
	jobs._add_offer(offer)
	player.place_at(Transform3D(Basis.IDENTITY, offer.pos + Vector3(0, 0.3, 14)))
	_job_t = 0.0
	var wait := float(OS.get_environment("WAIT")) if OS.get_environment("WAIT") != "" else 1.2
	await get_tree().create_timer(wait).timeout
	Events.request_accept_job.emit(offer.id)
	_on_started_teleport.call_deferred()

func _on_started_teleport() -> void:
	if OS.get_environment("TELEPORT") != "1" or jobs.active.is_empty():
		return
	var tgt: Vector3 = jobs.active.target
	var rp := GP.route(tgt + Vector3(30, 0, 30), tgt)
	var from := rp[maxi(0, rp.size() - 3)]
	var dir := (tgt - from)
	dir.y = 0
	var start := tgt - dir.normalized() * 16.0
	player.place_at(Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), start + Vector3.UP * 0.3))
	cam.set_target(player)

var _dbg_t := 0.0
func _physics_process(delta: float) -> void:
	_dbg_t += delta
	if OS.get_environment("TOWDBG") == "1" and int(_dbg_t * 60) % 30 == 0 and jobs._tow_car:
		print("[tow] t=%.1f player=%s fwd=%s car=%s rear=%s" % [_dbg_t, player.global_position, player.forward(), jobs._tow_car.global_position, jobs._tow_car.get_meta("rear", Vector3.ZERO)])
