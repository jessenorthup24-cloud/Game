class_name GP
extends RefCounted
## Shared gameplay helpers (Agent B). Static only.

## The node the player is "in": the vehicle, or the walker while on foot (main.gd sets these).
static var actor: Node3D = null
static var on_foot := false
## A spot you picked on the big map (MapView). The HUD arrow / minimap point at it whenever no
## job or errand is giving directions; cleared when you get there.
static var waypoint: Variant = null
static var waypoint_label := ""
static func set_waypoint(p: Variant, label := "") -> void:
	waypoint = p
	waypoint_label = label
	Events.waypoint_changed.emit(p)

static func actor_pos(fallback: Node3D) -> Vector3:
	if actor != null and is_instance_valid(actor):
		return actor.global_position
	return fallback.global_position if fallback else Vector3.ZERO

const LAYER_WORLD := 1        # static town geometry (Agent A default)
const LAYER_PLAYER := 2
const LAYER_TRAFFIC := 4
const LAYER_PROPS := 8         # fences, bins, benches...: stop people on foot, cars send them flying (PropPhysics)
const LAYER_DEBRIS := 16       # props knocked loose: real rigid bodies
const LAYER_PEOPLE := 32       # townsfolk and zombies: solid to you on foot; cars never reach them (they hop clear)

const ICON_DIR := "res://gameplay/art/icons/"
const ICON_SEARCH := [
	"res://assets/ui/icons/color/%s.png", "res://assets/ui/color/%s.png", "res://assets/ui/icons/%s.png",
	"res://assets/ui/%s.png", "res://gameplay/art/icons/%s.png",
]

static var _icon_cache := {}
static var _town_ref: WeakRef

static func town() -> Node:
	if _town_ref and _town_ref.get_ref():
		return _town_ref.get_ref()
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	var t := tree.get_first_node_in_group("town")
	if t:
		_town_ref = weakref(t)
	return t

static func set_town(t: Node) -> void:
	_town_ref = weakref(t) if t else null

static func icon(name: String) -> Texture2D:
	if _icon_cache.has(name):
		return _icon_cache[name]
	var tex: Texture2D = null
	for pattern in ICON_SEARCH:
		var p: String = pattern % name
		if ResourceLoader.exists(p):
			tex = load(p)
			break
	_icon_cache[name] = tex
	return tex

static func sfx(name: String, pos: Variant = null, vol := 0.0, pitch := 1.0) -> void:
	var a := _audio()
	if a and a.has_method("sfx"):
		a.sfx(name, pos, vol, pitch)

static func stream(name: String) -> AudioStream:
	var a := _audio()
	if a and a.has_method("stream"):
		return a.stream(name)
	return null

static func _audio() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Audio") if tree else null

static func haptic(ms := 30, amp := 0.4) -> void:
	if Game.settings.get("haptics", true) and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms, amp)

static func time_of_day() -> float:
	var t := town()
	if t and t.has_method("get_time_of_day"):
		return t.get_time_of_day()
	return 0.45

static func is_night() -> bool:
	var t := time_of_day()
	return t < 0.27 or t > 0.77

static func flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

static func flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

static func damp(a: float, b: float, rate: float, delta: float) -> float:
	return lerpf(a, b, 1.0 - exp(-rate * delta))

static func damp_v3(a: Vector3, b: Vector3, rate: float, delta: float) -> Vector3:
	return a.lerp(b, 1.0 - exp(-rate * delta))

static func damp_angle(a: float, b: float, rate: float, delta: float) -> float:
	return lerp_angle(a, b, 1.0 - exp(-rate * delta))

## Unshaded / lit material helpers
static func mat(color: Color, unshaded := false, emission := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = Color(color.r, color.g, color.b)
		m.emission_energy_multiplier = emission
	m.roughness = 0.8
	return m

## Spot dictionaries from the town (safe).
static func spots(kind: String, district := "") -> Array:
	var t := town()
	if t and t.has_method("get_spots"):
		var r = t.get_spots(kind, district)
		return r if r is Array else []
	return []

static func district_at(pos: Vector3) -> String:
	var t := town()
	if t and t.has_method("get_district_at"):
		return t.get_district_at(pos)
	return "square"

static func nearest_road(pos: Vector3) -> Vector3:
	var t := town()
	if t and t.has_method("nearest_road_point"):
		return t.nearest_road_point(pos)
	return pos

static func route(a: Vector3, b: Vector3) -> PackedVector3Array:
	var t := town()
	if t and t.has_method("get_route"):
		var r = t.get_route(a, b)
		if r is PackedVector3Array and r.size() >= 2:
			return r
	return PackedVector3Array([a, b])

static func route_length(r: PackedVector3Array) -> float:
	var l := 0.0
	for i in range(1, r.size()):
		l += r[i].distance_to(r[i - 1])
	return l

static var debug_all_districts := false

static func unlocked_districts() -> Array:
	if debug_all_districts:
		return ["square", "harbor", "farms", "works", "airfield"]
	var out := []
	var ds := Game.table("districts")
	if ds.is_empty():
		for d in ["square", "harbor", "farms", "works", "airfield"]:
			var lv: int = {"square": 1, "harbor": 3, "farms": 6, "works": 9, "airfield": 12}[d]
			if Game.level >= lv:
				out.append(d)
		return out
	for d in ds:
		if Game.is_district_unlocked(d.id):
			out.append(d.id)
	return out
