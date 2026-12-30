extends SceneTree

func _initialize():
	check.call_deferred()

func check():
	var city = preload("res://spokane/downtown.tscn").instantiate()
	city.war.fresh = true
	city.war.ground = true
	city.war.save_path = ""
	root.add_child(city)
	var ink = city.ink
	var node = city.get_node("StreetInk")
	var mesh = node.mesh
	assert(mesh.get_surface_count()==1 and node.get_child_count()==0)
	assert(mesh.surface_get_array_len(0)==ink.sites.size()*6)
	assert(ink.material.get_shader_parameter("fade_map")==city.occlusion.mask)
	var counts = [0,0,0,0,0,0]
	var claims = {}
	for s in ink.sites:
		counts[s.row] += 1
		if s.row>=ink.POSTER:
			assert(s in ink.walls and s.id<city.occlusion.footprints.size())
			continue
		var p = Vector2(s.p.x,s.p.z)
		assert(Geometry2D.is_point_in_polygon(p,city.blocks[s.id]))
		if s.row==ink.PAUL: assert(ink.readable(city,s))
		if s.row==ink.CLAIM:
			assert(not claims.has(s.id))
			claims[s.id] = true
	assert(counts.min()>0 and counts[ink.PAUL]==1)
	assert(claims.size()==city.blocks.size())
	var neutral = city.war.start.NEUTRAL
	var block = city.owners.find(neutral)
	assert(block>=0 and ink.pixels.get_pixel(block,0).a==0)
	for team in [0,1,neutral]:
		city.owners[block] = team
		city.radar.update_map()
		var expected = Color.TRANSPARENT if team==neutral else city.COLORS[team]
		assert(ink.pixels.get_pixel(block,0).to_rgba32()==expected.to_rgba32())
		assert(node.mesh==mesh)
	var again = preload("res://spokane/street_ink.gd").new()
	again.walls = ink.walls.duplicate(true)
	again.plan(city)
	assert(again.sites==ink.sites)
	print("G9.3 PASS ",counts," ",RenderingServer.get_current_rendering_method())
	quit()
