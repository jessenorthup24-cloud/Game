# Nightline Mansion V4
Godot 4.x asset. 48 × 42 m. Y-up, +Z front. 15 construction states, $2M example investment cap. Starts with bare dirt. `Build_All` is a standalone showcase animation (16.1 seconds); the controller drives the same named nodes for live investment gameplay. Use one or the other, not both. The model is intentionally not one solid printable mesh.

## Integration
Import `nightline_mansion_v4.glb`. Instance it under a Node3D and attach `mansion_construction.gd` to the parent. Set its `model` export to the GLB scene root. Keep `generate_collisions` disabled unless prototyping; author efficient static primitive colliders for production. After checking available game funds, call `deposit(amount)` and debit the returned accepted amount. Persist `invested`, and call `restore_investment(saved_amount)` after the controller is ready. `stage_completed` and `investment_changed` can drive UI. For a showcase without the controller, play `Build_All` from the beginning, non-looping.

## Construction
Dirt lot → foundation and driveway → scaffolding → ground framing → permanent lower structure → ground facade → upper framing → permanent upper structure → upper facade → roof (scaffolding removed) → ground interior → upper interior → pool and outdoor amenities → landscape → luxury details. Ground and upper framing disappear before their permanent replacements. The driveway leads from the +Z street edge into the open garage, with a ramp; the lane between x=-15 and -10 is clear outdoors. The garage remains open; no garage-door animation is included.

## Geometry audit
Exact duplicate primitives were removed. `mesh_cleanup.py` detects same-facing coplanar triangle intersections between separate primitives that coexist in settled stages, with plane-key quantization of 1e-5 and projected area tolerance 1e-8 m². It offsets selected shared planes by millimeters while retaining connected primitives. The audit went from 476 intersecting primitive pairs to zero. See `mesh_audit.json`. This is not a guarantee of no physical interpenetration, opposite-facing contact, near-coplanar GPU depth artifacts, or transient animation intersections. The geometry uses intentional structural joins. The lawn, pool and furnishings are separate materials; no texture atlases are needed. Verify camera near/far planes, transparency, collision, and animation in your actual Godot project. No Godot runtime was available for testing.

## Source
`generate.py` and `mesh_cleanup.py` reproduce the GLB and previews with Python, NumPy, trimesh, Shapely and VTK; set `NO_RENDER=1` to export without VTK rendering. Previews show the actual model geometry at settled phases.

## V4 targeted skylight repair
The roof window uses six separate opaque blue panes on a recessed dark backing. This removes the original double-sided transparent glass and coincident glass/base boundary. The panes are decorative (not see-through); the existing roof slab is unchanged. All other meshes, stage transforms, and animation data remain identical to V3. To reproduce V4, run the included original generate.py, then `python fix_skylight.py nightline_mansion_v3.glb nightline_mansion_v4.glb`. The included V3 overview previews and audit describe the original geometry; skylight_detail.png shows the updated geometry. Runtime flicker testing in Godot/Meshy remains required.
