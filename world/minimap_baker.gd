class_name MinimapBaker
extends RefCounted
## Draws a stylised top-down map of the town (water, sand, grass by district, roads, buildings, sites).
## Pixel (0,0) = world (-260,-260); size covers TownWorld.MINIMAP_RECT.

## Draws at `supersample` times the size and shrinks it, for smooth edges on the big map.
static func bake(town: TownWorld, px: int = 1024, supersample := 2) -> Image:
	px *= supersample
	var rect: Rect2 = TownWorld.MINIMAP_RECT
	var s := px / rect.size.x
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var grass := {"square": Color("#a9d98c"), "harbor": Color("#a6dba0"), "farms": Color("#c5dc8a"),
		"works": Color("#c9cfa0"), "airfield": Color("#a8dcab")}
	for y in px:
		for x in px:
			var wx := rect.position.x + (x + 0.5) / s
			var wz := rect.position.y + (y + 0.5) / s
			var c: Color
			var cz := TownWorld.coast_z(wx)
			if wz > cz:
				c = Color("#7fcfe0").lerp(Color("#5bb3d4"), clampf((wz - cz) / 40.0, 0, 1))
			elif wz > cz - 28.0:
				c = Color("#f6e3b4")
			elif abs(wx) > 252 or wz < -252:
				c = Color("#8fc27a")
			else:
				c = grass[town.get_district_at(Vector3(wx, 0, wz))]
			img.set_pixel(x, y, c)
	# sites (soft footprints)
	for id in town.sites:
		var st: Dictionary = town.sites[id]
		var fp: Vector2 = st.footprint
		_fill_rect_world(img, rect, s, Vector2(st.pos.x, st.pos.z), fp, st.yaw, Color("#ffd08a"))
	# buildings
	for l in town.lots:
		_fill_rect_world(img, rect, s, l.pos, l.size - Vector2(2, 2), l.yaw, Color("#fff4e0"))
	# roads: every outline first, then every surface, so crossings join up cleanly
	for top in [false, true]:
		for e in TownLayout.EDGES:
			var pier: bool = e[2] == "pier"
			var w: float = TownLayout.ROAD_WIDTH[e[2]] + (2.0 if not pier else 0.0)
			var col := Color("#c79a6b") if pier else Color("#ffffff")
			if not top:
				w += 3.0
				col = Color("#8a6a4a") if pier else Color("#7d8593")
			_line(img, rect, s, TownLayout.NODES[e[0]], TownLayout.NODES[e[1]], w, col)
	if supersample > 1:
		img.resize(px / supersample, px / supersample, Image.INTERPOLATE_LANCZOS)
	return img

static func _to_px(rect: Rect2, s: float, p: Vector2) -> Vector2:
	return (p - rect.position) * s

static func _line(img: Image, rect: Rect2, s: float, a: Vector2, b: Vector2, w: float, c: Color) -> void:
	var pa := _to_px(rect, s, a)
	var pb := _to_px(rect, s, b)
	var r := w * s * 0.5
	var lo := pa.min(pb) - Vector2(r + 1, r + 1)
	var hi := pa.max(pb) + Vector2(r + 1, r + 1)
	for y in range(maxi(0, int(lo.y)), mini(img.get_height(), int(hi.y) + 1)):
		for x in range(maxi(0, int(lo.x)), mini(img.get_width(), int(hi.x) + 1)):
			var p := Vector2(x + 0.5, y + 0.5)
			if Geometry2D.get_closest_point_to_segment(p, pa, pb).distance_squared_to(p) <= r * r:
				img.set_pixel(x, y, c)

static func _fill_rect_world(img: Image, rect: Rect2, s: float, center: Vector2, size: Vector2, yaw: float, c: Color) -> void:
	var cp := _to_px(rect, s, center)
	var half := size * s * 0.5
	var rad := half.length() + 1
	var ca := cos(yaw); var sa := sin(yaw)
	for y in range(int(cp.y - rad), int(cp.y + rad) + 1):
		for x in range(int(cp.x - rad), int(cp.x + rad) + 1):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var d := Vector2(x + 0.5, y + 0.5) - cp
			# rotate into local space (world yaw rotates around +Y: x' = x cos + z sin)
			var lx := d.x * ca - d.y * sa
			var lz := d.x * sa + d.y * ca
			if abs(lx) <= half.x and abs(lz) <= half.y:
				img.set_pixel(x, y, c.lerp(Color("#2d3142"), 0.06 if (abs(lx) > half.x - 1 or abs(lz) > half.y - 1) else 0.0))
