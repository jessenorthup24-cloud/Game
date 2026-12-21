extends SceneTree
func _init():
	VehicleDB.catalog_path = "res://gameplay/tests/_tmpveh/catalog.json"
	VehicleDB.reload()
	print(VehicleDB.catalog().keys())
	var e = VehicleDB.model_entry("car_001")
	print(e.get("scene"), " exists=", ResourceLoader.exists(e.get("scene","x")))
	quit()
