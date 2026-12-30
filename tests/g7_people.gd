# After importing, run godot --headless -s tests/g7_people.gd --quit-after 120
extends SceneTree

func _initialize():
	check.call_deferred()

func check():
	var city = preload("res://spokane/downtown.tscn").instantiate()
	city.war.save_path = ""
	city.war.fresh = true
	root.add_child(city)
	await physics_frame
	var hero = city.model
	assert(hero.get_node(hero.skeleton)==hero.rig)
	assert(hero.skin.get_bind_count()==16 and hero.rig.get_bone_count()==16)
	var life = city.life
	var civ = life.walkers.filter(func(n): return not n.member)[0].body
	var guard = life.walkers.filter(func(n): return n.member and n.body.visible)[0]
	assert(not civ.armed and guard.body.armed and hero.hero)
	for actor in [hero,civ,guard.body]:
		assert(actor.mesh.get_surface_count()==1)
		var a = actor.mesh.surface_get_arrays(0)
		var weights = a[Mesh.ARRAY_WEIGHTS]
		assert(weights.size()==a[0].size()*4)
		for i in range(0,weights.size(),4):
			assert(absf(weights[i]+weights[i+1]-1.0)<0.00004) # Packed 16-bit weights.
		for dir in [Vector3.ZERO,Vector3.FORWARD*1.7,Vector3.RIGHT*5,Vector3.BACK*10]:
			for step in 30:
				actor.pose(1.0/60,dir)
				actor.rig.force_update_all_bone_transforms()
				for bone in 16:
					assert(actor.rig.get_bone_global_pose(bone).is_finite())
				var left = actor.rig.get_bone_pose_rotation(3)*Vector3.DOWN
				assert(left.is_normalized())
	city.war.shoot()
	assert(hero.kick>0 and city.war.shots.size()>0)
	hero.pose(0.01,Vector3.RIGHT*5)
	assert(hero.ready_weight==1.0)
	var torso = city.impact.ragdoll(city.player.position,hero,Vector3.RIGHT,0.25)
	assert(torso!=null and city.impact.dolls.back().model.mesh==hero.mesh)
	city.impact.update(0.3)
	assert(city.impact.dolls.is_empty())
	var car = life.cars[0]
	life.begin_boarding(car)
	life.riding = car
	life.animate_driver(0.1)
	assert(life.boarding.mesh==hero.mesh)
	life.animate_driver(0.31)
	assert(life.boarding==null)
	life.riding = null
	print("G7 PASS ",life.walkers.size()," walkers, ",life.models.size()," cached meshes")
	quit()
