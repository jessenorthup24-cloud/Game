class_name ErrandProps
extends RefCounted
## Hand-built low-poly props for on-foot errands: the things you carry (boxes, crates of apples,
## flour sacks, hay bales, suitcases...), the places they go (pallets, mailboxes, a little pen), and
## the escaped animals you round up. Everything is built from a few primitive meshes so it reads
## clearly from the follow camera and costs next to nothing.
##
## Every carryable has metas: "size" (Vector3 footprint for stacking), "heavy" (slows you, one at a
## time) and "kind".

const CARDBOARD := Color("#c99a5b")
const KRAFT := Color("#d8a96a")
const TAPE := Color("#f1dfb8")
const WOOD := Color("#b07a45")
const WOOD_DARK := Color("#7d522c")
const STRAW := Color("#e8c15a")
const TWINE := Color("#9c6b2f")
const CANVAS := Color("#efe6d2")
const INK := Color("#2d3142")

static var _mats := {}

static func m(c: Color, rough := 0.85) -> StandardMaterial3D:
	var key := "%s/%.2f" % [c.to_html(), rough]
	if _mats.has(key):
		return _mats[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.roughness = rough
	_mats[key] = mat
	return mat

static func box(parent: Node3D, size: Vector3, pos: Vector3, col: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m(col)
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static func cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, col: Color, rot := Vector3.ZERO, seg := 14) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = m(col)
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static func ball(parent: Node3D, r: float, pos: Vector3, col: Color, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 12
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = m(col)
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	return mi

static func ring_mesh(parent: Node3D, r: float, thick: float, pos: Vector3, col: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = r - thick
	tm.outer_radius = r
	tm.rings = 16
	tm.ring_segments = 6
	mi.mesh = tm
	mi.material_override = m(col)
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

# ------------------------------------------------------------------ carryables
## A carryable errand item. `fill` tints contents (apples, carrots, machine parts...).
static func item(kind: String, fill := "") -> Node3D:
	var root := Node3D.new()
	root.set_meta("kind", kind)
	var heavy := false
	var size := Vector3(0.5, 0.4, 0.4)
	match kind:
		"box":
			size = Vector3(0.5, 0.38, 0.4)
			box(root, size, Vector3(0, size.y / 2, 0), CARDBOARD)
			box(root, Vector3(0.12, 0.012, size.z + 0.004), Vector3(0, size.y + 0.002, 0), TAPE)            # tape over the lid
			box(root, Vector3(0.12, size.y * 0.45, 0.012), Vector3(0, size.y * 0.78, size.z / 2 + 0.002), TAPE)
			box(root, Vector3(0.18, 0.11, 0.008), Vector3(0.12, size.y * 0.4, size.z / 2 + 0.004), Color("#fffaf0"))   # shipping label
			box(root, Vector3(0.12, 0.012, 0.008), Vector3(0.12, size.y * 0.4, size.z / 2 + 0.009), INK)
			box(root, Vector3(0.008, 0.1, 0.1), Vector3(size.x / 2 + 0.004, size.y * 0.55, 0), Color("#e63946"))  # "this way up"
		"parcel":
			size = Vector3(0.42, 0.26, 0.34)
			box(root, size, Vector3(0, size.y / 2, 0), KRAFT)
			box(root, Vector3(size.x + 0.01, size.y + 0.01, 0.025), Vector3(0, size.y / 2, 0), Color("#f6f0e2"))   # string
			box(root, Vector3(0.025, size.y + 0.01, size.z + 0.01), Vector3(0, size.y / 2, 0), Color("#f6f0e2"))
			ball(root, 0.05, Vector3(0, size.y + 0.03, 0), Color("#e63946"), Vector3(1.4, 0.7, 1.0))       # bow
			box(root, Vector3(0.09, 0.07, 0.006), Vector3(0.12, size.y * 0.6, size.z / 2 + 0.004), Color("#4d96ff"))  # stamp
		"crate":
			heavy = true
			size = Vector3(0.56, 0.4, 0.44)
			box(root, Vector3(size.x - 0.06, size.y - 0.04, size.z - 0.06), Vector3(0, size.y / 2, 0), WOOD_DARK)
			for side in [-1.0, 1.0]:
				for k in 3:
					var y := 0.07 + k * 0.13
					box(root, Vector3(size.x, 0.09, 0.03), Vector3(0, y, side * (size.z / 2 - 0.015)), WOOD)
					box(root, Vector3(0.03, 0.09, size.z), Vector3(side * (size.x / 2 - 0.015), y, 0), WOOD)
			for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				box(root, Vector3(0.05, size.y, 0.05), Vector3(c.x * (size.x / 2 - 0.025), size.y / 2, c.y * (size.z / 2 - 0.025)), WOOD)
			var fc: Color = {"apples": Color("#e63946"), "carrots": Color("#ff8c42"), "parts": Color("#9aa5b1"),
				"fish": Color("#a9c6d8"), "veg": Color("#6bbf59")}.get(fill, Color("#e63946"))
			var leaf := Color("#4caf50")
			for i in 6:
				var p := Vector3((i % 3 - 1) * 0.15, size.y - 0.02, (int(i / 3.0) - 0.5) * 0.16)
				if fill == "parts":
					cyl(root, 0.05, 0.05, 0.08, p + Vector3(0, 0.02, 0), fc, Vector3(PI / 2, 0, i * 0.7), 8)
				elif fill == "carrots":
					cyl(root, 0.04, 0.0, 0.2, p + Vector3(0, 0.02, 0), fc, Vector3(PI / 2, 0, i * 0.9), 6)
					box(root, Vector3(0.03, 0.06, 0.03), p + Vector3(0, 0.05, -0.1), leaf)
				else:
					ball(root, 0.075, p + Vector3(0, 0.03, 0), fc)
					if fill == "" or fill == "apples":
						box(root, Vector3(0.012, 0.04, 0.012), p + Vector3(0, 0.11, 0), WOOD_DARK)
		"sack":
			heavy = true
			size = Vector3(0.44, 0.56, 0.36)
			ball(root, 0.24, Vector3(0, 0.22, 0), CANVAS, Vector3(1.0, 0.95, 0.8))
			ball(root, 0.18, Vector3(0, 0.4, 0), CANVAS, Vector3(0.9, 0.8, 0.75))
			cyl(root, 0.05, 0.08, 0.09, Vector3(0, 0.51, 0), CANVAS)
			cyl(root, 0.055, 0.055, 0.025, Vector3(0, 0.49, 0), TWINE)
			ball(root, 0.06, Vector3(0, 0.57, 0), CANVAS, Vector3(1.3, 0.6, 1.0))
			box(root, Vector3(0.18, 0.12, 0.01), Vector3(0, 0.26, 0.19), Color("#4d96ff"))      # flour mill stamp
			ball(root, 0.035, Vector3(0, 0.26, 0.196), Color("#ffc145"))
		"hay":
			heavy = true
			size = Vector3(0.72, 0.42, 0.46)
			box(root, size, Vector3(0, size.y / 2, 0), STRAW)
			box(root, Vector3(size.x - 0.04, size.y - 0.04, size.z + 0.02), Vector3(0, size.y / 2, 0), Color("#f0cf72"))
			for x in [-0.2, 0.2]:
				box(root, Vector3(0.03, size.y + 0.012, size.z + 0.03), Vector3(x, size.y / 2, 0), TWINE)
			for i in 5:
				box(root, Vector3(0.012, 0.09, 0.012), Vector3(-0.3 + i * 0.15, size.y + 0.03, -0.1 + (i % 2) * 0.18), STRAW, Vector3(0.3 * (i % 3 - 1), 0, 0.4))
		"bucket":
			size = Vector3(0.4, 0.36, 0.4)
			cyl(root, 0.2, 0.15, 0.32, Vector3(0, 0.16, 0), Color("#4d96ff"), Vector3.ZERO, 16)
			ring_mesh(root, 0.205, 0.025, Vector3(0, 0.32, 0), Color("#3a7bd5"))
			cyl(root, 0.18, 0.18, 0.02, Vector3(0, 0.28, 0), Color("#5b8fa8"))                     # water
			ring_mesh(root, 0.2, 0.012, Vector3(0, 0.33, 0), Color("#d0d6dc"), Vector3(PI / 2, 0, 0))   # handle
			for i in 2:
				ball(root, 0.06, Vector3(-0.05 + i * 0.09, 0.31, 0.02), Color("#c0d0dc"), Vector3(1.8, 0.6, 0.8))   # fish
		"suitcase":
			size = Vector3(0.58, 0.44, 0.22)
			var col: Color = [Color("#ff6f59"), Color("#6c63ff"), Color("#3aa6a0"), Color("#ffc145")][randi() % 4]
			box(root, Vector3(size.x, size.y - 0.04, size.z), Vector3(0, size.y / 2, 0), col)
			box(root, Vector3(size.x - 0.04, size.y, size.z - 0.04), Vector3(0, size.y / 2, 0), col)
			box(root, Vector3(size.x + 0.006, 0.025, size.z + 0.006), Vector3(0, size.y * 0.5, 0), col.darkened(0.25))   # zip line
			for x in [-0.16, 0.16]:
				box(root, Vector3(0.05, size.y + 0.006, size.z + 0.01), Vector3(x, size.y / 2, 0), Color("#5b4636"))   # straps
			box(root, Vector3(0.16, 0.03, 0.04), Vector3(0, size.y + 0.05, 0), INK)            # handle
			for x in [-0.07, 0.07]:
				box(root, Vector3(0.025, 0.05, 0.035), Vector3(x, size.y + 0.02, 0), INK)
			box(root, Vector3(0.1, 0.08, 0.006), Vector3(0.07, 0.15, size.z / 2 + 0.006), Color("#fffaf0"), Vector3(0, 0, 0.25))   # travel sticker
		"toolbox":
			heavy = true
			size = Vector3(0.54, 0.3, 0.26)
			box(root, Vector3(size.x, 0.18, size.z), Vector3(0, 0.09, 0), Color("#e63946"))
			box(root, Vector3(size.x + 0.01, 0.06, size.z + 0.01), Vector3(0, 0.21, 0), Color("#c42b38"))
			box(root, Vector3(0.3, 0.03, 0.04), Vector3(0, 0.33, 0), INK)
			for x in [-0.14, 0.14]:
				box(root, Vector3(0.03, 0.09, 0.03), Vector3(x, 0.28, 0), Color("#9aa5b1"))
			box(root, Vector3(0.05, 0.04, 0.01), Vector3(0, 0.18, size.z / 2 + 0.006), Color("#ffc145"))   # latch
		"letters":
			size = Vector3(0.3, 0.12, 0.22)
			for i in 4:
				box(root, Vector3(0.26, 0.022, 0.17), Vector3(0, 0.015 + i * 0.026, 0), [Color("#fffaf0"), Color("#ffe8d6"), Color("#e8f1ff")][i % 3], Vector3(0, (i - 1.5) * 0.12, 0))
			box(root, Vector3(0.03, 0.12, 0.2), Vector3(0, 0.06, 0), Color("#e63946"))           # rubber band
		"flowers":
			size = Vector3(0.3, 0.5, 0.3)
			cyl(root, 0.13, 0.03, 0.3, Vector3(0, 0.15, 0), Color("#f6efe2"), Vector3.ZERO, 10)   # paper cone
			var cols := [Color("#ff6f9c"), Color("#ffc145"), Color("#b388ff"), Color("#ff6f59"), Color("#ffffff")]
			for i in 7:
				var a := i * TAU / 7.0
				var r := 0.0 if i == 0 else 0.07
				ball(root, 0.055, Vector3(cos(a) * r, 0.34 + (0.04 if i == 0 else 0.0), sin(a) * r), cols[i % cols.size()])
			for i in 3:
				box(root, Vector3(0.05, 0.015, 0.09), Vector3(-0.08 + i * 0.08, 0.3, 0.06), Color("#4caf50"), Vector3(0.4, i, 0))
		"lunch":
			size = Vector3(0.36, 0.24, 0.24)
			box(root, Vector3(size.x, 0.16, size.z), Vector3(0, 0.08, 0), Color("#3aa6a0"))
			box(root, Vector3(size.x + 0.01, 0.04, size.z + 0.01), Vector3(0, 0.18, 0), Color("#ffc145"))
			box(root, Vector3(0.14, 0.03, 0.04), Vector3(0, 0.23, 0), INK)
		_:
			box(root, size, Vector3(0, size.y / 2, 0), CARDBOARD)
	root.set_meta("size", size)
	root.set_meta("heavy", heavy)
	_no_shadow_details(root)
	return root

## Tiny trim pieces don't need to cast shadows (keeps the shadow pass cheap on phones).
static func _no_shadow_details(root: Node3D) -> void:
	for c in root.get_children():
		if c is MeshInstance3D:
			var aabb: AABB = (c as MeshInstance3D).get_aabb()
			if aabb.size.length() < 0.25:
				(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ------------------------------------------------------------------ places
## A wooden pallet (1.2 x 1.0), the base of a delivery pile or a doorway drop-off.
static func pallet() -> Node3D:
	var root := Node3D.new()
	for x in [-0.5, 0.0, 0.5]:
		box(root, Vector3(0.12, 0.1, 1.0), Vector3(x, 0.05, 0), WOOD_DARK)
	for i in 5:
		box(root, Vector3(1.2, 0.03, 0.16), Vector3(0, 0.115, -0.4 + i * 0.2), WOOD)
	root.set_meta("top", 0.13)
	return root

## Roadside mailbox with a red flag that pops up when the post arrives.
static func mailbox() -> Node3D:
	var root := Node3D.new()
	box(root, Vector3(0.1, 1.0, 0.1), Vector3(0, 0.5, 0), WOOD)
	box(root, Vector3(0.32, 0.26, 0.5), Vector3(0, 1.13, 0), Color("#3aa6a0"))
	cyl(root, 0.16, 0.16, 0.5, Vector3(0, 1.26, 0), Color("#3aa6a0"), Vector3(PI / 2, 0, 0), 12)
	box(root, Vector3(0.28, 0.24, 0.02), Vector3(0, 1.16, 0.255), Color("#2b8a85"))       # door
	var flag := Node3D.new()
	flag.name = "Flag"
	flag.position = Vector3(0.18, 1.1, -0.1)
	root.add_child(flag)
	box(flag, Vector3(0.02, 0.32, 0.03), Vector3(0, 0.16, 0), Color("#d0d6dc"))
	box(flag, Vector3(0.02, 0.1, 0.14), Vector3(0, 0.28, 0.07), Color("#e63946"))
	flag.rotation.x = -PI / 2      # down = waiting
	return root

## A little straw-floored pen (open on +Z) for rounding up animals. Size ~3.2 m.
static func pen(half := 1.6) -> Node3D:
	var root := Node3D.new()
	var floor_mi := box(root, Vector3(half * 2, 0.03, half * 2), Vector3(0, 0.015, 0), Color("#e9cf7c"))
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var posts := []
	for i in 5:
		var t := -half + i * half / 2.0
		posts.append(Vector3(t, 0, -half))
		posts.append(Vector3(-half, 0, t))
		posts.append(Vector3(half, 0, t))
	for i in [0, 1, 3, 4]:
		posts.append(Vector3(-half + i * half / 2.0, 0, half))
	for p in posts:
		box(root, Vector3(0.1, 0.8, 0.1), p + Vector3(0, 0.4, 0), WOOD_DARK)
	for y in [0.3, 0.62]:
		box(root, Vector3(half * 2, 0.07, 0.05), Vector3(0, y, -half), WOOD)
		box(root, Vector3(0.05, 0.07, half * 2), Vector3(-half, y, 0), WOOD)
		box(root, Vector3(0.05, 0.07, half * 2), Vector3(half, y, 0), WOOD)
		box(root, Vector3(half * 0.6, 0.07, 0.05), Vector3(-half * 0.7, y, half), WOOD)
		box(root, Vector3(half * 0.6, 0.07, 0.05), Vector3(half * 0.7, y, half), WOOD)
	# a water trough and a feed sack so it reads as "home"
	box(root, Vector3(0.7, 0.18, 0.28), Vector3(-half * 0.45, 0.12, -half * 0.65), WOOD)
	box(root, Vector3(0.6, 0.02, 0.2), Vector3(-half * 0.45, 0.2, -half * 0.65), Color("#5b8fa8"))
	ball(root, 0.2, Vector3(half * 0.6, 0.2, -half * 0.6), CANVAS, Vector3(1, 1.1, 0.8))
	return root

# ------------------------------------------------------------------ animals
## Escaped critters for round-ups. Returns the visual (the errand wraps it in a body).
static func animal(kind: String) -> Node3D:
	var root := Node3D.new()
	var bodyn := Node3D.new()
	bodyn.name = "Body"
	root.add_child(bodyn)
	match kind:
		"duckling":
			var y := Color("#ffd84d")
			ball(bodyn, 0.13, Vector3(0, 0.16, 0), y, Vector3(1.0, 0.85, 1.25))
			ball(bodyn, 0.09, Vector3(0, 0.3, -0.12), y)
			box(bodyn, Vector3(0.08, 0.025, 0.08), Vector3(0, 0.29, -0.22), Color("#ff8c42"))
			ball(bodyn, 0.018, Vector3(0.05, 0.33, -0.19), INK)
			ball(bodyn, 0.018, Vector3(-0.05, 0.33, -0.19), INK)
			ball(bodyn, 0.05, Vector3(0, 0.2, 0.15), y, Vector3(1, 0.6, 1))
			for x in [-0.05, 0.05]:
				box(bodyn, Vector3(0.06, 0.02, 0.08), Vector3(x, 0.01, -0.02), Color("#ff8c42"))
			root.set_meta("size", Vector3(0.3, 0.4, 0.4))
		"piglet":
			var p := Color("#ffb3c1")
			ball(bodyn, 0.24, Vector3(0, 0.3, 0), p, Vector3(1.0, 0.88, 1.35))
			ball(bodyn, 0.16, Vector3(0, 0.36, -0.3), p)
			cyl(bodyn, 0.07, 0.07, 0.06, Vector3(0, 0.34, -0.45), Color("#ff8fa3"), Vector3(PI / 2, 0, 0), 10)
			for x in [-0.025, 0.025]:
				ball(bodyn, 0.015, Vector3(x, 0.34, -0.48), Color("#c45c74"))
			for x in [-0.07, 0.07]:
				ball(bodyn, 0.022, Vector3(x, 0.42, -0.43), INK)
				box(bodyn, Vector3(0.08, 0.1, 0.03), Vector3(x * 1.5, 0.52, -0.28), Color("#ff8fa3"), Vector3(-0.4, 0, x * 4.0))
			for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				cyl(bodyn, 0.05, 0.045, 0.14, Vector3(c.x * 0.12, 0.07, c.y * 0.18), Color("#ff9fb3"), Vector3.ZERO, 8)
			ring_mesh(bodyn, 0.05, 0.015, Vector3(0, 0.38, 0.33), Color("#ff8fa3"), Vector3(0, PI / 2, 0))
			root.set_meta("size", Vector3(0.5, 0.6, 0.8))
		_:   # chicken
			var w := Color("#fbf7ee")
			ball(bodyn, 0.2, Vector3(0, 0.32, 0.02), w, Vector3(1.0, 0.95, 1.25))
			ball(bodyn, 0.11, Vector3(0, 0.55, -0.16), w)
			for i in 3:
				box(bodyn, Vector3(0.025, 0.06, 0.04), Vector3(0, 0.67, -0.2 + i * 0.045), Color("#e63946"))   # comb
			cyl(bodyn, 0.0, 0.04, 0.09, Vector3(0, 0.54, -0.29), Color("#ffa630"), Vector3(-PI / 2, 0, 0), 6)  # beak
			ball(bodyn, 0.03, Vector3(0, 0.48, -0.25), Color("#e63946"))                                       # wattle
			for x in [-0.07, 0.07]:
				ball(bodyn, 0.02, Vector3(x, 0.58, -0.24), INK)
				ball(bodyn, 0.1, Vector3(x * 2.4, 0.33, 0.04), Color("#efe7d6"), Vector3(0.35, 0.8, 1.1))      # wings
			for i in 3:
				box(bodyn, Vector3(0.05, 0.16, 0.04), Vector3(-0.05 + i * 0.05, 0.48, 0.24), w, Vector3(-0.5, 0, (i - 1) * 0.3))   # tail
			for x in [-0.06, 0.06]:
				cyl(bodyn, 0.015, 0.015, 0.16, Vector3(x, 0.08, 0), Color("#ffa630"), Vector3.ZERO, 6)
				box(bodyn, Vector3(0.07, 0.015, 0.08), Vector3(x, 0.01, -0.02), Color("#ffa630"))
			root.set_meta("size", Vector3(0.4, 0.7, 0.5))
	_no_shadow_details(bodyn)
	return root

# ------------------------------------------------------------------ wood runs
const BARK := Color("#8a5a35")
const BARK_DARK := Color("#6b4426")
const HEARTWOOD := Color("#e8c48c")

## A tree you're allowed to fell: a trunk under a few chunky canopy tiers, with a bright ribbon tied
## round it (the woodsman's mark). Children: "Pivot" (everything that falls), "Stump", "Ribbon".
static func chop_tree(kind := "pine") -> Node3D:
	var root := Node3D.new()
	var pivot := Node3D.new()
	pivot.name = "Pivot"
	root.add_child(pivot)
	var h := randf_range(3.6, 4.6)
	cyl(pivot, 0.2, 0.27, h * 0.55, Vector3(0, 0.35 + h * 0.275, 0), BARK, Vector3.ZERO, 8)
	if kind == "round":
		var leaf: Color = [Color("#5aa548"), Color("#6bb252"), Color("#4f9a4a")][randi() % 3]
		ball(pivot, 1.25, Vector3(0, h * 0.72, 0), leaf, Vector3(1.0, 0.9, 1.0))
		ball(pivot, 0.85, Vector3(0.55, h * 0.82, 0.3), leaf.lightened(0.08))
		ball(pivot, 0.8, Vector3(-0.5, h * 0.62, -0.35), leaf.darkened(0.06))
	else:
		var leaf: Color = [Color("#3f8f5a"), Color("#4a9a62"), Color("#367f52")][randi() % 3]
		for i in 3:
			var r := 1.35 - i * 0.33
			cyl(pivot, 0.05, r, 1.3, Vector3(0, h * 0.45 + i * 0.75, 0), leaf.lightened(i * 0.05), Vector3.ZERO, 8)
	var stump := cyl(root, 0.24, 0.28, 0.35, Vector3(0, 0.175, 0), BARK_DARK, Vector3.ZERO, 8)
	stump.name = "Stump"
	cyl(stump, 0.2, 0.2, 0.02, Vector3(0, 0.176, 0), HEARTWOOD, Vector3.ZERO, 8)
	var ribbon := cyl(pivot, 0.235, 0.235, 0.14, Vector3(0, 1.25, 0), Color("#ffc145"), Vector3.ZERO, 8)
	ribbon.name = "Ribbon"
	box(pivot, Vector3(0.06, 0.3, 0.02), Vector3(0.12, 1.1, 0.23), Color("#ffc145"), Vector3(0, 0, 0.3))   # loose end
	return root

## One log, lying along X (carryable; meta like item()).
static func log_item() -> Node3D:
	var root := Node3D.new()
	root.set_meta("kind", "log")
	var len_ := randf_range(0.85, 1.0)
	var r := randf_range(0.14, 0.17)
	cyl(root, r, r, len_, Vector3(0, r, 0), BARK, Vector3(0, 0, PI / 2), 8)
	for sx in [-1.0, 1.0]:
		cyl(root, r * 0.85, r * 0.85, 0.02, Vector3(sx * len_ * 0.5, r, 0), HEARTWOOD, Vector3(0, 0, PI / 2), 8)
		cyl(root, r * 0.35, r * 0.35, 0.025, Vector3(sx * len_ * 0.5, r, 0), Color("#c99a5b"), Vector3(0, 0, PI / 2), 6)
	root.set_meta("size", Vector3(len_, r * 2.0, r * 2.0))
	root.set_meta("heavy", false)
	_no_shadow_details(root)
	return root

## A woodpile rack by the giver's door: logs lie across it along X.
static func log_rack() -> Node3D:
	var root := Node3D.new()
	for x in [-0.42, 0.42]:
		box(root, Vector3(0.1, 0.1, 1.5), Vector3(x, 0.05, 0), WOOD_DARK)
		for z in [-0.75, 0.75]:
			box(root, Vector3(0.09, 1.0, 0.09), Vector3(x, 0.5, z), WOOD_DARK)
	box(root, Vector3(1.0, 0.06, 0.12), Vector3(0, 1.0, -0.75), WOOD)
	box(root, Vector3(1.0, 0.06, 0.12), Vector3(0, 1.0, 0.75), WOOD)
	root.set_meta("top", 0.1)
	return root

## Wood chips flying off the trunk.
static func chips(parent: Node, pos: Vector3, dir: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 14
	p.lifetime = 0.7
	p.explosiveness = 1.0
	var bm := BoxMesh.new()
	bm.size = Vector3(0.07, 0.03, 0.05)
	p.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = HEARTWOOD
	bm.material = mat
	p.direction = dir + Vector3.UP * 0.6
	p.spread = 45.0
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 4.5
	p.gravity = Vector3(0, -12, 0)
	p.angular_velocity_min = -720
	p.angular_velocity_max = 720
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	parent.get_tree().create_timer(1.2).timeout.connect(p.queue_free)
