# godot --headless -s tests/g5_weathering.gd --quit-after 120
extends SceneTree

func _initialize():
	check.call_deferred()

func check():
	var city = preload("res://spokane/downtown.tscn").instantiate()
	city.war.save_path = ""
	city.war.fresh = true
	root.add_child(city)
	var streets = city.get_node("Streets")
	var materials = [streets.material_override,city.buildings_mat,city.occlusion.ghost]
	var offset = materials[0].get_shader_parameter("weather_offset")
	var original = streets.mesh
	var plant_state = city.vegetation.layout.rng.state
	var road_state = city.decor.pavement.rng.state
	var nodes = city.get_child_count()
	for mat in materials:
		assert(is_equal_approx(mat.get_shader_parameter("degradation"),city.profile.degradation))
		assert(mat.get_shader_parameter("weather_offset")==offset)
	for level in [-0.5,0.0,0.4,1.0,4.0]:
		city.apply_weathering(level)
		for mat in materials:
			assert(is_equal_approx(mat.get_shader_parameter("degradation"),clampf(level,0,1)))
			assert(mat.get_shader_parameter("weather_offset")==offset)
		assert(city.get_child_count()==nodes and streets.mesh==original)
	assert(city.vegetation.layout.rng.state==plant_state)
	assert(city.decor.pavement.rng.state==road_state)
	var source = city.profile
	city.profile = {"seed":source.seed+1}
	city.apply_weathering(0.7)
	assert(materials[0].get_shader_parameter("weather_offset")!=offset)
	city.profile = source
	city.apply_weathering(source.degradation)
	assert(materials[0].get_shader_parameter("weather_offset")==offset)
	print("G5.2 PASS ",RenderingServer.get_current_rendering_method()," wear ",source.degradation)
	quit()
