extends SceneTree

const Ads = preload("res://spokane/billboards.gd")

func _initialize():
	check.call_deferred()

func check():
	var ads = Ads.new()
	var roof = PackedVector2Array([Vector2(0,0),Vector2(25,0),Vector2(25,20),Vector2(0,20)])
	var p = Vector2(12,19)
	assert(ads.fits(roof,p,Vector2.RIGHT,Vector2.UP,6,3,[]))
	assert(not ads.fits(roof,p,Vector2.RIGHT,Vector2.UP,6,3,[Vector2(9,15)]))
	var notch = PackedVector2Array([Vector2(0,0),Vector2(10,0),Vector2(10,17),Vector2(12,17),Vector2(12,0),Vector2(25,0),Vector2(25,20),Vector2(0,20)])
	assert(not ads.fits(notch,p,Vector2.RIGHT,Vector2.UP,6,3,[]))
	var city = preload("res://spokane/downtown.tscn").instantiate()
	city.war.save_path = ""
	city.war.fresh = true
	root.add_child(city)
	var occ = city.occlusion
	var atlas = occ.solid.get_shader_parameter("brands")
	assert(atlas==occ.ghost.get_shader_parameter("brands") and atlas.get_width()==1024)
	var notices = occ.solid.get_shader_parameter("notices")
	assert(notices==occ.ghost.get_shader_parameter("notices"))
	assert(notices.get_width()==1024 and notices.get_height()==Ads.NOTICES*256)
	ads = city.facade.ads
	assert(ads.counts.min()>0)
	var signs = {}
	for site in ads.sites:
		assert(not signs.has(site.id))
		signs[site.id] = site.brand
		assert(ads.fits(occ.footprints[site.id],site.p,site.right,site.right.orthogonal(),site.half,site.depth,[]))
		for other in ads.sites:
			assert(site.id==other.id or site.p.distance_to(other.p)>=30)
	var vertices = 0
	for node in city.get_children():
		if node is MeshInstance3D and node.material_override==occ.solid:
			for uv in node.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]:
				if uv.y>=Ads.FIRST:
					assert(signs[int(uv.x)]==int(uv.y)-Ads.FIRST)
					vertices += 1
	assert(vertices==6*signs.size())
	var first = ads.sites.filter(func(s): return s.brand>=Ads.COMMERCIAL)[0]
	var point = city.v(first.p)
	occ.update(point,point+Vector3(0,44,15),1.0)
	assert(occ.pixels.get_pixel(first.id,0).r==1.0)
	print("G9.2 PASS ",ads.counts," ",RenderingServer.get_current_rendering_method())
	quit()
