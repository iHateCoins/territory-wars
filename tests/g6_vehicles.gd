# After import, godot --headless -s tests/g6_vehicles.gd --quit-after 120
extends SceneTree

func _initialize():
	check.call_deferred()

func check():
	var city = preload("res://spokane/downtown.tscn").instantiate()
	city.war.save_path = ""
	city.war.fresh = true
	root.add_child(city)
	var life = city.life
	var counts = [0,0,0,0]
	for car in life.cars:
		var view = car.view
		assert(view==car.body.get_child(0))
		assert(car.body.get_child(1).shape.size==Vector3(1.94,1.55,4.36))
		counts[view.kind] += 1
		if counts[view.kind]>1: continue
		assert(view.mesh.get_surface_count()==1)
		var data = view.mesh.surface_get_arrays(0)
		var uv = data[Mesh.ARRAY_TEX_UV]
		var pivot = data[Mesh.ARRAY_TEX_UV2]
		var wheels = {}
		var finishes = {}
		for i in uv.size():
			assert(view.custom_aabb.has_point(data[0][i]))
			finishes[int(uv[i].x)] = true
			if uv[i].y>0:
				wheels[pivot[i]] = true
				assert(absf(uv[i].y-view.Coach.RADII[view.kind])<0.001)
		assert(wheels.size()==4 and finishes.size()==7)
		var clone = preload("res://spokane/vehicle.gd").new()
		clone.setup(view.mesh,view.kind)
		assert(clone.material_override!=view.material_override)
		var step = Transform3D(Basis.IDENTITY,Vector3.FORWARD*0.24)
		clone.update_motion(step,0.05,true,1,true)
		assert(clone.braking and clone.steering<0.0 and clone.roll>0)
		assert(clone.material_override.get_shader_parameter("braking"))
		assert(not view.braking and view.roll==0.0)
		var angle = clone.roll
		clone.update_motion(step,0.2,true,0,false)
		assert(clone.steering==0 and clone.roll==angle and not clone.braking)
		clone.update_motion(Transform3D.IDENTITY,0.05,true,0,false)
		assert(absf(wrapf(clone.roll,-PI,PI))<0.001)
		clone.update_motion(step,0.05,false,0,false)
		clone.update_motion(step,0.05,false,0,false)
		assert(clone.braking)
		clone.update_motion(step,0.05,false,0,false,false)
		assert(not clone.braking)
		clone.free()
	assert(counts.min()>0)
	var parked = life.cars.filter(func(c): return c.parked)[0]
	life.riding = parked
	parked.motion = -parked.body.basis.z*3.0
	life.drive(1.0/60,1,0,true)
	assert(parked.motion.length()<3.0)
	life.reset()
	assert(parked.body.transform==parked.home)
	print("G6 PASS ",RenderingServer.get_current_rendering_method()," fleet ",counts)
	quit()
