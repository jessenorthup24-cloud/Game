# SUNNYSIDE — Director's Design Spec (source of truth)

A cozy, low-pressure town-revival driving game for Android, played in portrait with one thumb.
You drive around a sleepy little town doing odd jobs in many kinds of vehicles. Your earnings restore
the town piece by piece, open new districts, fill your garage and fill your sticker album.
It must feel like a polished, premium mobile title: warm light, smooth camera, juicy feedback, zero stress.

Engine: Godot 4.5.1 (Mobile renderer, Jolt physics). Portrait 720x1560 base, canvas_items stretch, aspect expand.
Target device: Galaxy S24 Ultra (60 fps). Package `com.jessenorthup.sunnyside`.

## Pillars
1. **Cozy & low pressure.** No fail states, no fuel, no damage, no mandatory timers, no streaks or daily penalties.
   Bumping things gives a soft thud and a nudge. Optional "gold star" bonuses only.
2. **Always progressing.** Every 1-3 minute job pays coins + Town Spirit (XP). Something new is always in reach:
   a restoration, a vehicle, a district, a sticker set.
3. **The town visibly heals.** Restorations swap a boarded-up/overgrown lot for a lively building/park,
   with a little cinematic. More restorations = more traffic, lights, flowers, life.
4. **Collect them all.** ~35 garage vehicles from the packs, 40 stickers, 10 scenic postcards.
5. **Premium feel.** Golden-hour lighting, gentle day/night cycle, soft shadows, particles, screen-space juice,
   satisfying sounds, buttery UI animations.

## Controls (Agent B)
- Touch and hold anywhere in the play area: car drives forward (auto-gas). Horizontal drag from the touch
  start point steers (dead zone ~12 px, full lock at ~110 px * sensitivity). Lift finger: car gently brakes to a stop.
- HUD buttons (Agent C) press the input actions `reverse` (hold), `horn`, `interact`, `pause`.
- Keyboard fallback for desktop testing (WASD/arrows, R, H, E, Esc) via actions in `autoload/input_setup.gd`.
- Touch steering must use `_unhandled_input` so UI buttons (mouse_filter STOP) never steer.

## Camera (Agent B)
Angled top-down diorama view: pitch ~55°, distance ~26 m (pinch zoom 16-40 m), FOV ~38.
Yaw lazily follows the car heading (heavy damping, only while moving) so "up the screen" is roughly forward.
Look-ahead in velocity direction. Smooth everything. `Events.camera_focus(target, seconds)` = short cinematic
look at a target (restorations, district unlocks, viewpoints) then return.

## World & districts (Agent A)
Compact town, ~500 x 500 m, built from the low-poly kit (Zone_ files) + procedural roads.
Districts (ids are contracts):

| id | name | unlock level | flavor |
|----|------|------|--------|
| `square` | Maple Square | 1 | town center, shops, home garage, post office, park |
| `harbor` | Seaside Harbor | 3 | beach, palms, pier, lighthouse, boats, sea |
| `farms` | Clover Farms | 6 | fields, barns, windmill, orchards, country roads |
| `works` | Ironworks Quarry | 9 | warehouses, construction, cranes, depot |
| `airfield` | Skyfield Airfield | 12 | runway, hangars, aircraft on display, race loop |

Locked districts have a friendly roadblock (barriers/cones + sign) and are greyed on the minimap.

### Restoration projects (ids are contracts; 6 per district)
square_fountain, square_bakery, square_park, square_cafe, square_clocktower, square_market,
harbor_pier, harbor_lighthouse, harbor_beachhuts, harbor_icecream, harbor_boats, harbor_promenade,
farms_barn, farms_orchard, farms_windmill, farms_stand, farms_pond, farms_greenhouse,
works_warehouse, works_sawmill, works_garage, works_bridge, works_depot, works_solar,
air_hangar, air_tower, air_lights, air_museum, air_diner, air_raceloop

Each site has a "before" state (empty lot, overgrown, boarded up, construction fence, cones) and an "after"
state built from the kit. Agent A may adapt the theme of a site to what the kit offers but keeps the id and
writes the final title in `world/restoration_sites.json`; Agent C names/prices projects to match.

## Jobs (Agent B) — the core loop
JobManager keeps 3-5 offers on the map in unlocked districts as floating icon pins. Driving into a pin shows an
offer card (Agent C) with Accept. Jobs available depend on the current vehicle's `roles` (vehicles.json).

| type | roles | loop |
|------|-------|------|
| parcel | car, van, truck, bike | pick up at post office/shop -> drop at 1-3 houses |
| taxi | taxi, car | pick up resident -> drop at destination; tip for a smooth ride (few bumps) |
| tow | tow | drive to broken-down car (hazards blinking), it hitches behind, bring to garage |
| icecream | icecream, van | drive slowly through crowds of kids at parks/beach, jingle plays |
| fire | fire | sirens to a smoking building, park in the ring, hold still 3 s to spray, smoke clears |
| patrol | police, ambulance | visit 3 check-in points (help a lost tourist, check on a neighbor) |
| bus | bus | 4-5 stop route, open doors at each stop |
| farm | farm, truck | collect hay/crates at farm -> market |
| haul | construction, truck | carry materials to a construction spot |
| cruise | race | relaxed checkpoint run; bronze/silver/gold by time, nobody fails |

Rewards scale with distance + district. A job takes 1-3 minutes. Completion: coin shower, XP bar fill, sound.

## Collectibles (A places spots, B makes pickups, C album/data)
- **Stickers:** 8 per district (40). Spot ids `st_<district>_<1..8>`. Floating, gently bobbing sticker
  using an icon from the UI pack. Some hidden in alleys, behind buildings, on the beach. Completing a district's
  set of 8 grants a coin bonus and a special vehicle.
- **Scenic viewpoints:** 2 per district (10). Ids `vp_<district>_<1..2>`. Drive into the ring -> short cinematic
  orbit -> a real screenshot is saved to `user://photos/` and added to the album as a postcard.

## Progression & economy (Agent C)
- Coins: from jobs, wishes, sticker sets. Spent on restorations and vehicles.
- Town Spirit (XP) -> Town Level (1-30). Levels unlock districts and vehicle tiers.
- **Town Wishes**: always 3 gentle goals (e.g. "Deliver 3 parcels in Seaside Harbor", "Honk at 5 friends",
  "Drive the tractor"). Complete -> coins + new wish. No timers.
- Pacing target: Harbor unlocks in ~10-15 min, Farms ~45 min, Works ~1.5 h, Airfield ~2.5-3 h,
  all restorations + vehicles in ~8-12 h. Starting coins 150.

## Vehicles (A converts, C curates/prices, B drives)
~35 garage vehicles curated from the packs across: everyday cars, van, taxi, tow truck, pickup, bus, garbage truck,
police, ambulance, fire truck, tractor/farm, construction, scooters/motorbikes/bicycles, race cars.
Aircraft and military pack models are used as scenery (airfield displays, museum), not drivable.
Many remaining car models become ambient traffic and parked cars.

## Presentation
- Palette: warm cream `#FFF4E0`, peach `#FFB86B`, coral `#FF7A6B`, teal `#3AA6A0`, deep ink `#2D3142`, sky `#9FD3EA`.
- Fonts: Fredoka (headings) + Nunito (body), OFL, via npm `@fontsource/*` (woff2/ttf) — Agent C.
- Icons: UI pack "color" style for buttons/tiles, "solid" tinted for small HUD glyphs.
- Day/night cycle ~16 real minutes per day, mostly day/golden hour (night is short and cozy with streetlights).
- Juice: coin fly-to-counter, bouncy panels, haptics (Input.vibrate_handheld short), confetti on milestones.

## Architecture & ownership (STRICT — do not edit another agent's folders)
| Owner | Folders |
|-------|---------|
| Director | `project.godot`, `export_presets.cfg`, `docs/`, `tools/godot.sh`, `tools/qa/`, `tools/export_apk.sh`, git |
| Agent A — World & Assets | `assets/vehicles/`, `assets/props/`, `world/`, `tools/blender/` |
| Agent B — Driving & Gameplay | `game/` (Main.tscn), `gameplay/` |
| Agent C — UI, Meta, Audio | `ui/`, `data/`, `audio/`, `assets/ui/`, `assets/audio/`, `assets/fonts/`, `autoload/` |

Autoloads (exist now): `InputSetup`, `Events` (signal bus — the main contract), `Game` (state/economy/save),
`Audio` (stub API, Agent C implements). Only add signals to `events.gd` by appending with an owner comment.
Never `git commit` — the director commits.

### World API — `res://world/Town.tscn`, root script `world/town.gd` (`class_name TownWorld`, in group "town")
```
func get_spawn_transform() -> Transform3D                       # home garage, facing out
func get_district_at(pos: Vector3) -> String
func set_district_unlocked(id: String, unlocked: bool, animate := false) -> void
func get_spots(kind: String, district := "") -> Array           # [{id, pos:Vector3, yaw:float, district}]
    # kinds: house, shop, post_office, home_garage, repair_garage, fire_station, hospital, police_station,
    #        bus_stop, farm, market, construction, park, beach, crowd, parking, breakdown, smoke, sticker, viewpoint
func get_route(from: Vector3, to: Vector3) -> PackedVector3Array # road-following polyline
func nearest_road_point(pos: Vector3) -> Vector3
func random_road_point(district := "") -> Vector3
func get_road_graph() -> Dictionary                              # {points: PackedVector3Array, edges: Array[Vector2i]} lane centerline graph (two-way)
func get_restoration_sites() -> Array                            # [{id, district, pos, title}]
func set_restored(id: String, restored: bool, animate := false) -> void
func get_minimap() -> Dictionary                                 # {texture: Texture2D, rect: Rect2 (world XZ)}
func set_time_of_day(t: float) -> void / func get_time_of_day() -> float   # 0..1, 0.5 = noon
```
Town applies `Game` state on `_ready` (unlocked districts, restorations) and listens to
`Events.district_unlocked` / `Events.restoration_completed` to animate changes itself.

### Gameplay (Agent B) — `res://game/Main.tscn`
Instances Town, the player vehicle (from `Game.current_vehicle` + `data/vehicles.json` + `assets/vehicles/catalog.json`),
camera rig, JobManager, traffic, collectible pickups, HUD (`res://ui/hud/HUD.tscn`) and town menu
(`res://ui/menu/TownMenu.tscn`) — guard instancing with `ResourceLoader.exists` until C ships them.
Emits HUD feeds on `Events`. Handles `request_*` signals.

### UI/Meta (Agent C)
Boot -> Title (3D town backdrop, slow orbit) -> `res://game/Main.tscn`. HUD, offer card, contextual interact
button, Town Menu (tabs: Town Projects, Garage, Album, Wishes, Settings), celebration banners, toasts.
Data JSON tables in `data/` (see header of `autoload/game.gd`).

## Tooling
- ALWAYS run Godot via `tools/godot.sh` (global lock; agents share one project). Keep runs short.
  Import: `tools/godot.sh --headless --import`. Script check: `tools/godot.sh --headless --check-only -s <script>` or run a scene with `--quit-after N`.
- Visual QA: `tools/qa/shot.sh res://scene.tscn /tmp/qa/<name> 90 360x780` then Read the last PNG.
  For scripted tests make a small test scene under your own folder (e.g. `gameplay/tests/`).
- Blender: `python3 -I script.py args` with `import bpy` (bpy 5.3 installed). Raw assets (read-only) at
  `/home/claude/assets_raw/{env,veh,ui,sfx}`. Inventory JSON at `/home/claude/inv/`.
- Machine has 2 CPU cores and no GPU: be economical. APK budget: < 300 MB.
