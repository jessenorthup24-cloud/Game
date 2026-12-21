extends "res://game/main.gd"
## Park the car behind a wall to check the X-ray silhouette.
func _ready() -> void:
	Game.seen_howto = true   # keep the How-to-play storybook from pausing tests
	super._ready()
	traffic.enabled = false
	player.place_at(Transform3D(Basis.IDENTITY, Vector3(0, 0.2, -30)))
	cam.set_target(player)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(14, 9, 4)
	mi.mesh = bm
	mi.material_override = GP.mat(Color(0.9, 0.75, 0.6))
	add_child(mi)
	mi.global_position = Vector3(0, 4.5, -24)
