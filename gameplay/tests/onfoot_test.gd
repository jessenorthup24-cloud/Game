extends "res://game/main.gd"
## On-foot integration test: get out, walk to an errand giver, talk, accept, carry every item to the
## drop zone, finish, walk back and get in. Prints [foot] lines; ends with "[foot] ALL OK" or "FAILED".
##   godot --headless --path . --fixed-fps 60 res://gameplay/tests/OnFootTest.tscn

var _f := 0
var _phase := "start"
var _t := 0.0
var _goal: Variant = null
var _log_t := 0.0
var _coins0 := 0
var _fail := ""
var _dialogs := 0

func _ready() -> void:
	Game.persist = false
	Game.seen_howto = true
	Game.tutorial_step = 99
	GP.debug_all_districts = false
	super._ready()
	Events.dialog.connect(func(_s, text, choices, cb):
		_dialogs += 1
		print("[foot] dialog: ", str(text).left(70), " ", choices)
		cb.call(0))       # accept / ok

var _plush_id := ""
const KINDS := ["stock_shop", "post_sort", "market_produce", "hen_roundup", "mail_round", "square_firewood", "defend_square"]
var _which := 0
var _stuck_t := 0.0
var _last_pos := Vector3.ZERO

func _physics_process(delta: float) -> void:
	_f += 1
	_t += delta
	match _phase:
		"start":
			if _f == 30:
				get_out()
				if walker == null:
					_end("could not get out")
					return
				print("[foot] got out at ", walker.global_position.snapped(Vector3(0.1, 0.1, 0.1)))
				_phase = "stick"
				_stick_test()
		"stick":
			pass
		"find":
			var id: String = OS.get_environment("ERRAND") if OS.get_environment("ERRAND") != "" else KINDS[_which]
			if not errands.force_giver(id, walker.global_position):
				_end("no spot for errand " + id)
				return
			var g: Dictionary = errands.givers[id]
			print("[foot] giver ", g.tpl.giver, " (", id, ", ", g.tpl.get("kind", ""), ") at ", (g.pos as Vector3).snapped(Vector3(0.1, 0.1, 0.1)))
			walker.global_position = g.pos + Vector3(1.6, 0.3, 0)
			_phase = "talk"
			_t = 0.0
		"talk":
			if _t > 0.5:
				_dialogs = 0
				Events.request_walker_interact.emit()
				_phase = "carry"
				_t = 0.0
				_coins0 = Game.coins
		"carry":
			if errands.active.is_empty():
				if _dialogs >= 2:
					print("[foot] errand complete, coins +", Game.coins - _coins0)
					_which += 1
					if _which < KINDS.size() and OS.get_environment("ERRAND") == "":
						_phase = "find"
					else:
						_phase = "plush"
					_t = 0.0
				elif _t > 3.0:
					_end("errand did not start")
				return
			if errands.active.done:
				walker.autopilot = Callable()
				return
			_goal = errands.goal_point()
			if errands.active.kind == "defend":     # hold the porch and let the blaster work
				_goal = (errands.active.job as DefendJob).home + (errands.active.along as Vector3) * 2.5
			walker.autopilot = _walk_to
			# the test walks in straight lines: hop over anything that blocks it
			if walker.global_position.distance_to(_last_pos) < 0.05 and _goal != null:
				_stuck_t += delta
				if _stuck_t > 2.0:
					walker.global_position = (_goal as Vector3) + Vector3(0.4, 0.3, 0.4)
					_stuck_t = 0.0
			else:
				_stuck_t = 0.0
			_last_pos = walker.global_position
			if _t > 240.0:
				_end("errand stuck: %d / %d, at %s" % [errands.active.count, errands.active.total, walker.global_position.snapped(Vector3(0.1, 0.1, 0.1))])
		"plush":
			walker.autopilot = Callable()
			if _plush_id == "":
				var left: Array = plush.remaining()
				print("[foot] plushies placed in open districts: ", left.size())
				if left.size() < 8:
					_end("too few plushies placed: %d" % left.size())
					return
				_plush_id = left[0]
				walker.global_position = (plush.spot_of(_plush_id) as Vector3) + Vector3(0.8, 0.3, 0)
			elif _t > 1.0:
				if not Game.plushies.has(_plush_id):
					_end("plush %s not picked up" % _plush_id)
					return
				print("[foot] found plush ", _plush_id, " (", Game.plushies.size(), " total)")
				_phase = "back"
				_t = 0.0
		"back":
			walker.autopilot = Callable()
			call_vehicle()
			_goal = null
			_phase = "getin"
			_t = 0.0
		"getin":
			if _t > 0.3:
				walker.global_position = player.global_position + Vector3(2.0, 0.2, 0)
			if _t > 0.6:
				get_in()
				if walker != null:
					_end("could not get back in")
				else:
					print("[foot] back in the vehicle; on_foot=", GP.on_foot)
					_end("")
	_log_t -= delta
	if _log_t <= 0.0 and walker and _phase == "carry" and not errands.active.is_empty():
		_log_t = 3.0
		print("[foot] t=%.0f at %s held=%d goal=%s done=%d/%d" % [_t, walker.global_position.snapped(Vector3(0.1, 0.1, 0.1)), errands._held.size(), str(_goal), errands.active.get("count", 0), errands.active.get("total", 0)])

## Real touches on the floating stick. Whichever way the thumb is pushed, you must move that way on the
## screen for as long as it is held, while the camera turns; and it must end up behind you once you stop.
func _stick_test() -> void:
	var bad := ""
	var _open := GP.nearest_road(Vector3(200, 0, -168)) + Vector3.UP * 0.3      # wide open: the airfield
	for deg in [0, 45, 90, 135, 180, -135, -90, -45]:          # 0 = up the screen, 90 = right
		walker.global_position = _open
		walker.velocity = Vector3.ZERO
		await _ticks(5)
		var push := Vector2.UP.rotated(deg_to_rad(deg)) * PlayerWalker.STICK
		var home := Vector2(360, 1200)
		var yaw0 := cam.yaw
		var turned := 0.0
		_finger(true, home)
		_finger_drag(home + push)
		var worst := 0.0
		for i in 90:
			await _ticks(1)
			turned += rad_to_deg(wrapf(cam.yaw - yaw0, -PI, PI))
			yaw0 = cam.yaw
			if i < 15 or walker.is_on_wall() or Vector2(walker.velocity.x, walker.velocity.z).length() < 1.0:
				continue                                                # getting going / leaning on something
			var c := cam.camera
			var local := c.global_basis.inverse() * walker.velocity          # x right, y up the screen
			worst = maxf(worst, absf(rad_to_deg(Vector2(local.x, -local.y / sin(-c.global_rotation.x)).angle_to(push))))
		_finger(false, home + push)
		await _ticks(150)
		var behind := rad_to_deg(absf(wrapf(cam.yaw - walker.global_rotation.y, -PI, PI)))
		print("[foot] stick %4d deg: off by at most %.0f, camera turned %.0f, then %.0f from behind" % [deg, worst, turned, behind])
		if worst > 20.0:
			bad += " stick %d went %.0f deg off;" % [deg, worst]
		if absi(deg) == 90 and absf(turned) < 60.0:
			bad += " camera did not follow a turn;"
		if behind > 15.0:
			bad += " camera not behind after %d;" % deg
	if bad != "":
		_end(bad)
		return
	_phase = "find"
	_t = 0.0

func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
		await get_tree().process_frame

func _finger(down: bool, p: Vector2) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.pressed = down
	e.position = p
	walker._unhandled_input(e)
	cam._unhandled_input(e)

func _finger_drag(p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = p
	walker._unhandled_input(e)
	cam._unhandled_input(e)

func _walk_to(_d: float) -> Vector2:
	if _goal == null:
		return Vector2.ZERO
	var to: Vector3 = _goal - walker.global_position
	to.y = 0
	if to.length() < 0.3:
		return Vector2.ZERO
	var v := Vector2(to.x, to.z).normalized()
	return v * (1.0 if to.length() > 1.5 or errands.active.get("kind", "") == "roundup" else 0.6)

func _end(why: String) -> void:
	if why == "":
		why = _mansion_check()
	print("[foot] ALL OK" if why == "" else "[foot] FAILED " + why)
	get_tree().quit()

## Mansion: gates, spending, stage count, and the house becoming solid once the walls go up.
func _mansion_check() -> String:
	Game.mansion_stage = 0
	Game.level = 1
	Game.coins = 0
	if Game.build_mansion_stage() != "coins" and Game.build_mansion_stage() != "level":
		return "mansion built with no coins"
	Game.level = 30
	Game.coins = 999999
	var spent := 0
	for i in Game.mansion_total():
		var c := int(Game.mansion_next().get("cost", 0))
		var r := Game.build_mansion_stage()
		if r != "":
			return "mansion stage %d: %s" % [i, r]
		spent += c
	if Game.build_mansion_stage() != "done":
		return "mansion should be done"
	if 999999 - Game.coins != spent:
		return "mansion spend mismatch"
	mansion._apply(1 + Game.mansion_stage)
	if mansion._house_body == null:
		return "finished mansion has no collision"
	print("[foot] mansion built %d stages for %d coins" % [Game.mansion_total(), spent])
	return ""
