class_name Citizen
extends Node3D
## A townsperson: one of the Quaternius CC0 characters in res://assets/citizens/ (replaces the old bean).
## Callers move it exactly like the bean (set global_position, tween it, scale it); the citizen picks its own
## animation from how fast it is being moved: Idle, Walk or Run, Jump when it is hopped, Victory on cheer().

const DIR := "res://assets/citizens/"
const ALL := [
	"casual_male", "casual_female", "casual2_male", "casual2_female", "casual3_male", "casual3_female", "casual_bald",
	"chef_male", "chef_female", "chef_hat", "cowboy_male", "cowboy_female", "cowboy_hair",
	"doctor_male_young", "doctor_female_young", "doctor_male_old", "doctor_female_old",
	"kimono_male", "kimono_female", "oldclassy_male", "oldclassy_female", "suit_male", "suit_female",
	"worker_male", "worker_female", "pirate_male", "pirate_female", "pug", "cow",
]
## Half the people in these districts come from the local crowd.
const LOCALS := {
	"farms": ["cowboy_male", "cowboy_female", "cowboy_hair", "worker_male", "worker_female", "cow"],
	"works": ["worker_male", "worker_female", "casual_bald", "casual2_male"],
	"harbor": ["pirate_male", "pirate_female", "casual_female", "casual3_male", "kimono_female"],
	"square": ["chef_male", "chef_female", "chef_hat", "suit_male", "suit_female", "doctor_male_young", "doctor_female_old"],
}
## The pack ships every character with a near-black "Skin" material; townsfolk get natural tones instead.
const SKIN_TONES := [Color(1.0, 0.86, 0.74), Color(0.98, 0.78, 0.64), Color(0.92, 0.72, 0.56), Color(0.78, 0.56, 0.4),
	Color(0.62, 0.43, 0.3), Color(0.45, 0.31, 0.22)]
const NO_RETINT := ["pug", "cow"]   # mascot costumes keep their own colours
const MODEL_SCALE := 0.42      # model is ~3.3 units tall; x root scale 1.3 => ~1.8 m
const FAR := 75.0
const ARM_IN := -0.25         # roll of the upper arms toward the grips
const RIDER_SCALE := 0.78     # riders are a bit smaller than walkers so the chunky characters fit the bikes              # beyond this from the camera the animation is paused

static var _cache := {}
static var _skin_mats := {}

var anim: AnimationPlayer
var _last := Vector3.ZERO
var _speed := 0.0
var _one_shot := 0.0
var _check_t := 0.0
var _far := false

# --- riding a two-wheeler (see ride())
var _ride := ""               # "", "pedal" (bicycle), "seat" (scooter / moto), "race" (tucked in)
var _sk: Skeleton3D
var _base := {}               # bone index -> pose rotation of the frozen sit pose
var _pedal := 0.0
var _ride_speed := 0.0
## Holding something in both arms: walk/run with the carry cycles, stand in the carry pose.
var carrying := false

static func make(seed_ := -1, scale_ := 1.0, district := "", stem := "") -> Citizen:
	var rng := RandomNumberGenerator.new()
	if seed_ >= 0:
		rng.seed = seed_
	else:
		rng.randomize()
	var pool: Array = ALL
	if LOCALS.has(district) and rng.randf() < 0.5:
		pool = LOCALS[district]
	if stem == "":
		stem = pool[rng.randi() % pool.size()]
	var c := Citizen.new()
	c.name = "Bean"
	var ps: PackedScene = _cache.get(stem)
	if ps == null:
		ps = load((ZOMBIE_DIR if stem.begins_with("zombie") else DIR) + stem + ".glb")
		_cache[stem] = ps
	if ps:
		var model: Node3D = ps.instantiate()
		model.rotation.y = PI          # glTF faces +Z; the game's forward is -Z (like the bean's eyes)
		model.scale = Vector3.ONE * MODEL_SCALE
		c.add_child(model)
		if stem.begins_with("zombie"):
			_tint_zombie(model, rng.randi() % ZOMBIE_TONES.size())
		elif not NO_RETINT.has(stem):
			_tint_skin(model, rng.randi() % SKIN_TONES.size())
		var aps := model.find_children("*", "AnimationPlayer", true, false)
		if aps.size() > 0:
			c.anim = aps[0]
	c.scale = Vector3.ONE * scale_ * 1.3
	return c

static var _eye_mat: StandardMaterial3D
const ZOMBIE_DIR := "res://assets/zombies/"
## Storybook zombies: minty, sage and lilac skin rather than rotten (it's a cozy town).
const ZOMBIE_TONES := [Color("#9ed98a"), Color("#b5d99c"), Color("#8cc7a8"), Color("#c3b5e3")]
static var _zombie_mats := {}

static func _tint_zombie(model: Node, tone: int) -> void:
	_tint_skin(model, 0)       # sets up the ink eyes
	if not _zombie_mats.has(tone):
		var mats := {}
		var skin := StandardMaterial3D.new()
		skin.albedo_color = ZOMBIE_TONES[tone]
		skin.roughness = 0.7
		skin.cull_mode = BaseMaterial3D.CULL_DISABLED
		mats["Skin"] = skin
		for pair in [["Clothes", Color("#7c6fb0")], ["DarkClothes", Color("#4d4673")], ["Pants", Color("#8a7a5c")],
				["Guts", Color("#e0707a")], ["Brain", Color("#f2a1b5")], ["Bones", Color("#f1e6cf")], ["Hair", Color("#5b5f3e")]]:
			var m := StandardMaterial3D.new()
			m.albedo_color = pair[1]
			m.roughness = 0.8
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			mats[pair[0]] = m
		_zombie_mats[tone] = mats
	var pal: Dictionary = _zombie_mats[tone]
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var mat := mesh.surface_get_material(i)
			if mat and pal.has(mat.resource_name):
				(mi as MeshInstance3D).set_surface_override_material(i, pal[mat.resource_name])

## The player's character (casual2_male) also carries SwordSlash, Shoot_OneHanded, Punch and
## RecieveHit, merged in from the zombie file (same rig) by scripts/merge_anims.py.
## Play a one-off animation (locomotion resumes after). Returns its duration in seconds.
func play_once(name: String, speed := 1.0, max_len := -1.0) -> float:
	var n := name
	if anim == null:
		return 0.0
	if not anim.has_animation(n):
		return 0.0
	anim.play(n, 0.08)
	anim.speed_scale = speed
	var l := anim.get_animation(n).length / maxf(speed, 0.01)
	_one_shot = l if max_len < 0.0 else minf(l, max_len)
	return _one_shot

## Aim with the right arm whatever the legs are doing: the arm bones are held in the shooting pose
## (sampled from Shoot_OneHanded) on top of the walk / run / idle cycle.
var aim_arm := false:
	set(v):
		aim_arm = v
		if v:
			_build_arm_pose()
var _arm_pose := {}            # bone index -> Quaternion
const ARM_BONES := ["Shoulder.R", "UpperArm.R", "LowerArm.R", "Fist.R"]

func _build_arm_pose() -> void:
	if anim == null or not anim.has_animation("Shoot_OneHanded"):
		return
	var sks := find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return
	_sk = sks[0]
	var a := anim.get_animation("Shoot_OneHanded")
	var t := a.length * 0.6
	_arm_pose.clear()
	for bn in ARM_BONES:
		var bi := _sk.find_bone(bn)
		if bi < 0:
			continue
		for ti in a.get_track_count():
			if a.track_get_type(ti) == Animation.TYPE_ROTATION_3D and str(a.track_get_path(ti)).ends_with(":" + bn):
				_arm_pose[bi] = a.rotation_track_interpolate(ti, t)
	if not anim.mixer_applied.is_connected(_apply_arm):
		anim.mixer_applied.connect(_apply_arm)

func _apply_arm() -> void:
	if not aim_arm or _sk == null:
		return
	for bi in _arm_pose:
		_sk.set_bone_pose_rotation(bi, _arm_pose[bi])

## Hold `pose` (an animation name) frozen at `at` (0..1) while standing; "" lets go.
var hold_pose := ""
var hold_at := 0.5

## Put a tool in the right hand (axe, blaster). Returns the attachment (free it to let go).
## A tool that rides at the hand but always points where the character faces (blasters: the
## shooting pose's wrist angle would otherwise tilt the barrel).
var _aim_tool: Node3D
var _aim_hand: Node3D

func attach_to_hand(tool: Node3D, bone := "Fist.R", follow_aim := false) -> BoneAttachment3D:
	var sks := find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return null
	var sk: Skeleton3D = sks[0]
	var ba := BoneAttachment3D.new()
	ba.bone_name = bone
	sk.add_child(ba)
	ba.add_child(tool)
	if follow_aim:
		tool.top_level = true
		_aim_tool = tool
		_aim_hand = ba
		_place_aim_tool()
		return ba
	# the rig is in centimetre-ish units under two scales: undo them so the tool is built in metres
	var s := sk.global_basis.get_scale().x
	if s > 0.0001:
		tool.scale = Vector3.ONE / s
	return ba

func _place_aim_tool() -> void:
	if _aim_tool == null or not is_instance_valid(_aim_tool) or not is_instance_valid(_aim_hand):
		_aim_tool = null
		return
	var fwd := -global_basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		return
	_aim_tool.global_transform = Transform3D(Basis.looking_at(fwd.normalized(), Vector3.UP), _aim_hand.global_position)

static func _tint_skin(model: Node, tone: int) -> void:
	if _eye_mat == null:
		# "Face" is the eye shapes; on the original black skin the skin read as pupils, so on light skin
		# the eyes become plain ink dots instead of empty white ovals.
		_eye_mat = StandardMaterial3D.new()
		_eye_mat.albedo_color = Color(0.16, 0.17, 0.24)
		_eye_mat.roughness = 0.4
		_eye_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if not _skin_mats.has(tone):
		var m := StandardMaterial3D.new()
		m.albedo_color = SKIN_TONES[tone]
		m.roughness = 0.6
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_skin_mats[tone] = m
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var mat := mesh.surface_get_material(i)
			if mat and mat.resource_name == "Skin":
				(mi as MeshInstance3D).set_surface_override_material(i, _skin_mats[tone])
			elif mat and mat.resource_name == "Face":
				(mi as MeshInstance3D).set_surface_override_material(i, _eye_mat)

## A person standing or strolling about town: solid to you on foot, and never inside a vehicle (they get
## nudged clear). Leave this off for riders, the player's own character and anyone climbing into a car.
var _solid: AnimatableBody3D
func be_solid(on := true) -> void:
	if not on:
		if _solid and is_instance_valid(_solid):
			_solid.queue_free()
		_solid = null
		remove_from_group("townsfolk")
		return
	if _solid:
		return
	add_to_group("townsfolk")
	_solid = AnimatableBody3D.new()
	_solid.sync_to_physics = false
	_solid.top_level = true              # keeps its size while the person pops in and out
	_solid.collision_layer = GP.LAYER_PEOPLE
	_solid.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	_solid.add_child(cs)
	add_child(_solid)
	_solid.global_transform = Transform3D(Basis(), global_position)

func _stay_clear() -> void:
	var p := PropPhysics.push_out(global_position, 0.35, true)
	if p != global_position:
		global_position = p
	_solid.global_transform = Transform3D(Basis(), p)
	_solid.collision_layer = GP.LAYER_PEOPLE if scale.x > 0.6 else 0

func _physics_process(_delta: float) -> void:
	if _solid:
		_stay_clear()

func _ready() -> void:
	_last = global_position
	if anim == null:
		return
	for a in ["Idle", "Walk", "Run"]:
		if anim.has_animation(a):
			anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	if anim.has_animation("Idle"):
		anim.play("Idle")
		anim.seek(randf() * anim.current_animation_length, true)   # don't breathe in sync

## Bend down to pick something up / put it down.
func pick_up_anim() -> void:
	if anim and anim.has_animation("PickUp"):
		anim.play("PickUp", 0.1)
		anim.speed_scale = 1.6
		_one_shot = minf(anim.get_animation("PickUp").length / 1.6, 0.7)

## Little celebration (honked at, served ice cream, dropped off).
func cheer() -> void:
	if anim and anim.has_animation("Victory"):
		anim.play("Victory", 0.15)
		anim.speed_scale = 1.0
		_one_shot = minf(anim.get_animation("Victory").length, 1.8)

## Sit this citizen on a bike: freeze the end of SitDown, then hold the bars (and pedal on a bicycle).
## `seat` is where the hips go, in the parent's space. Call after adding to the tree.
func ride(style: String, seat: Vector3) -> void:
	if anim == null or not anim.has_animation("SitDown"):
		return
	_ride = style
	var sks := find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return
	_sk = sks[0]
	anim.play("SitDown")
	anim.seek(anim.current_animation_length, true)
	anim.active = false
	for i in _sk.get_bone_count():
		_base[i] = _sk.get_bone_pose_rotation(i)
	scale = Vector3.ONE * 1.3 * RIDER_SCALE
	_pose_rider(0.0)
	_add_helmet()
	# put the hips on the seat
	var hips := _sk.find_bone("Hips")
	if hips >= 0:
		var hp: Vector3 = to_local(_sk.to_global(_sk.get_bone_global_pose(hips).origin))
		position = seat - hp * scale
	rotation = Vector3.ZERO

## Set the rider's limbs: torso tuck, hands on the bars, legs on pedals / pegs / footboard.
func _pose_rider(phase: float) -> void:
	for i in _base:
		_sk.set_bone_pose_rotation(i, _base[i])
	# lean forward from the hips, elbows bent, hands low on the grips (an upright torso with straight
	# arms read as "lying back on the seat" from the high game camera)
	var tuck := 0.38
	var arm := 0.62
	var fore := 0.55
	match _ride:
		"seat": tuck = 0.34; arm = 0.6; fore = 0.6
		"race": tuck = 0.95; arm = 0.8; fore = 0.4
	_turn("Abdomen", Vector3.RIGHT, -tuck * 0.5)
	_turn("Torso", Vector3.RIGHT, -tuck * 0.5)
	_turn("Head", Vector3.RIGHT, tuck * 0.75)        # keep looking ahead
	for side in ["L", "R"]:
		_turn("UpperArm." + side, Vector3.RIGHT, arm)
		_turn("UpperArm." + side, Vector3.FORWARD, ARM_IN if side == "L" else -ARM_IN)   # hands in to the grips
		_turn("LowerArm." + side, Vector3.RIGHT, fore)
	if _ride == "pedal":
		for side in ["L", "R"]:
			var a := phase + (0.0 if side == "L" else PI)
			_turn("UpperLeg." + side, Vector3.RIGHT, -0.55 + 0.38 * sin(a))
			_turn("LowerLeg." + side, Vector3.RIGHT, 0.3 + 0.35 * cos(a))
	elif _ride == "race":
		for side in ["L", "R"]:
			_turn("UpperLeg." + side, Vector3.RIGHT, -0.25)
			_turn("LowerLeg." + side, Vector3.RIGHT, 0.55)

const HELMET_COLS := [Color("#ff6f59"), Color("#3aa6a0"), Color("#ffc145"), Color("#6c63ff"), Color("#f2f2f2")]

## A round, bright helmet: reads clearly as "a rider" from the high camera, and it's safer.
## Sized in world space from the head bone to the top of the mesh (the rig is in centimetres).
func _add_helmet() -> void:
	var head := _sk.find_bone("Head")
	if head < 0:
		return
	var att := BoneAttachment3D.new()
	att.bone_idx = head
	_sk.add_child(att)
	var shell := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 1.6
	shell.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = HELMET_COLS[randi() % HELMET_COLS.size()]
	m.roughness = 0.35
	shell.material_override = m
	att.add_child(shell)
	_fit_helmet.call_deferred(att, shell)

func _fit_helmet(att: BoneAttachment3D, shell: MeshInstance3D) -> void:
	if not is_inside_tree():
		return
	var top := -INF
	for mi in find_children("*", "MeshInstance3D", true, false):
		if mi == shell:
			continue
		var a: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		top = maxf(top, a.end.y)
	var neck := att.global_position
	var h := maxf(top - neck.y, 0.05)
	var r := h * 0.4
	var up := global_basis.orthonormalized().y
	var back := global_basis.orthonormalized().z      # +Z = backwards for a -Z-forward citizen
	var want := Transform3D(global_basis.orthonormalized().scaled(Vector3.ONE * r), neck + up * (h * 0.7) + back * (r * 0.2))
	shell.global_transform = want

## Rotate a bone about an axis given in this citizen's space (-Z forward), on top of its current pose.
func _turn(bone: String, axis: Vector3, ang: float) -> void:
	var i := _sk.find_bone(bone)
	if i < 0 or absf(ang) < 0.0001:
		return
	var ax := (_sk.global_basis.orthonormalized().inverse() * global_basis.orthonormalized() * axis).normalized()
	var g := _sk.get_bone_global_pose(i).basis.orthonormalized()
	var par := _sk.get_bone_parent(i)
	var pb := _sk.get_bone_global_pose(par).basis.orthonormalized() if par >= 0 else Basis.IDENTITY
	var ng := Basis(ax, ang) * g
	_sk.set_bone_pose_rotation(i, (pb.inverse() * ng).get_rotation_quaternion())

## The vehicle tells a riding citizen how fast it is going (m/s) so the legs pedal at the right cadence.
func set_ride_speed(v: float) -> void:
	_ride_speed = v

func _process(delta: float) -> void:
	if _aim_tool:
		_place_aim_tool()
	if _ride != "":
		if _ride == "pedal" and _sk and absf(_ride_speed) > 0.2:
			_pedal = wrapf(_pedal + _ride_speed * delta * 1.6, 0.0, TAU)
			_pose_rider(_pedal)
		return
	if anim == null:
		return
	_check_t -= delta
	if _check_t <= 0.0:
		_check_t = 0.5
		var cam := get_viewport().get_camera_3d()
		var far := cam != null and cam.global_position.distance_to(global_position) > FAR
		if far != _far:
			_far = far
			anim.active = not far
	if _far:
		_last = global_position
		return
	var p := global_position
	var dt := maxf(delta, 0.0001)
	var v := Vector2(p.x - _last.x, p.z - _last.z).length() / dt
	var vy := (p.y - _last.y) / dt
	_last = p
	_speed = lerpf(_speed, v, 1.0 - exp(-8.0 * delta))
	if _one_shot > 0.0:
		_one_shot -= delta
		return
	if hold_pose != "" and _speed < 0.4:
		var hp := hold_pose
		if anim.has_animation(hp):
			if anim.current_animation != hp:
				anim.play(hp, 0.0)        # no blend: blends don't advance at speed 0
			anim.speed_scale = 0.0
			anim.seek(anim.get_animation(hp).length * hold_at, true)
			return
	if vy > 2.0 and anim.has_animation("Jump"):
		anim.play("Jump", 0.08)
		anim.speed_scale = 1.6
		_one_shot = 0.4
		return
	var want := "Idle"
	var sc := 1.0
	if carrying and anim.has_animation("Walk_Carry"):
		if _speed > 3.2 and anim.has_animation("Run_Carry"):
			want = "Run_Carry"; sc = clampf(_speed / 4.5, 0.7, 1.4)
		elif _speed > 0.25:
			want = "Walk_Carry"; sc = clampf(_speed / 1.4, 0.6, 1.6)
		else:
			want = "Walk_Carry"; sc = 0.0       # holding still: freeze the carry pose
		if anim.current_animation != want:
			anim.play(want, 0.2)
			anim.get_animation(want).loop_mode = Animation.LOOP_LINEAR
		anim.speed_scale = sc
		return
	if _speed > 3.2 and anim.has_animation("Run"):
		want = "Run"
		sc = clampf(_speed / 4.5, 0.7, 1.5)
	elif _speed > 3.2:
		want = "Walk"      # a few characters (casual_bald) ship without a run cycle: hurry-walk instead
		sc = clampf(_speed / 1.4, 1.0, 2.2)
	elif _speed > 0.25:
		want = "Walk"
		sc = clampf(_speed / 1.4, 0.6, 1.6)
	if anim.current_animation != want:
		anim.play(want, 0.2)
	anim.speed_scale = sc
