# After importing, run godot --headless -s tests/g4_details.gd --quit-after 120
extends SceneTree

func _initialize():
	check.call_deferred()

func check():
	var city = preload("res://spokane/downtown.tscn").instantiate()
	city.war.save_path = ""
	city.war.fresh = true
	root.add_child(city)
	var decor = city.decor
	var f = decor.furniture
	assert(decor.relays>0 and decor.ducts>0 and decor.relays+decor.ducts==decor.equipment)
	assert(f.signals>0 and f.signals<=decor.crossings)
	assert(f.kiosks>0 and f.planters>0 and f.benches>0 and f.bins>0)
	assert(f.sites.size()==f.signals+decor.lamps+f.benches+f.planters+f.kiosks+f.bins)
	var streets = city.get_node("Streets")
	assert(streets.mesh.get_surface_count()==1 and streets.get_child_count()==0)
	var closest = INF
	for site in f.sites:
		for line in city.CITY.roads:
			for j in range(1,line.size()):
				var a = Vector2(line[j-1][0],line[j-1][1])
				var b = Vector2(line[j][0],line[j][1])
				if a!=b:
					var near = Geometry2D.get_closest_point_to_segment(site.point,a,b)
					closest = minf(closest,near.distance_to(site.point))
		assert(f.clear_crossing(city.v(site.point),1.75))
	print("Nearest fixture to road center ",closest)
	assert(closest>=decor.pavement.HALF+0.38)
	print("G4 PASS ",f.sites.size()," fixtures, ",f.signals," signals, ",decor.relays," relays, ",decor.ducts," ducts")
	quit()
