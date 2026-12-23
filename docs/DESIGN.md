# SUNNYSIDE: design notes (source of truth)

A cozy, low-pressure town-revival driving game for Android, played in portrait with one thumb. You work through
your grandad's unfinished book of odd jobs, and a sleepy town wakes up around you.

Engine: Godot 4.5.1 (Mobile renderer, Jolt physics). Portrait 720x1560 base, canvas_items stretch, aspect expand.
Target device: Galaxy S24 Ultra (60 fps). Package `com.jessenorthup.sunnyside`.

## Pillars
1. **Cozy.** No fail states, fuel, damage, streaks or daily chores. Clocks only ever add a bonus.
2. **A story worth following.** One warm, funny storyline ties every kind of mission together. You can wander off at any time.
3. **The town visibly heals.** Restorations, the house on Harbor Road and the plaza lanterns all change the world for good.
4. **Everything is physical.** Nothing is walk-through or drive-through. Plants bend, loose things fly, people hop clear.
5. **Always something in reach.** A project, a vehicle, a stamp, a Squishy, a wish.

## Story mode
Script: `data/_build/make_story.py` writes `data/story.json`. **Edit the Python file, then run it.** It checks that all 28
errands, 10 job types and 30 restorations are used. Engine: `gameplay/story/story_manager.gd`.

Premise: Walter, the town's odd-jobs man, left a notebook of promises he'd "get to on Tuesday". You keep them. His friends
turn out to be minding five mended lanterns, and the zombies turn out to be the Ironworks night shift, still rehearsing a musical
for a Lantern Night that was cancelled six years ago without anyone telling them. It ends with Lantern Night.

| Ch. | Title | District | Lantern | Ends by opening |
|-----|-------|----------|---------|-----------------|
| 1 | The Odd Jobs Book | Maple Square | amber | Harbor (level 3) |
| 2 | Salt and Suitcases | Seaside Harbor | blue | Farms (6) |
| 3 | Allowed to Ask | Clover Farms | green | Ironworks (9) |
| 4 | The Night Shift | Ironworks Quarry | red | Airfield (12) |
| 5 | Lantern Night | Skyfield Airfield | violet | the finale |

- A step is `before` scene -> a real job / errand / project / place -> `after` scene -> thank-you (coins, XP, vehicle, lantern).
- Steps never lock anything. The next errand giver and the next job type are always kept available (`story_errand`, `story_type`).
- The neighbors build the first 9 stages of Nan's house for free as chapters end. The last 5 are bought.
- Projects off the main path still get a line from somebody (`thanks`).
- Scenes: `ui/components/story_scene.gd` (portraits, notebook pages, chapter cards, lanterns). Finale: `story_finale.gd`.
- Story errands skip the generic ask / thanks cards: the scenes do the talking.
- Save: the step is stored by id (`story_id`), so the script can be re-ordered. `Game.story_step`, `story_seen`, `story_count`. Tests set `Game.persist = false`, which turns the story off unless `STORY=1`.

Tone: short lines, dry jokes, sincere underneath. Nobody is mean. Walter is remembered with fondness, never with gloom.

## Controls
Hold to drive, slide to steer, let go to stop. Back and Honk bottom right, and they work with the other thumb while you drive (`HUD._input`); slide on Back to steer in reverse. Cars ease off by themselves in a hard turn. **Get out** when stopped: drag to walk, drag far to run. Up on the stick is always up the screen (read against the camera every frame); the camera turns to follow and settles behind you; a second finger looks around. Whatever stands between the camera and you dissolves (`gameplay/camera/see_through.gd`).
Tap the minimap for the big map; tap a pin to set a waypoint. Arrow priority: job or errand, then your waypoint, then the story.
Android Back closes only the top layer (`UIKit.OVERLAY_GROUP`), opens the menu while playing, and leaves the game from the title.
The road chevrons lead wherever the arrow points (job, waypoint or story), in the right-hand lane.

## Physics
`gameplay/common/prop_physics.gd` (`PropPhysics`), fed by `TownDecor.props / bushes / critters`.

| Layer | Bit | What |
|-------|-----|------|
| WORLD | 1 | buildings, trees, lamp posts, boulders, containers |
| PLAYER | 2 | your vehicle, and you |
| TRAFFIC | 4 | ambient cars |
| PROPS | 8 | loose things while standing: solid to people, vehicles send them flying |
| DEBRIS | 16 | loose things once hit: rigid bodies |
| PEOPLE | 32 | townsfolk and zombies |

- Kit items placed with `TownDecor.place()` / `batch()` are sorted automatically: plant, animal, loose prop, or too big (solid).
  `KINDS` sets the sound and weight of an item; anything unlisted is weighed by its size.
- Bodies use the part of a mesh below 1.5 m, so you can walk under a parasol but not through its pole.
- Knocked props come back once you're well away. At most 44 are loose at a time.
- `world/shaders/plant.gdshader` bends every plant round the nearest 8 movers.

## World
Compact town, ~500 x 500 m, five districts (`world/town_layout.gd`). **All streets and lanes are one road**: same width, asphalt and
white paint, carried round bends by `RoadBuilder._bend`. Only the race loop is wider, with kerbs. After moving roads, lots or sites run
`res://world/tests/BakeMinimap.tscn` to redraw the map. Day/night ~16 min, with bright, readable nights.

## Missions
Jobs (driving): parcel, taxi, tow, icecream, fire, patrol, bus, farm, haul, cruise. `gameplay/jobs/job_manager.gd`.
Errands (on foot): stock, load, van, roundup, deliver, chop, defend. `gameplay/onfoot/errands.gd`, `data/errands.json`.
Collectibles: 40 stamps, 10 postcards, 50 Squishies. Garage: 42 vehicles, 5 of them stamp prizes, 9 given by the story.

Job pay rises 6% per Town Level (`LEVEL_PAY`; at 8% coins pile up with nothing to buy). A gold star allows one bump; timed jobs show the
time to beat. Town spots are where a *car* stops: people and piles go to `Errands.pavement_spot()`.
Saves: written to `.tmp`, swapped in, previous one kept as `save.json.bak`; a damaged save falls back to it.

## Presentation
Cream `#FFF4E0`, peach `#FFB86B`, coral `#FF7A6B`, teal `#3AA6A0`, ink `#2D3142`. Fredoka, Nunito, and Patrick Hand for Walter.
Music: CC0 lo-fi (`assets/audio/music/CREDITS.txt`), one playlist per district plus one for night (`HUD.PLAYLISTS`).

## Building and testing
Every push to `main` runs the tests, then publishes a signed APK as a GitHub Release. The title screen offers it as an update.

    godot --headless --path . --fixed-fps 60 res://gameplay/tests/JobTest.tscn       # every job type, on autopilot
    godot --headless --path . --fixed-fps 30 res://gameplay/tests/OnFootTest.tscn    # errands, defence, the house
    STORY=1 godot --headless --path . --fixed-fps 60 res://gameplay/tests/StoryTest.tscn   # the whole story
    godot --headless --path . --fixed-fps 60 res://gameplay/tests/ClipTest.tscn      # nothing is walk-through
    godot --headless --path . --fixed-fps 60 res://gameplay/tests/PolishTest.tscn    # two-thumb buttons, reverse, saves, pay
    godot --headless --path . --fixed-fps 30 res://tools/qa/OverflowAudit.tscn       # text that doesn't fit
    OUT=/tmp/tour tools/qa/tour.sh                                                   # a picture of every screen
