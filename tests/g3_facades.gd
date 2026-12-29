# After importing, run godot --headless -s tests/g3_facades.gd --quit-after 120
extends SceneTree

func _initialize():
	check.call_deferred()

func check():
	var city = preload("res://spokane/downtown.tscn").instantiate()
	city.war.save_path = ""
	city.war.fresh = true
	root.add_child(city)
	var occ = city.occlusion
	var facade = city.facade
	var count = occ.footprints.size()
	var batches = 0
	var windows = 0
	for node in city.get_children():
		if not node is MeshInstance3D or node.material_override!=city.buildings_mat:
			continue
		assert(node.mesh.get_surface_count()==1)
		assert(node.get_node("StaticCaster").mesh==node.mesh)
		var solid = batches==0
		assert(node.find_children("*","StaticBody3D",true,false).size()==int(solid))
		var mesh = node.mesh.surface_get_arrays(0)
		var tags = mesh[Mesh.ARRAY_TEX_UV]
		var uv = mesh[Mesh.ARRAY_TEX_UV2]
		assert(tags.size()==uv.size())
		var seen = {}
		for i in range(0,tags.size(),3):
			var t = tags[i]
			assert(t==tags[i+1] and t==tags[i+2])
			assert(t.x>=0 and t.x<count and t.x==round(t.x))
			assert((t.y==0)==solid)
			seen[t.x] = true
			if t.y>=facade.WINDOW and t.y<facade.LIGHT:
				windows += 1
				assert(uv[i]!=uv[i+1] and uv[i]!=uv[i+2])
		assert(seen.size()==count)
		batches += 1
	assert(batches==2 and windows==2*facade.openings)
	assert(facade.entries>0 and facade.panels>0 and facade.skylights>0)
	for param in ["windows","envelope","fade_map"]:
		var tex = occ.solid.get_shader_parameter(param)
		assert(tex.get_width()>0 and tex==occ.ghost.get_shader_parameter(param))
	var p = occ.footprints[0]
	var idx = Geometry2D.triangulate_polygon(p)
	var target = city.v((p[idx[0]]+p[idx[1]]+p[idx[2]])/3.0)
	occ.update(target,target+Vector3(0,50,20),1.0)
	assert(occ.solid.next_pass==occ.ghost and occ.pixels.get_pixel(0,0).r==1.0)
	occ.update(Vector3(-500,0,-500),Vector3(-500,50,-480),1.0)
	assert(occ.solid.next_pass==null and occ.pixels.get_pixel(0,0).r==0.0)
	print("PASS G3 ",count," buildings, ",facade.openings," openings, ",facade.entries," entrances, ",facade.panels," solar arrays, ",facade.skylights," skylights")
	quit()
