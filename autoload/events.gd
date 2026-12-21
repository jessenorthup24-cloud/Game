extends Node
## Global signal bus. Shared contract between World (A), Gameplay (B) and UI/Meta (C).
## Add new signals only at the end, with a comment naming the emitter.

# --- Economy / progression (emitted by Game autoload) ---
signal coins_changed(total: int, delta: int)
signal xp_changed(xp: int, level: int, progress: float)   # progress 0..1 to next level
signal town_level_up(level: int)
signal district_unlocked(district_id: String)
signal vehicle_unlocked(vehicle_id: String)
signal vehicle_selected(vehicle_id: String)
signal restoration_completed(project_id: String)
signal collectible_found(collectible_id: String)          # stickers
signal viewpoint_found(viewpoint_id: String)
signal wish_completed(wish_id: String)

# --- Jobs (emitted by gameplay JobManager) ---
signal job_offers_changed()                               # offers list changed
signal job_started(job: Dictionary)
signal job_stage_changed(job: Dictionary)                 # e.g. picked up -> dropoff
signal job_completed(job: Dictionary, reward: Dictionary) # reward = {coins:int, xp:int, stars:int}
signal job_cancelled(job: Dictionary)

# --- HUD feeds (emitted by gameplay) ---
signal objective_changed(text: String, icon: String)      # icon = UI icon name ("" = none)
signal nav_target_changed(target: Variant)                # Vector3 world pos, or null to clear
signal speed_changed(kmh: float)
signal player_vehicle_spawned(vehicle: Node3D)

# --- UI -> gameplay requests (emitted by UI) ---
signal request_accept_job(job_id: String)
signal request_cancel_job()
signal request_switch_vehicle(vehicle_id: String)
signal request_respawn()                                  # "unstuck" button
signal request_pause(paused: bool)
signal request_photo_mode(on: bool)

# --- Feedback ---
signal toast(text: String, icon: String)                  # small non-blocking popup
signal big_moment(title: String, subtitle: String, icon: String)  # celebration banner
signal camera_focus(target: Variant, seconds: float)      # Vector3 or Node3D; cinematic look-at

# --- Context interaction (B emits when the player is near something; C shows a contextual button) ---
signal job_offer_nearby(job: Variant)                     # Dictionary offer, or null when left
signal poi_nearby(kind: String, id: String)               # kind: "restoration" | "garage" | "" (none)
signal request_interact(kind: String, id: String)         # UI -> gameplay/menu: open garage, restoration card...
signal request_open_menu(tab: String)                     # "town" | "garage" | "album" | "wishes" | "settings"

# --- Driving feeds (emitted by gameplay vehicle) ---
signal player_honked(pos: Vector3)                        # emitter: B (horn pressed; wishes "honk at friends")
signal player_bumped(strength: float)                     # emitter: B (soft collision, 0..1)
signal drive_distance(meters: float)                      # emitter: B (batched every ~2 s while driving)

# --- Added by Agent C (UI/Meta) ---
signal settings_changed()                                 # C (Settings screen) after Game.settings changed; Audio + B re-read
signal menu_visibility_changed(open: bool)                # C (TownMenu) when the menu opens/closes
signal stat_changed(key: String, value: float)            # Game.add_stat(); wishes listen
signal wish_progress(wish_id: String, progress: int, goal: int)  # C (Wishes) progress tick
signal hud_hint(text: String, icon: String, seconds: float)       # anyone -> HUD small hint pill above bottom bar
signal coin_burst(screen_pos: Vector2, amount: int)       # anyone -> HUD: coins fly from a screen point to the counter
signal photo_taken(path: String)                          # B after saving a postcard to user://photos/ (C adds to album)
