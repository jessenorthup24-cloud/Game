class_name Gear
extends RefCounted
## Things you borrow from townsfolk on foot: the axe for wood runs, and each district's foam blaster
## for defend-the-house quests. Blasters auto-aim at the nearest zombie in range and fire on their
## own; they differ in rate, damage, reach and pattern:
##   popper   - quick little pistol                         (Town Square)
##   splash   - three-dart spread, short range              (Harbor)
##   longshot - slow, hard-hitting, long reach, pierces     (Farms)
##   repeater - fast stream of light darts                  (Works)
##   bazooka  - slow foam rocket that bursts on a group     (Airfield)

const DIR := "res://assets/weapons/"

const BLASTERS := {
	"popper": {"name": "Pocket Popper", "model": "blaster-a", "rate": 3.2, "dmg": 1.0, "range": 13.0, "pellets": 1,
		"spread": 0.03, "speed": 26.0, "splash": 0.0, "pierce": false, "col": Color("#b388ff"), "scale": 0.6, "size": 1.0},
	"splash": {"name": "Splash Cannon", "model": "blaster-b", "rate": 1.5, "dmg": 1.0, "range": 9.5, "pellets": 3,
		"spread": 0.2, "speed": 22.0, "splash": 0.0, "pierce": false, "col": Color("#ff7a4d"), "scale": 0.95, "size": 1.1},
	"longshot": {"name": "Long Dart Rifle", "model": "blaster-e", "rate": 1.1, "dmg": 3.0, "range": 21.0, "pellets": 1,
		"spread": 0.0, "speed": 40.0, "splash": 0.0, "pierce": true, "col": Color("#ffc145"), "scale": 0.55, "size": 1.2},
	"repeater": {"name": "Rivet Repeater", "model": "blaster-p", "rate": 7.0, "dmg": 0.5, "range": 12.0, "pellets": 1,
		"spread": 0.07, "speed": 28.0, "splash": 0.0, "pierce": false, "col": Color("#5ed39a"), "scale": 0.6, "size": 0.9},
	"bazooka": {"name": "Foam Bazooka", "model": "blaster-h", "rate": 0.75, "dmg": 3.0, "range": 15.0, "pellets": 1,
		"spread": 0.0, "speed": 16.0, "splash": 2.8, "pierce": false, "col": Color("#ff5d5d"), "scale": 1.0, "size": 2.2},
}

static var _cache := {}

static func _scene(stem: String) -> PackedScene:
	if not _cache.has(stem):
		_cache[stem] = load(DIR + stem + ".glb")
	return _cache[stem]

static func blaster(id: String) -> Dictionary:
	return BLASTERS.get(id, BLASTERS.popper)

## The held model for a tool id: "axe" or a blaster id. Built in metres, pointing -Z (blade/muzzle
## forward), grip at the origin.
static func tool_model(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Tool"
	var inner: Node3D
	if id == "axe":
		inner = _scene("axe").instantiate()
		# the axe stands on its handle (+Y up, blade +X); hold it by the lower handle
		inner.scale = Vector3.ONE * 0.85
		inner.position = Vector3(0, -0.12, 0)
	else:
		var b := blaster(id)
		inner = _scene(str(b.model)).instantiate()
		inner.scale = Vector3.ONE * float(b.get("scale", 0.6))
	root.add_child(inner)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root

## A foam dart in flight (the kit's dart, big enough to read from the follow camera).
static func dart(col: Color, size := 1.0) -> Node3D:
	var root := Node3D.new()
	var m: Node3D = _scene("bullet-foam-tip").instantiate()
	m.scale = Vector3.ONE * 5.0 * size
	m.rotation.x = -PI / 2        # model stands along +Y; darts fly along -Z
	root.add_child(m)
	# a soft streak behind it so fast darts are visible
	var tr := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.05, 0.7) * size
	tr.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.45)
	tr.material_override = mat
	tr.position = Vector3(0, 0, 0.4) * size
	tr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(tr)
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root
