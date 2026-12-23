class_name PlayerWalker
extends CharacterBody3D
## The player on foot. Touch anywhere and drag to walk that way, like a floating joystick; drag further
## to run. Up on the stick is always up the screen: directions are read against where the camera faces
## right now, every frame, never against where it faced earlier. CameraRig turns to follow, and a second
## finger dragged sideways looks around. Same person as the rider on two-wheelers.
## Interacts are driven by main.gd / the HUD: talk to people, pick up and drop errand items.

const WALK := 2.6
const RUN := 5.4
const STICK := 110.0            # px of drag for full speed
const DEAD := 12.0
const GRAVITY := 22.0

var avatar: Citizen
var input_enabled := true
var autopilot: Callable          # tests: returns Vector2 (world x, z) direction * 0..1
var carrying: Node3D = null      # the errand item in our arms
var carry_slow := 0.8            # walk speed multiplier while carrying (heavy things are slower)
## Borrowed gear in the right hand ("" / "axe" / a Gear.BLASTERS id), and something to turn and face
## while using it (a Vector3, or null to face where we walk).
var tool_id := ""
var face_target: Variant = null
var cam_yaw := 0.0               # CameraRig keeps this at the way it faces
var look_dx := 0.0               # sideways drag of a second finger, px; CameraRig takes it
var cam_zoom := 1.0              # the follow camera pulls back for wider activities (defending)
var cam_turn := 1.0              # how eagerly the camera turns with you (calmer on back-and-forth errands)
var cam_lead := Vector3.ZERO     # look this way a bit (towards the zombies), m/s-ish like velocity
var shove := Vector3.ZERO        # knockback (a zombie's swat), decays quickly
var _dust_t := 0.0
var _tool_att: Node3D
var stick_active := false
var stick_origin := Vector2.ZERO
var stick_pos := Vector2.ZERO
var _touch := -1
var kmh := 0.0

func _ready() -> void:
	collision_layer = GP.LAYER_PLAYER
	collision_mask = GP.LAYER_WORLD | GP.LAYER_TRAFFIC | GP.LAYER_PLAYER | GP.LAYER_PROPS | GP.LAYER_PEOPLE   # incl. your own parked car
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	add_child(cs)
	floor_snap_length = 0.45
	floor_max_angle = deg_to_rad(50.0)
	avatar = Citizen.make(-1, 1.0, "", "casual2_male")
	add_child(avatar)


func equip(id: String) -> void:
	if id == tool_id and _tool_att and is_instance_valid(_tool_att):
		return
	unequip()
	tool_id = id
	if id == "":
		return
	_tool_att = avatar.attach_to_hand(Gear.tool_model(id), "Fist.R", id != "axe")
	avatar.aim_arm = id != "axe"         # blaster arm stays up and forward while the legs walk

func unequip() -> void:
	tool_id = ""
	face_target = null
	cam_lead = Vector3.ZERO
	if _tool_att and is_instance_valid(_tool_att):
		_tool_att.queue_free()
	_tool_att = null
	if avatar:
		avatar.hold_pose = ""
		avatar.aim_arm = false

## World position of the held tool's business end (blaster muzzle), for spawning darts.
func muzzle() -> Vector3:
	if _tool_att and is_instance_valid(_tool_att):
		return _tool_att.global_position + forward() * 0.4
	return global_position + Vector3.UP * 1.2 + forward() * 0.5

func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventScreenTouch:
		if event.pressed and _touch == -1:
			_touch = event.index
			stick_origin = event.position
			stick_pos = event.position
			stick_active = true
		elif not event.pressed and event.index == _touch:
			release_touch()
	elif event is InputEventScreenDrag and event.index != _touch:
		if stick_active:
			look_dx += event.relative.x
	elif event is InputEventScreenDrag:
		stick_pos = event.position
		var d := stick_pos - stick_origin
		if d.length() > STICK * 1.25:      # floating stick: the ring follows a thumb that overshoots
			stick_origin = stick_pos - d.normalized() * STICK * 1.25

func release_touch() -> void:
	_touch = -1
	stick_active = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_UNPAUSED:
		release_touch()

## Screen-space stick -> 0..1 magnitude vector (x right, y up).
func stick_vector() -> Vector2:
	if not stick_active:
		return Vector2.ZERO
	var d := stick_pos - stick_origin
	var l := d.length()
	if l < DEAD:
		return Vector2.ZERO
	return Vector2(d.x, -d.y).normalized() * clampf((l - DEAD) / (STICK - DEAD), 0.0, 1.0)

func _physics_process(delta: float) -> void:
	var dir := Vector3.ZERO
	var amt := 0.0
	if autopilot.is_valid():
		var v: Vector2 = autopilot.call(delta)
		dir = Vector3(v.x, 0, v.y)
		amt = clampf(v.length(), 0.0, 1.0)
	elif input_enabled:
		var s := stick_vector()
		if s.length() > 0.0:
			dir = Basis(Vector3.UP, cam_yaw) * Vector3(s.x, 0, -s.y)
			amt = s.length()
	var speed := 0.0
	if amt > 0.02:
		# a stroll near the middle, easing up to a run at the rim
		speed = lerpf(WALK * 0.5, WALK, clampf(amt / 0.5, 0.0, 1.0)) + (RUN - WALK) * smoothstep(0.55, 0.9, amt)
		if carrying:
			speed *= carry_slow
	var want := dir.normalized() * speed if speed > 0.0 else Vector3.ZERO
	var acc := 26.0 if want.length() > 0.0 else 32.0
	velocity.x = move_toward(velocity.x, want.x, acc * delta)
	velocity.z = move_toward(velocity.z, want.z, acc * delta)
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= GRAVITY * delta
	velocity += shove
	move_and_slide()
	velocity -= shove
	shove = shove.move_toward(Vector3.ZERO, 24.0 * delta)
	var flat := Vector2(velocity.x, velocity.z)
	kmh = flat.length() * 3.6
	# little puffs of dust kicked up by running feet
	_dust_t -= delta
	if is_on_floor() and flat.length() > 3.6 and _dust_t <= 0.0:
		_dust_t = 0.2
		var back := Vector3(-flat.x, 0, -flat.y).normalized()
		var side := Vector3(-back.z, 0, back.x) * (0.12 if randf() < 0.5 else -0.12)
		VehicleFX.poof(get_parent(), global_position + back * 0.25 + side + Vector3.UP * 0.08, Color(0.86, 0.8, 0.7, 0.55), 0.22, 4)
	if face_target is Vector3:
		var to: Vector3 = (face_target as Vector3) - global_position
		if Vector2(to.x, to.z).length() > 0.05:
			rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-16.0 * delta))
	elif flat.length() > 0.3:
		rotation.y = lerp_angle(rotation.y, atan2(-flat.x, -flat.y), 1.0 - exp(-12.0 * delta))
	if global_position.y < -8.0:
		global_position = GP.nearest_road(global_position) + Vector3.UP * 0.5
	if avatar:
		avatar.carrying = carrying != null
		if _tool_att and is_instance_valid(_tool_att):
			_tool_att.visible = carrying == null      # both hands on the logs

## Hold an item in front of the chest (child of the walker so it moves with us).
func hold(item: Node3D) -> void:
	carrying = item
	if item.get_parent():
		item.get_parent().remove_child(item)
	add_child(item)
	item.position = Vector3(0, 1.05, -0.42)
	item.rotation = Vector3.ZERO
	avatar.pick_up_anim()

## Put the held item down; returns it (caller re-parents it).
func drop() -> Node3D:
	var it := carrying
	carrying = null
	if it:
		var gx := it.global_transform
		remove_child(it)
		it.global_transform = gx
		avatar.pick_up_anim()
	return it

func forward() -> Vector3:
	return -global_transform.basis.z
