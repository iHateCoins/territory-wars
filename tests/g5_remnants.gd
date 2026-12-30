extends SceneTree

const Props = preload("res://spokane/remnants.gd")
const Plan = preload("res://spokane/planting.gd")

func _initialize():
	check.call_deferred()

func check():
	var props = Props.new()
	for k in 4:
		for variant in 2:
			var mesh = props.prototype(k,variant)
			for v in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				assert(Vector2(v.x,v.z).length()<=Props.RADIUS[k])
	var ring = [[0,0],[430,0],[430,320],[0,320]]
	var pond = [[140,0],[190,0],[190,320],[140,320]]
	var green = [[300,0],[430,0],[430,320],[300,320]]
	var data = {"blocks":[{"poly":ring,"holes":[pond]}],"roads":[[[0,0],[430,320]]],
		"areas":[{"poly":green,"tags":{"leisure":"park"}}]}
	var profile = {"size":Vector2(430,320),"seed":93,"data":data,"remnants":1.0}
	props.plan(profile,[],[])
	assert(props.sites.size()>10)
	var snapshot = props.sites.duplicate(true)
	props.plan(profile,[],[])
	assert(props.sites==snapshot)
	for s in props.sites:
		var r = Props.RADIUS[s.kind]
		assert(s.p.x+r<300 and (s.p.x+r<140 or s.p.x-r>190))
		assert(s.p.distance_to(Geometry2D.get_closest_point_to_segment(s.p,Vector2.ZERO,profile.size))>8+r)
	profile.remnants = 0
	props.plan(profile,[],[])
	assert(props.sites.is_empty())
	var city = preload("res://spokane/downtown.tscn").instantiate()
	city.war.save_path = ""
	city.war.fresh = true
	root.add_child(city)
	var index = Plan.new()
	index.index_map(city.profile,city.decor.furniture.sites)
	for plant in city.vegetation.layout.sites:
		index.reserve(plant.p,plant.r)
	for s in city.remnants.sites:
		assert(index.clear(s.p,Props.RADIUS[s.kind]))
		index.reserve(s.p,Props.RADIUS[s.kind])
	var total = 0
	for group in city.get_node("Remnants").get_children():
		total += group.multimesh.instance_count
	assert(total==city.remnants.sites.size() and city.remnants.counts.min()>0)
	print("G5.3 PASS ",city.remnants.counts," synthetic lots ",snapshot.size())
	quit()
