# After import, godot --headless -s tests/g5_vegetation.gd --quit-after 120
extends SceneTree

const Plan = preload("res://spokane/planting.gd")
const Geo = preload("res://spokane/geography.gd")
const Paving = preload("res://spokane/pavement.gd")

func _initialize():
	check.call_deferred()

func outside(p,poly,r):
	assert(not Geometry2D.is_point_in_polygon(p,poly))
	for i in poly.size():
		assert(p.distance_to(Geometry2D.get_closest_point_to_segment(p,poly[i-1],poly[i]))>=r-0.001)

func check():
	# A projected park with a courtyard, water, parking, a diagonal road
	# and an occupied footprint. No blocks or Spokane metadata are needed.
	var park = [[3,4],[153,4],[153,108],[3,108],[3,4]]
	var court = [[80,18],[100,18],[100,34],[80,34]]
	var water = [[112,50],[145,50],[145,94],[112,94]]
	var paved = [[8,61],[39,61],[39,102],[8,102]]
	var house = [[47,19],[61,21],[57,36],[43,31]]
	var data = {"roads":[[[0,2],[155,102]]],"buildings":[house],"areas":[
		{"poly":park,"holes":[court],"tags":{"leisure":"park"}},
		{"poly":water,"tags":{"natural":"water"}},
		{"poly":paved,"tags":{"amenity":"parking"}}]}
	var profile = {"size":Vector2(158,112),"seed":12013,"data":data,"vegetation":{"conifers":0.0}}
	var plan = Plan.new()
	plan.plan(profile)
	assert(plan.counts[Plan.TREE]>0 and plan.counts[Plan.PINE]==0)
	assert(plan.counts[Plan.SHRUB]>0 and plan.counts[Plan.TUFT]>0)
	var old = plan.sites.duplicate(true)
	plan.plan(profile)
	assert(old==plan.sites)
	for site in plan.sites:
		assert(Geometry2D.is_point_in_polygon(site.p,Geo.polygon(park)))
		for shape in [court,water,paved,house]:
			outside(site.p,Geo.polygon(shape),site.r)
		var nearest = Geometry2D.get_closest_point_to_segment(site.p,Vector2(0,2),Vector2(155,102))
		assert(nearest.distance_to(site.p)>=Paving.HALF+Paving.WALK+site.r)
	var mask = plan.ground_mask().get_image()
	assert(mask.get_pixel(24,24).r>0.99)
	for point in [Vector2i(88,22),Vector2i(123,57),Vector2i(25,69),Vector2i(53,27)]:
		assert(mask.get_pixel(point.x*2,point.y*2).r==0)
	profile.vegetation.conifers = 1.0
	plan.plan(profile)
	assert(plan.counts[Plan.PINE]>0 and plan.counts[Plan.TREE]==0)
	profile.vegetation.density = 0.0
	plan.plan(profile)
	assert(plan.sites.is_empty())
	var city = preload("res://spokane/downtown.tscn").instantiate()
	city.war.save_path = ""
	city.war.fresh = true
	root.add_child(city)
	var generated = city.vegetation.layout
	var total = 0
	for group in city.get_node("Vegetation").get_children():
		assert(group is MultiMeshInstance3D and group.get_child_count()==0)
		total += group.multimesh.instance_count
	assert(total==generated.sites.size() and generated.counts.min()>0)
	assert(generated.zones.is_empty())
	for site in generated.sites:
		for b in city.occlusion.bounds.size():
			if city.occlusion.bounds[b].grow(site.r).has_point(site.p):
				outside(site.p,city.occlusion.footprints[b],site.r)
	print("G5.1 PASS ",RenderingServer.get_current_rendering_method()," counts ",generated.counts," synthetic park ",old.size())
	quit()
