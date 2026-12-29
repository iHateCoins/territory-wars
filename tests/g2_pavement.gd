# After importing, run godot --headless -s tests/g2_pavement.gd --quit-after 120
extends SceneTree

func _initialize():
	check.call_deferred()

func check():
	var city = preload("res://spokane/downtown.tscn").instantiate()
	city.war.save_path = ""
	city.war.fresh = true
	root.add_child(city)
	var streets = city.get_node("Streets")
	assert(streets.get_child_count()==0) # No physics or individual prop nodes.
	assert(streets.mesh.get_surface_count()==1)
	var material = streets.material_override
	assert(material.shader == preload("res://spokane/pavement.gdshader"))
	assert(material.get_shader_parameter("aggregate").get_width()>0)
	var p = city.decor.pavement
	assert(city.decor.crossings>0 and p.drains>0 and p.covers>0)
	assert(p.repairs>0 and p.fractures>0 and p.curb_length>0)
	var graph = {}
	for line in city.CITY.roads:
		for j in range(1,line.size()):
			var a = Vector2(line[j-1][0],line[j-1][1])
			var b = Vector2(line[j][0],line[j][1])
			if a==b:
				continue
			if not graph.has(a):
				graph[a] = {}
			if not graph.has(b):
				graph[b] = {}
			graph[a][b] = true
			graph[b][a] = true
	var lots = p.islands(graph,city.geo.size)
	for lot in lots:
		var poly = p.rounded(lot.poly)
		assert(not Geometry2D.is_polygon_clockwise(poly))
		assert(not Geometry2D.triangulate_polygon(poly).is_empty())
		for a in graph:
			for b in graph[a]:
				if a.x>b.x or (a.x==b.x and a.y>b.y):
					continue
				var bounds = Rect2(a,Vector2.ZERO).expand(b).grow(5.0)
				if not bounds.intersects(lot.bounds):
					continue
				var side = a.direction_to(b).orthogonal()
				for lane in [-4.45,0.0,4.45]:
					var x = a+side*lane
					var y = b+side*lane
					assert(not Geometry2D.is_point_in_polygon(x,poly))
					assert(not Geometry2D.is_point_in_polygon(y,poly))
					for i in poly.size():
						assert(Geometry2D.segment_intersects_segment(x,y,poly[i-1],poly[i])==null)
	print("G2 PASS ", RenderingServer.get_current_rendering_method(), "  lots ",lots.size(),"  crossings ",city.decor.crossings,"  drains ",p.drains,"  covers ",p.covers)
	quit()
