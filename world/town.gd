class_name TownWorld
extends Node3D
## Sunnyside town. Builds itself procedurally on _ready from TownLayout (deterministic).
## World API (contract, see docs/DESIGN.md). Yaw: rotation about +Y, forward = -Z rotated (yaw 0 = north).

const L := preload("res://world/town_layout.gd")
const MINIMAP_PATH := "res://world/minimap.png"
const MINIMAP_RECT := Rect2(-260, -260, 520, 520)
const DAY_SECONDS := 960.0

@export var build_on_ready := true
@export var time_scale := 1.0           # 0 freezes the clock
@export var start_time := 0.36

var roads: RoadBuilder
var lots: Array = []                    # [{pos:Vector2, yaw, size:Vector2, district, kind, front:Vector3}]
var spots := {}                         # kind -> Array[Dictionary]
var sites := {}                         # id -> {id, district, pos, title, node, before, after, restored}
var unlocked := {}                      # district -> bool
var district_walls := {}                # district -> Node3D
var roadblocks := {}                    # district -> Array[Node3D]
var time_of_day := 0.36

var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var night_materials: Array = []         # ShaderMaterials with "strength" uniform for night glow
var night_lights: Array = []            # OmniLight3D turned on at night
var lamp_mat: StandardMaterial3D
var kit_mat: StandardMaterial3D
var _minimap_tex: Texture2D
var _rng := RandomNumberGenerator.new()
var decor: TownDecor

func _ready() -> void:
	add_to_group("town")
	time_of_day = start_time
	if build_on_ready:
		build()

func build() -> void:
	_rng.seed = 7
	roads = RoadBuilder.new()
	_build_environment()
	var amb := Ambience.new()
	amb.name = "Ambience"
	amb.setup(self)
	add_child(amb)
	_build_terrain()
	_build_roads()
	_build_lots()
	_build_specials()
	_build_sites()
	_build_spots()
	_build_bounds()
	_build_roadblocks()
	decor = TownDecor.new(self)
	decor.build()
	_fix_collectibles()
	_apply_game_state()
	_connect_events()
	set_time_of_day(time_of_day)

func _process(delta: float) -> void:
	if time_scale <= 0.0:
		return
	# Night (and the deep-twilight edges) pass faster so days are mostly sunny / golden hour.
	var night := time_of_day < 0.22 or time_of_day > 0.8
	var speed := (2.6 if night else 1.0) / DAY_SECONDS * 0.82
	set_time_of_day(fmod(time_of_day + delta * speed * time_scale, 1.0))

# =====================================================================
# Public API
# =====================================================================
func get_spawn_transform() -> Transform3D:
	# On the street right in front of the home garage, in the right-hand lane, heading east.
	var s: Dictionary = spots["home_garage"][0]
	var bpos: Vector3 = s.building
	var q := roads.nearest_road_point(bpos)
	return Transform3D(Basis(Vector3.UP, -PI / 2), q + Vector3(0, 0.3, 2.2))

func get_district_at(pos: Vector3) -> String:
	var p := Vector2(pos.x, pos.z)
	if L.DISTRICTS.square.rect.has_point(p):
		return "square"
	for id in ["harbor", "farms", "works", "airfield"]:
		if L.DISTRICTS[id].rect.has_point(p):
			return id
	if p.y > 90:
		return "harbor" if p.x < 110 else "works"
	if p.y < -90:
		return "airfield" if p.x > -110 else "farms"
	return "farms" if p.x < 0 else "works"

func set_district_unlocked(id: String, is_unlocked: bool, animate := false) -> void:
	unlocked[id] = is_unlocked
	if district_walls.has(id):
		var w: Node3D = district_walls[id]
		for c in w.get_children():
			if c is CollisionObject3D:
				(c as CollisionObject3D).process_mode = Node.PROCESS_MODE_INHERIT if not is_unlocked else Node.PROCESS_MODE_DISABLED
				for s in c.get_children():
					if s is CollisionShape3D:
						(s as CollisionShape3D).disabled = is_unlocked
	for rb in roadblocks.get(id, []):
		var n: Node3D = rb
		if is_unlocked and animate and n.visible:
			_pop_away(n)
		else:
			n.visible = not is_unlocked
			_set_collision(n, not is_unlocked)     # only the arch posts are solid

func get_spots(kind: String, district := "") -> Array:
	var arr: Array = spots.get(kind, [])
	if district == "":
		return arr.duplicate()
	return arr.filter(func(s): return s.district == district)

func get_route(from: Vector3, to: Vector3) -> PackedVector3Array:
	return roads.get_route(from, to)

func nearest_road_point(pos: Vector3) -> Vector3:
	return roads.nearest_road_point(pos)

func random_road_point(district := "") -> Vector3:
	var pts := roads.points
	for i in 60:
		var p: Vector3 = pts[_rng.randi() % pts.size()]
		var d := get_district_at(p)
		if district == "" and unlocked.get(d, true):
			return p
		if district != "" and d == district:
			return p
	return pts[0]

func get_road_graph() -> Dictionary:
	return {"points": roads.points, "edges": roads.edges, "lane_offset": 2.2}

func get_restoration_sites() -> Array:
	var out := []
	for id in L.SITES:
		var s: Dictionary = sites[id]
		out.append({"id": id, "district": s.district, "pos": s.pos, "title": s.title, "yaw": s.yaw, "radius": s.radius, "footprint": s.get("footprint", Vector2(12, 12))})
	return out

func set_restored(id: String, restored: bool, animate := false) -> void:
	if not sites.has(id):
		return
	var s: Dictionary = sites[id]
	s.restored = restored
	var before: Node3D = s.before
	var after: Node3D = s.after
	if not animate:
		before.visible = not restored
		after.visible = restored
		_set_collision(before, not restored)
		_set_collision(after, restored)
		return
	_restore_animation(s, restored)

func get_minimap() -> Dictionary:
	if _minimap_tex == null:
		if ResourceLoader.exists(MINIMAP_PATH):
			_minimap_tex = load(MINIMAP_PATH)
		else:
			_minimap_tex = ImageTexture.create_from_image(MinimapBaker.bake(self, 512))
	return {"texture": _minimap_tex, "rect": MINIMAP_RECT}

func set_time_of_day(t: float) -> void:
	time_of_day = fposmod(t, 1.0)
	_apply_lighting()

func get_time_of_day() -> float:
	return time_of_day

## Extra helpers (not part of the strict contract)
func is_night() -> bool:
	return time_of_day < 0.24 or time_of_day > 0.78

func get_district_name(id: String) -> String:
	return L.DISTRICTS.get(id, {}).get("name", id)

# =====================================================================
# Environment & lighting
# =====================================================================
func _build_environment() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_curve = 0.12
	sky_mat.ground_curve = 0.05
	sky_mat.sun_angle_max = 20.0
	sky_mat.sun_curve = 0.1
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_strength = 0.9
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 70.0
	env.fog_depth_end = 380.0
	env.fog_depth_curve = 1.3
	env.fog_density = 1.0
	env.fog_sky_affect = 0.3
	env.fog_aerial_perspective = 0.35      # distant hills pick up the sky colour
	env.fog_sun_scatter = 0.18             # a warm haze glows where you look toward the sun
	env.fog_height = 1.2                   # a thin ground mist that thickens at dawn, dusk and night
	env.fog_height_density = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.18
	env.adjustment_contrast = 1.07
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 70.0
	sun.directional_shadow_fade_start = 0.85
	# low biases: with high ones the shadows detach from walls and fences and buildings look like
	# they float above the lawn (peter-panning)
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 0.6
	add_child(sun)
	kit_mat = load("res://assets/props/kit_mat.tres")
	lamp_mat = StandardMaterial3D.new()
	lamp_mat.albedo_color = Color(1.0, 0.93, 0.75)
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(1.0, 0.78, 0.45)

# keyframes: t, sky_top, horizon, sun color, sun energy, ambient energy, fog color
const KEYS := [
	[0.00, Color("#141c3a"), Color("#2b3560"), Color("#a8b8ff"), 0.24, 0.58, Color("#2a3460")],
	[0.20, Color("#1c2650"), Color("#4a4f80"), Color("#a8b8ff"), 0.24, 0.6, Color("#343a6c")],
	[0.25, Color("#6c86c9"), Color("#ffb38a"), Color("#ffb070"), 0.45, 0.55, Color("#e9b49a")],
	[0.31, Color("#7fb6e6"), Color("#ffd9b0"), Color("#ffd8a8"), 1.05, 0.8, Color("#f2d6c0")],
	[0.40, Color("#6fb4e8"), Color("#cfe9f5"), Color("#fff3e0"), 1.25, 0.95, Color("#d6ecf5")],
	[0.60, Color("#6fb4e8"), Color("#cfe9f5"), Color("#fff1da"), 1.25, 0.95, Color("#d6ecf5")],
	[0.69, Color("#80aee0"), Color("#ffd6a6"), Color("#ffcf8a"), 1.1, 0.85, Color("#f3d2b0")],
	[0.75, Color("#5d6fb5"), Color("#ff9e6b"), Color("#ff9a5a"), 0.55, 0.6, Color("#e59a7f")],
	[0.80, Color("#1f2a5a"), Color("#5a4f84"), Color("#a8b8ff"), 0.26, 0.6, Color("#40407a")],
	[1.00, Color("#141c3a"), Color("#2b3560"), Color("#a8b8ff"), 0.24, 0.58, Color("#2a3460")],
]

func _sample(t: float) -> Array:
	for i in KEYS.size() - 1:
		var a: Array = KEYS[i]
		var b: Array = KEYS[i + 1]
		if t >= a[0] and t <= b[0]:
			var f: float = (t - a[0]) / max(0.0001, b[0] - a[0])
			f = f * f * (3.0 - 2.0 * f)
			var out := [t]
			for k in range(1, a.size()):
				if a[k] is Color:
					out.append((a[k] as Color).lerp(b[k], f))
				else:
					out.append(lerpf(a[k], b[k], f))
			return out
	return KEYS[0]

func _apply_lighting() -> void:
	if sun == null:
		return
	var t := time_of_day
	var k := _sample(t)
	var day_angle := (t - 0.25) * TAU          # 0 at sunrise, PI at sunset
	var elev := sin(day_angle)
	var is_day := elev > -0.05
	# Sun (or moon at night) direction: arcs from east to west, tilted south so shadows fall north-west-ish.
	var az := lerpf(-70.0, 250.0, clampf(fposmod(t - 0.2, 1.0) / 0.6, 0.0, 1.0)) if is_day else 200.0
	var pitch := -clampf(rad_to_deg(asin(clampf(elev, 0.0, 1.0))), 14.0, 62.0) if is_day else -48.0
	sun.rotation_degrees = Vector3(pitch, az, 0)
	sun.light_color = k[3]
	sun.light_energy = k[4]
	sky_mat.sky_top_color = k[1]
	sky_mat.sky_horizon_color = k[2]
	sky_mat.ground_horizon_color = k[2]
	sky_mat.ground_bottom_color = (k[1] as Color).darkened(0.3)
	sky_mat.sun_angle_max = 18.0
	env.ambient_light_color = (k[1] as Color).lerp(Color(1.0, 0.95, 0.9), 0.55)
	env.ambient_light_energy = k[5] * 0.9
	env.fog_light_color = k[6]
	var night := 1.0 - smoothstep(0.0, 0.12, elev + 0.06)
	var dusk: float = clampf(1.0 - abs(elev) * 4.0, 0.0, 1.0)
	for m in night_materials:
		(m as ShaderMaterial).set_shader_parameter("strength", night * 0.9)
	lamp_mat.emission_energy_multiplier = 0.2 + night * 3.0
	for l in night_lights:
		if is_instance_valid(l):
			(l as Light3D).light_energy = night * 2.5
	if kit_mat:
		kit_mat.emission_energy_multiplier = 0.25 + night * 1.6 + dusk * 0.3
	env.glow_intensity = 0.4 + night * 0.4
	# Atmosphere: hazier and closer at dawn/dusk and at night, crisp at midday; low mist in the
	# hollows at dawn. The zombie mood (_apply_spooky) builds on top of these.
	var dawn := clampf(1.0 - absf(t - 0.27) / 0.06, 0.0, 1.0)
	var haze := maxf(dusk, night * 0.6)
	env.fog_depth_begin = lerpf(70.0, 38.0, haze)
	env.fog_depth_end = lerpf(380.0, 240.0, haze)
	env.fog_height_density = dawn * 0.05 + night * 0.02
	env.fog_sun_scatter = 0.12 + dusk * 0.35
	sun.shadow_blur = lerpf(1.5, 2.6, dusk)          # long low-sun shadows go soft
	env.glow_bloom = 0.04 + dusk * 0.06
	if spooky > 0.0:
		_apply_spooky()

## 0..1: the zombie-event mood (DefendJob eases it in and out): thick low fog, a sickly green glow
## over the sun, sky and shadows.
var spooky := 0.0
func set_spooky(v: float) -> void:
	spooky = clampf(v, 0.0, 1.0)
	_apply_lighting()

func _apply_spooky() -> void:
	var g := spooky
	var green := Color(0.55, 1.0, 0.55)
	sun.light_color = sun.light_color.lerp(green, g * 0.5)
	sun.light_energy = lerpf(sun.light_energy, 0.7, g)
	env.ambient_light_color = env.ambient_light_color.lerp(Color(0.5, 0.85, 0.55), g * 0.45)
	env.fog_light_color = env.fog_light_color.lerp(Color(0.42, 0.62, 0.45), g)
	sky_mat.sky_top_color = sky_mat.sky_top_color.lerp(Color(0.2, 0.32, 0.25), g)
	sky_mat.sky_horizon_color = sky_mat.sky_horizon_color.lerp(Color(0.5, 0.75, 0.5), g)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	env.fog_depth_begin = lerpf(env.fog_depth_begin, 16.0, g)
	env.fog_depth_end = lerpf(env.fog_depth_end, 110.0, g)
	env.fog_height_density = lerpf(env.fog_height_density, 0.08, g)
	env.fog_sun_scatter = lerpf(env.fog_sun_scatter, 0.0, g)
	env.glow_intensity = lerpf(env.glow_intensity, 0.9, g)

# =====================================================================
# Terrain & sea
# =====================================================================
static func coast_z(x: float) -> float:
	return 198.0 + 6.0 * sin(x / 37.0) + 2.5 * sin(x / 13.0 + 1.3)

func height_at(x: float, z: float) -> float:
	var h := 0.0
	var c := coast_z(x)
	if z > c - 10.0:
		h -= (z - (c - 10.0)) * 0.09
		h = max(h, -4.5)
	var e: float = max(max(abs(x) - 262.0, -262.0 - z), 0.0)
	if e > 0.0:
		var n := sin(x * 0.045) * 0.5 + sin(z * 0.06 + 1.7) * 0.5 + sin((x + z) * 0.021) * 0.6
		h += e * (0.42 + 0.12 * n) + max(0.0, e - 8.0) * 0.25
		h = min(h, 30.0 + n * 6.0)
	return h

func _ground_color(x: float, z: float) -> Color:
	var grass := Color(0.42, 0.66, 0.27)
	var d := get_district_at(Vector3(x, 0, z))
	match d:
		"farms": grass = Color(0.55, 0.69, 0.26)
		"works": grass = Color(0.52, 0.60, 0.33)
		"airfield": grass = Color(0.43, 0.67, 0.32)
	var c := coast_z(x)
	var sand := Color(0.93, 0.79, 0.52)
	var s := smoothstep(c - 34.0, c - 24.0, z)
	var col := grass.lerp(sand, s)
	if z > c - 2.0:
		col = col.lerp(Color(0.78, 0.70, 0.52), smoothstep(c - 2.0, c + 6.0, z))
	var e: float = max(max(abs(x) - 262.0, -262.0 - z), 0.0)
	if e > 0.0:
		col = col.lerp(Color(0.33, 0.55, 0.28), clampf(e / 20.0, 0.0, 1.0))
	return col

func _build_terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := 5.0
	var x0 := -330.0; var x1 := 330.0; var z0 := -330.0; var z1 := 300.0
	var nx := int((x1 - x0) / step); var nz := int((z1 - z0) / step)
	for iz in nz + 1:
		for ix in nx + 1:
			var x := x0 + ix * step
			var z := z0 + iz * step
			st.set_color(_ground_color(x, z))
			st.add_vertex(Vector3(x, height_at(x, z), z))
	for iz in nz:
		for ix in nx:
			var a := iz * (nx + 1) + ix
			var b := a + 1
			var c := a + nx + 1
			var d := c + 1
			st.add_index(a); st.add_index(b); st.add_index(c)
			st.add_index(b); st.add_index(d); st.add_index(c)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = load("res://world/shaders/ground.gdshader")
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# flat collision for the playable land
	var body := StaticBody3D.new()
	body.name = "GroundBody"
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(560, 2, 500)
	cs.shape = box
	cs.position = Vector3(0, -1, -20)
	body.add_child(cs)
	add_child(body)
	# sea
	var sea := MeshInstance3D.new()
	sea.name = "Sea"
	var pm := PlaneMesh.new()
	pm.size = Vector2(900, 260)
	pm.subdivide_width = 90
	pm.subdivide_depth = 26
	sea.mesh = pm
	sea.position = Vector3(0, L.WATER_Y, 300)
	var wm := ShaderMaterial.new()
	wm.shader = load("res://world/shaders/water.gdshader")
	sea.material_override = wm
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)

# =====================================================================
# Roads
# =====================================================================
func _build_roads() -> void:
	var rm := ShaderMaterial.new(); rm.shader = load("res://world/shaders/road.gdshader")
	var wm := ShaderMaterial.new(); wm.shader = load("res://world/shaders/sidewalk.gdshader")
	var pm := ShaderMaterial.new(); pm.shader = load("res://world/shaders/sidewalk.gdshader")
	var node := Node3D.new(); node.name = "Roads"; add_child(node)
	for mi in roads.build_meshes(rm, wm, pm):
		node.add_child(mi)

# =====================================================================
# Lots (building plots) along roads
# =====================================================================
## Where a restoration site actually goes: the layout's spot, nudged off any road its footprint
## would hang over (and, failing that, a slightly smaller footprint). Cached; every user of a site's
## position goes through here so lots, spots and the site itself agree.
var _site_cache := {}
func site_place(id: String) -> Array:
	if _site_cache.has(id):
		return _site_cache[id]
	var s = L.SITES[id]
	var p: Vector2 = s[1]
	var yaw: float = s[2]
	var fp: Vector2 = s[4]
	for shrink in 4:
		for it in 40:
			var push := Vector2.ZERO
			var bad := 0
			for ix in 7:
				for iz in 7:
					var lp := Vector2((ix / 6.0 - 0.5) * fp.x, (iz / 6.0 - 0.5) * fp.y)
					var q: Vector2 = p + lp.rotated(-yaw)
					var d: float = roads.distance_to_road(q)
					if d < 1.0:
						bad += 1
						var rp: Vector3 = roads.nearest_road_point(Vector3(q.x, 0, q.y))
						var away := q - Vector2(rp.x, rp.z)
						push += away.normalized() * (1.0 - d) if away.length() > 0.01 else (p - q).normalized()
			if bad == 0:
				_site_cache[id] = [p, fp]
				return _site_cache[id]
			p += push.normalized() * 0.5
		fp *= 0.9
		p = s[1]
	_site_cache[id] = [p, fp]
	return _site_cache[id]

func _blocked_rects() -> Array:
	var r := []
	for id in L.SITES:
		var sp: Array = site_place(id)
		var fp: Vector2 = sp[1]
		var sz: float = max(fp.x, fp.y) + 4.0
		r.append(Rect2(sp[0] - Vector2(sz, sz) * 0.5, Vector2(sz, sz)))
	for k in L.SPECIAL:
		for e in L.SPECIAL[k]:
			r.append(Rect2(e[0] - Vector2(20, 20) * 0.5, Vector2(20, 20)))
	r.append(Rect2(-35, -30, 70, 60))      # plaza
	var mp: Vector2 = L.MANSION.pos
	var ms: Vector2 = L.MANSION.size
	r.append(Rect2(mp - ms * 0.5 - Vector2(3, 3), ms + Vector2(6, 6)))   # mansion plot
	r.append(Rect2(-90, -255, 330, 105))   # runway + loop interior
	return r

func _rect_free(rect: Rect2, blocked: Array) -> bool:
	for b in blocked:
		if (b as Rect2).intersects(rect):
			return false
	return true

func _build_lots() -> void:
	var blocked := _blocked_rects()
	for e in L.EDGES:
		var kind: String = e[2]
		if kind == "pier" or kind == "loop":
			continue
		var a: Vector2 = L.NODES[e[0]]
		var b: Vector2 = L.NODES[e[1]]
		var dir := (b - a).normalized()
		var len := a.distance_to(b)
		var side := Vector2(-dir.y, dir.x)
		var w: float = L.ROAD_WIDTH[kind] * 0.5 + (L.SIDEWALK if kind == "town" else 2.0)
		for sg in [-1.0, 1.0]:
			var t := 14.0
			while t < len - 14.0:
				var d0 := get_district_at(Vector3(a.x + dir.x * t, 0, a.y + dir.y * t))
				var size := _lot_size(d0)
				var center: Vector2 = a + dir * (t + size.x * 0.5) + side * sg * (w + 1.5 + size.y * 0.5)
				var yaw := atan2(side.x * sg, side.y * sg)   # building faces the road (forward = toward road)
				var rect := Rect2(center - Vector2(1, 1) * max(size.x, size.y) * 0.5, Vector2(1, 1) * max(size.x, size.y))
				var dist := roads.distance_to_road(center)
				var ok: bool = dist > max(size.x, size.y) * 0.5 + 1.0 and center.y < coast_z(center.x) - 40.0
				ok = ok and abs(center.x) < 245 and center.y > -245
				if ok and _rect_free(rect, blocked):
					var d := get_district_at(Vector3(center.x, 0, center.y))
					var front: Vector2 = a + dir * (t + size.x * 0.5) + side * sg * (L.ROAD_WIDTH[kind] * 0.5 - 1.6)
					lots.append({"pos": center, "yaw": yaw, "size": size, "district": d, "kind": _lot_kind(d, center),
						"front": Vector3(front.x, 0, front.y), "front_yaw": atan2(-dir.x, -dir.y) if sg > 0 else atan2(dir.x, dir.y)})
					blocked.append(rect.grow(1.5))
					t += size.x + 3.0
				else:
					t += 4.0

func _lot_size(d: String) -> Vector2:
	match d:
		"square": return Vector2(13, 13)
		"harbor": return Vector2(13, 12)
		"farms": return Vector2(16, 14)
		"works": return Vector2(22, 18)
		"airfield": return Vector2(22, 18)
	return Vector2(13, 13)

func _lot_kind(d: String, p: Vector2) -> String:
	match d:
		"square":
			# shops on the streets around the plaza, homes on the outskirts
			if abs(p.x) < 60 and abs(p.y) < 60:
				return "shop"
			return "house" if _rng.randf() < 0.75 else "shop"
		"harbor":
			return "house" if _rng.randf() < 0.65 else "shop"
		"farms":
			return "farm" if _rng.randf() < 0.45 else "house"
		"works":
			return "industry"
		"airfield":
			return "hangar"
	return "house"

# =====================================================================
# Special buildings, sites
# =====================================================================
func _build_specials() -> void:
	var node := Node3D.new(); node.name = "Specials"; add_child(node)
	for kind in L.SPECIAL:
		for e in L.SPECIAL[kind]:
			var p: Vector2 = e[0]
			var skip := false
			for id in L.SITES:
				if (L.SITES[id][1] as Vector2).distance_to(p) < 2.0 or (site_place(id)[0] as Vector2).distance_to(p) < 2.0:
					skip = true
			if not skip:
				lots.append({"pos": p, "yaw": e[1], "size": Vector2(18, 16), "district": e[2], "kind": kind,
					"front": _front_of(p, e[1], 0.0), "front_yaw": _yaw_along_road(_front_of(p, e[1], 0.0)), "special": true})

func _front_of(p: Vector2, _yaw: float, _dist: float) -> Vector3:
	var b := Vector3(p.x, 0, p.y)
	var q := roads.nearest_road_point(b)
	return q + (b - q).normalized() * 3.0

func _build_sites() -> void:
	var root := Node3D.new(); root.name = "Restorations"; add_child(root)
	var json := []
	for id in L.SITES:
		var s = L.SITES[id]
		var sp: Array = site_place(id)
		var p: Vector2 = sp[0]
		var n := Node3D.new()
		n.name = id
		n.position = Vector3(p.x, 0, p.y)
		n.rotation.y = s[2]
		root.add_child(n)
		var before := Node3D.new(); before.name = "Before"; n.add_child(before)
		var after := Node3D.new(); after.name = "After"; n.add_child(after)
		var fp: Vector2 = sp[1]
		sites[id] = {"id": id, "district": s[0], "pos": n.position, "yaw": s[2], "title": s[3], "node": n,
			"before": before, "after": after, "restored": false, "footprint": fp, "radius": max(fp.x, fp.y) * 0.5 + 4.0}
		json.append({"id": id, "district": s[0], "title": s[3], "pos": [p.x, 0, p.y]})
	if OS.has_feature("editor") and not FileAccess.file_exists("res://world/restoration_sites.json"):
		var f := FileAccess.open("res://world/restoration_sites.json", FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify(json, " "))

## The restore moment, timed with the camera (UIKit.restore_project flies it over here first):
##   0.0-1.3 s  camera glides over; you get a good look at the run-down "before"
##   1.3-2.4 s  it starts to rumble: shakes, puffs of dust, workers' clatter
##   2.4 s      a big cloud of smoke swallows the lot, and the old one is swapped out inside it
##   2.9 s      the new building pops up out of the smoke, sparkles and confetti
const RESTORE_LOOK := 1.3
const RESTORE_RUMBLE := 1.1
func _restore_animation(s: Dictionary, restored: bool) -> void:
	var before: Node3D = s.before
	var after: Node3D = s.after
	var n: Node3D = s.node
	var size: float = max(s.footprint.x, s.footprint.y)
	var c := n.global_position
	if not restored or not before.visible:
		_dust_puff(c, size)
		before.visible = not restored
		after.visible = restored
		_set_collision(before, not restored)
		_set_collision(after, restored)
		return
	var tw := create_tween()
	tw.tween_interval(RESTORE_LOOK)
	# rumble: the old place shakes on its foundations while dust kicks up around it
	var base_pos := before.position
	tw.tween_callback(func() -> void:
		GP.sfx("impact_wrench_01", c, -6.0)
		for k in 3:
			get_tree().create_timer(k * 0.33).timeout.connect(func() -> void:
				_dust_puff(c + Vector3(randf_range(-0.4, 0.4) * size, 0, randf_range(-0.4, 0.4) * size), size * 0.35)
				GP.sfx("body_hit_0%d" % (k + 1), c, -12.0, randf_range(1.2, 1.5)))
	)
	tw.tween_method(func(k: float) -> void:
		if is_instance_valid(before):
			var amp := 0.06 + 0.1 * k
			before.position = base_pos + Vector3(sin(k * 90.0) * amp, absf(sin(k * 55.0)) * amp * 0.5, cos(k * 77.0) * amp)
			before.rotation.z = sin(k * 70.0) * 0.012 * (1.0 + k)
			before.scale = Vector3(1.0 + k * 0.03, 1.0 - k * 0.04, 1.0 + k * 0.03), 0.0, 1.0, RESTORE_RUMBLE)
	# poof: one big cloud covering the whole lot
	tw.tween_callback(func() -> void:
		before.position = base_pos
		before.rotation.z = 0.0
		_smoke_cloud(c, size)
		UIKit.play("whoosh")
		Game.vibrate(80, 0.8))
	tw.tween_interval(0.35)
	# swap inside the smoke
	tw.tween_callback(func() -> void:
		before.visible = false
		before.scale = Vector3.ONE
		_set_collision(before, false)
		after.visible = true
		_set_collision(after, true)
		after.scale = Vector3(0.6, 0.15, 0.6))
	tw.tween_interval(0.15)
	tw.tween_property(after, "scale", Vector3.ONE, 0.9).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_callback(func() -> void:
		_sparkles(c + Vector3(0, 3, 0), size)
		UIKit.play("restore")).set_delay(0.12)
	tw.tween_callback(func() -> void: _sparkles(c + Vector3(0, 5, 0), size * 1.2))

## A thick, lit cloud of smoke that hides the whole site for a moment.
func _smoke_cloud(pos: Vector3, size: float) -> void:
	var s := clampf(size / 10.0, 0.7, 3.0)
	for layer in 2:
		var p := CPUParticles3D.new()
		p.one_shot = true
		p.emitting = false
		p.amount = 70 if layer == 0 else 40
		p.lifetime = 2.0 if layer == 0 else 1.5
		p.explosiveness = 0.95
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(size * 0.5, 0.5 + layer * size * 0.25, size * 0.5)
		p.direction = Vector3.UP
		p.spread = 80.0
		p.initial_velocity_min = 1.5 * s
		p.initial_velocity_max = 4.5 * s
		p.gravity = Vector3(0, 0.6, 0)
		p.damping_min = 2.5
		p.damping_max = 4.0
		p.scale_amount_min = 2.6 * s
		p.scale_amount_max = 5.0 * s
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.5))
		curve.add_point(Vector2(0.2, 1.0))
		curve.add_point(Vector2(0.7, 0.9))
		curve.add_point(Vector2(1, 0))
		p.scale_amount_curve = curve
		var mesh := SphereMesh.new()
		mesh.radius = 0.5
		mesh.height = 1.0
		mesh.radial_segments = 10
		mesh.rings = 5
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.97, 0.95, 0.92)
		m.roughness = 1.0
		m.emission_enabled = true          # soft and bright, not a grey blob
		m.emission = Color(0.55, 0.53, 0.5)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		mesh.material = m
		p.mesh = mesh
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.add_point(0.6, Color(0.97, 0.96, 0.94, 0.95))
		g.set_color(g.get_point_count() - 1, Color(0.9, 0.9, 0.9, 0))
		p.color_ramp = g
		add_child(p)
		p.global_position = pos + Vector3(0, 0.6 + layer * size * 0.2, 0)
		p.emitting = true
		get_tree().create_timer(3.5).timeout.connect(p.queue_free)

func _dust_puff(pos: Vector3, size: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = 48
	p.lifetime = 1.6
	p.explosiveness = 0.9
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = size * 0.4
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 6.0
	p.gravity = Vector3(0, -1.5, 0)
	p.damping_min = 2.0; p.damping_max = 3.0
	p.scale_amount_min = 1.5; p.scale_amount_max = 3.5
	var curve := Curve.new(); curve.add_point(Vector2(0, 0.4)); curve.add_point(Vector2(0.3, 1.0)); curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	var mesh := SphereMesh.new(); mesh.radius = 0.5; mesh.height = 1.0; mesh.radial_segments = 8; mesh.rings = 4
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.93, 0.86, 0.74, 0.85)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	mesh.material = m
	p.mesh = mesh
	var g := Gradient.new(); g.set_color(0, Color(1, 1, 1, 0.9)); g.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = g
	add_child(p)
	p.global_position = pos + Vector3(0, 0.5, 0)
	p.emitting = true
	get_tree().create_timer(3.0).timeout.connect(p.queue_free)

func _sparkles(pos: Vector3, size: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 40
	p.lifetime = 1.4
	p.explosiveness = 0.85
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = size * 0.35
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0, -4, 0)
	p.scale_amount_min = 0.25; p.scale_amount_max = 0.5
	var mesh := BoxMesh.new(); mesh.size = Vector3(0.5, 0.5, 0.08)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	mesh.material = m
	p.mesh = mesh
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.33, 0.66, 1.0])
	g.colors = PackedColorArray([Color("#ffb86b"), Color("#ff7a6b"), Color("#3aa6a0"), Color("#fff4e0")])
	p.color_initial_ramp = g
	p.angular_velocity_min = -300; p.angular_velocity_max = 300
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(3.0).timeout.connect(p.queue_free)

func _pop_away(n: Node3D) -> void:
	_dust_puff(n.global_position, 6.0)
	var tw := create_tween()
	tw.tween_property(n, "scale", Vector3(1.15, 1.15, 1.15), 0.12)
	tw.tween_property(n, "scale", Vector3(0.01, 0.01, 0.01), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		n.visible = false
		n.scale = Vector3.ONE
		_set_collision(n, false))

func _set_collision(n: Node, enabled: bool) -> void:
	for c in n.find_children("*", "CollisionShape3D", true, false):
		(c as CollisionShape3D).set_deferred("disabled", not enabled)

# =====================================================================
# Spots
# =====================================================================
func _add_spot(kind: String, pos: Vector3, yaw: float, district := "", extra := {}) -> void:
	if district == "":
		district = get_district_at(pos)
	if not spots.has(kind):
		spots[kind] = []
	var n: int = spots[kind].filter(func(s): return s.district == district).size() + 1
	var d := {"id": "%s_%s_%d" % [kind, district, n], "pos": pos, "yaw": yaw, "district": district}
	d.merge(extra)
	spots[kind].append(d)

func _build_spots() -> void:
	for k in ["house", "shop", "post_office", "home_garage", "repair_garage", "fire_station", "hospital", "police_station",
			"bus_stop", "farm", "market", "construction", "park", "beach", "crowd", "parking", "breakdown", "smoke",
			"sticker", "viewpoint"]:
		spots[k] = []
	# home garage first so get_spawn_transform works
	for l in lots:
		if l.kind == "home_garage":
			_add_spot("home_garage", l.front, l.front_yaw, l.district, {"building": Vector3(l.pos.x, 0, l.pos.y)})
	for l in lots:
		var b := Vector3(l.pos.x, 0, l.pos.y)
		match l.kind:
			"house":
				_add_spot("house", l.front, l.front_yaw, l.district, {"building": b})
			"shop":
				_add_spot("shop", l.front, l.front_yaw, l.district, {"building": b})
			"farm":
				_add_spot("farm", l.front, l.front_yaw, l.district, {"building": b})
			"industry":
				_add_spot("construction", l.front, l.front_yaw, l.district, {"building": b})
			"hangar":
				_add_spot("parking", l.front, l.front_yaw, l.district, {"building": b})
			"post_office", "repair_garage", "fire_station", "hospital", "police_station":
				_add_spot(l.kind, l.front, l.front_yaw, l.district, {"building": b})
		if l.kind in ["house", "shop", "farm"] and int(l.pos.x * 7 + l.pos.y * 3) % 3 == 0:
			_add_spot("smoke", l.front, l.front_yaw, l.district, {"building": b + Vector3(0, 8, 0)})
	# sites provide extra spots
	_site_spot("square_market", "market")
	_site_spot("farms_stand", "market")
	_site_spot("works_garage", "repair_garage")
	_site_spot("square_park", "park")
	_site_spot("square_park", "crowd")
	_site_spot("square_fountain", "crowd")
	_site_spot("harbor_promenade", "crowd")
	_site_spot("air_museum", "crowd")
	_site_spot("farms_barn", "farm")
	_site_spot("farms_orchard", "farm")
	_site_spot("farms_greenhouse", "farm")
	_site_spot("works_warehouse", "construction")
	_site_spot("works_sawmill", "construction")
	_site_spot("works_depot", "construction")
	# beach crowds along the promenade
	for x in [-180.0, -120.0, -60.0, 20.0, 70.0]:
		var p := Vector3(x, 0, 148.0 + 7.5)
		_add_spot("beach", p, PI / 2, "harbor", {"crowd_pos": Vector3(x, 0, 168)})
		_add_spot("crowd", p, PI / 2, "harbor", {"crowd_pos": Vector3(x, 0, 168)})
	# park crowds
	_add_spot("park", Vector3(-35 - 7.5, 0, 0), 0.0, "square", {"crowd_pos": Vector3(-67, 0, 0)})
	_add_spot("crowd", Vector3(0, 0, -30 - 7.5), -PI / 2, "square", {"crowd_pos": Vector3(0, 0, -15)})
	_add_spot("crowd", Vector3(-100 + 7.5 - 15, 0, 148 - 7.5), 0.0, "harbor")
	_add_spot("crowd", Vector3(-165 + 6, 0, 10), 0.0, "farms")
	_add_spot("crowd", Vector3(170 - 6, 0, 0), 0.0, "works")
	# bus stops
	for d in L.BUS_STOPS:
		for p2 in L.BUS_STOPS[d]:
			var q := roads.nearest_road_point(Vector3(p2.x, 0, p2.y))
			var dir := _road_dir_at(q)
			var right := Vector3(-dir.z, 0, dir.x)
			_add_spot("bus_stop", q + right * 3.2, atan2(-dir.x, -dir.z), d)
	# parking + breakdown along roads (shoulders)
	var i := 0
	for e in L.EDGES:
		if e[2] == "pier" or e[2] == "loop":
			continue
		var a: Vector2 = L.NODES[e[0]]
		var b: Vector2 = L.NODES[e[1]]
		var len := a.distance_to(b)
		if len < 40:
			continue
		var dir := Vector3(b.x - a.x, 0, b.y - a.y).normalized()
		var right := Vector3(-dir.z, 0, dir.x)
		var mid := Vector3(a.x, 0, a.y).lerp(Vector3(b.x, 0, b.y), 0.5 + (0.15 if i % 2 == 0 else -0.15))
		var half: float = L.ROAD_WIDTH[e[2]] * 0.5
		_add_spot("breakdown", mid + right * (half - 1.4), atan2(-dir.x, -dir.z))
		if e[2] == "town" and get_district_at(mid) in ["square", "harbor"]:
			var pm := Vector3(a.x, 0, a.y).lerp(Vector3(b.x, 0, b.y), 0.35)
			_add_spot("parking", pm + right * (half - 1.4), atan2(-dir.x, -dir.z))
		i += 1
	# stickers & viewpoints
	for d in L.STICKERS:
		var n := 1
		for p2 in L.STICKERS[d]:
			spots["sticker"].append({"id": "st_%s_%d" % [d, n], "pos": Vector3(p2.x, 1.2, p2.y), "yaw": 0.0, "district": d})
			n += 1
	for d in L.VIEWPOINTS:
		var n := 1
		for v in L.VIEWPOINTS[d]:
			var p2: Vector2 = v[0]
			spots["viewpoint"].append({"id": "vp_%s_%d" % [d, n], "pos": Vector3(p2.x, 0, p2.y), "yaw": v[1], "district": d})
			n += 1

## Nudge stickers / viewpoints out of buildings, site lots and tree trunks so every one is reachable.
func _collectible_free(p: Vector2) -> bool:
	for l in lots:
		var ls: Vector2 = l.size
		if (l.pos as Vector2).distance_to(p) < max(ls.x, ls.y) * 0.6 + 1.5:
			return false
	for id in sites:
		var st: Dictionary = sites[id]
		var fp: Vector2 = st.footprint
		if Vector2(st.pos.x, st.pos.z).distance_to(p) < max(fp.x, fp.y) * 0.5 + 2.0:
			return false
	for tc in decor.tree_cols:
		if tc[1] < 5.0 and (tc[0] as Vector2).distance_to(p) < 2.2:
			return false
	return abs(p.x) < 246 and p.y > -246 and p.y < coast_z(p.x) - 4.0

func _fix_collectibles() -> void:
	for k in ["sticker", "viewpoint"]:
		for sp in spots[k]:
			var p := Vector2(sp.pos.x, sp.pos.z)
			if _collectible_free(p):
				continue
			var done := false
			for r in [3.0, 5.0, 7.0, 9.0, 12.0, 15.0, 19.0, 24.0]:
				for i in 12:
					var q: Vector2 = p + Vector2(cos(TAU * i / 12.0), sin(TAU * i / 12.0)) * r
					if _collectible_free(q) and get_district_at(Vector3(q.x, 0, q.y)) == sp.district:
						sp.pos = Vector3(q.x, sp.pos.y, q.y)
						done = true
						break
				if done:
					break

func _site_spot(site_id: String, kind: String) -> void:
	var s: Dictionary = sites[site_id]
	var q := roads.nearest_road_point(s.pos)
	var dir := _road_dir_at(q)
	var right := Vector3(-dir.z, 0, dir.x)
	var to_site: Vector3 = (s.pos - q)
	var side := right if right.dot(to_site) > 0 else -right
	var w := 3.0
	_add_spot(kind, q + side * w, atan2(-dir.x, -dir.z), s.district, {"site": site_id, "crowd_pos": s.pos, "building": s.pos})

func _yaw_along_road(q: Vector3) -> float:
	var dir := _road_dir_at(q)
	var right := Vector3(-dir.z, 0, dir.x)
	var c := roads.nearest_road_point(q)
	if right.dot(q - c) < 0:
		dir = -dir
	return atan2(-dir.x, -dir.z)

func _road_dir_at(q: Vector3) -> Vector3:
	var best := Vector3.FORWARD
	var bd := INF
	for s in roads.seg_list:
		var c := Geometry3D.get_closest_point_to_segment(q, s[0], s[1])
		var d := c.distance_squared_to(q)
		if d < bd:
			bd = d
			best = ((s[1] as Vector3) - (s[0] as Vector3)).normalized()
	return best

# =====================================================================
# Bounds & roadblocks
# =====================================================================
func _wall(parent: Node, a: Vector2, b: Vector2, h := 6.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var len := a.distance_to(b)
	box.size = Vector3(len, h, 1.0)
	cs.shape = box
	body.add_child(cs)
	parent.add_child(body)
	body.position = Vector3((a.x + b.x) * 0.5, h * 0.5 - 0.5, (a.y + b.y) * 0.5)
	body.rotation.y = -atan2(b.y - a.y, b.x - a.x)
	return body

func _build_bounds() -> void:
	var node := Node3D.new(); node.name = "Bounds"; add_child(node)
	var mn := L.MAP_MIN; var mx := L.MAP_MAX
	_wall(node, Vector2(mn.x, mn.y), Vector2(mx.x, mn.y))
	_wall(node, Vector2(mn.x, mn.y), Vector2(mn.x, mx.y))
	_wall(node, Vector2(mx.x, mn.y), Vector2(mx.x, mx.y))
	# sea wall with a gap for the pier
	_wall(node, Vector2(mn.x, mx.y), Vector2(-3.6, mx.y))
	_wall(node, Vector2(3.6, mx.y), Vector2(mx.x, mx.y))
	_wall(node, Vector2(-3.6, mx.y), Vector2(-3.6, 214))
	_wall(node, Vector2(3.6, mx.y), Vector2(3.6, 214))
	_wall(node, Vector2(-3.6, 214), Vector2(3.6, 214))
	# pier deck collision
	var deck := StaticBody3D.new(); deck.name = "PierDeck"
	var cs := CollisionShape3D.new(); var box := BoxShape3D.new()
	box.size = Vector3(7.2, 1.0, 40.0); cs.shape = box
	deck.add_child(cs); deck.position = Vector3(0, -0.5, 194); node.add_child(deck)
	# (Locked districts used to be fenced by invisible 6 m walls along their whole boundary. They are
	# open now: you can drive and walk in early; jobs and projects start when the district unlocks.)

func _build_roadblocks() -> void:
	var node := Node3D.new(); node.name = "Roadblocks"; add_child(node)
	for rb in L.ROADBLOCKS:
		var a: Vector2 = L.NODES[rb[1]]
		var b: Vector2 = L.NODES[rb[2]]
		var p: Vector2 = a.lerp(b, rb[3])
		var dir := (b - a).normalized()
		var n := Node3D.new()
		n.name = "Block_%s_%s%s" % [rb[0], rb[1], rb[2]]
		n.position = Vector3(p.x, 0, p.y)
		n.rotation.y = atan2(-dir.x, -dir.y)
		node.add_child(n)
		n.set_meta("district", rb[0])
		if not roadblocks.has(rb[0]):
			roadblocks[rb[0]] = []
		roadblocks[rb[0]].append(n)

# =====================================================================
# Game state
# =====================================================================
func _apply_game_state() -> void:
	var game := get_node_or_null("/root/Game")
	for id in L.DISTRICT_ORDER:
		var u := true
		if id != "square" and game and game.has_method("is_district_unlocked") and not GP.debug_all_districts:
			u = game.is_district_unlocked(id)   # tests that open every district also lift the roadblocks
		set_district_unlocked(id, u, false)
	for id in L.SITES:
		var r := false
		if game and game.has_method("is_restored"):
			r = game.is_restored(id)
		set_restored(id, r, false)

func _connect_events() -> void:
	var ev := get_node_or_null("/root/Events")
	if ev == null:
		return
	if ev.has_signal("district_unlocked") and not ev.district_unlocked.is_connected(_on_district_unlocked):
		ev.district_unlocked.connect(_on_district_unlocked)
	if ev.has_signal("restoration_completed") and not ev.restoration_completed.is_connected(_on_restored):
		ev.restoration_completed.connect(_on_restored)

func _on_district_unlocked(id: String) -> void:
	set_district_unlocked(id, true, true)

func _on_restored(id: String) -> void:
	set_restored(id, true, true)
