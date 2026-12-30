# godot --headless -s tests/g8_impacts.gd --quit-after 90
extends SceneTree

const S = preload("res://spokane/hit_surfaces.gd")

func _initialize():
	check.call_deferred()

func check():
	var city = preload("res://spokane/downtown.tscn").instantiate()
	city.war.save_path = ""
	city.war.fresh = true
	root.add_child(city)
	city.set_physics_process(false)
	await physics_frame
	var war = city.war
	var fx = war.impacts
	var surfaces = fx.surfaces
	var nodes = fx.get_child_count()
	var hits = {}
	var space = city.get_world_3d().direct_space_state
	# Cast against the real shell at the actual projectile elevation.
	for bucket in surfaces.edges.values():
		for edge in bucket:
			var n = edge.axis.cross(Vector3.UP)
			for t in [0.33,0.5,0.67,0.04,0.96]:
				var point = edge.a.lerp(edge.b,t)+Vector3.UP*1.3
				var ray = PhysicsRayQueryParameters3D.create(point+n*0.52,point-n*0.52,1)
				var hit = space.intersect_ray(ray)
				if hit.is_empty() or hit.position.distance_to(point)>0.01: continue
				var contact = surfaces.facade(hit.position,hit.normal)
				if contact.id>=0: hits[contact.kind] = hit
			if hits.size()==4: break
		if hits.size()==4: break
	assert(hits.size()==4)
	for kind in [S.CONCRETE,S.BRICK,S.GLASS,S.METAL]:
		var hit = hits[kind]
		fx.hit_world(hit,-hit.normal,hit.position)
		assert(fx.bits.back().kind==kind)
	fx.advance(0.016)
	assert(fx.sparks.visible_instance_count>0 and fx.fragments.visible_instance_count>0)
	assert(fx.marks.size()==4)
	var id = fx.marks.back().id
	fx.fade.fill(Color.BLACK)
	fx.draw_marks()
	assert(fx.scars.visible_instance_count==4)
	fx.fade.set_pixel(id,0,Color.WHITE)
	fx.draw_marks()
	assert(fx.scars.visible_instance_count<4)
	fx.fade.fill(Color.BLACK)
	fx.advance(36.0)
	assert(fx.marks.is_empty() and fx.scars.visible_instance_count==0)
	# Verify the actual sweep consumes a round on a wall, without a ricochet.
	var hit = hits[S.GLASS]
	var start = hit.position+hit.normal*0.25-Vector3.UP*1.3
	city.player.position = start
	war.launch(start,-hit.normal,20,Color.GOLD,war.org.team,true)
	war.advance_shots(0.015)
	assert(war.shots.is_empty() and fx.marks.size()==1)
	var car = city.life.cars[0].body
	var n = car.global_basis.x
	var p = car.to_global(Vector3(0.97,1.3,0))
	var contact = surfaces.vehicle(car,p,n,-n)
	assert(contact.kind==S.GLASS and contact.body==car)
	fx.hit_world({"collider":car,"position":p,"normal":n},-n,p)
	var local = fx.marks.back().xf
	var original = car.global_transform*local
	car.position += Vector3.RIGHT*2
	fx.draw_marks()
	assert((car.global_transform*local).origin.is_equal_approx(original.origin+Vector3.RIGHT*2))
	# One fast fragment strikes the asphalt, without a second projectile.
	fx.advance(36)
	var line = city.CITY.roads[0]
	var street = city.v(line[0],1.3)
	assert(surfaces.ground(street)==S.Paving.ROAD)
	fx.burst(S.METAL,street,Vector3.RIGHT,Vector3.LEFT)
	for i in 12: fx.advance(1.0/60)
	assert(fx.bits.any(func(bit):return bit.kind==S.ASPHALT))
	assert(war.shots.is_empty())
	fx.advance(36)
	fx.hit_person(street,Vector3.RIGHT,street+Vector3.RIGHT*150)
	assert(fx.marks.is_empty())
	fx.blood_enabled = false
	fx.hit_person(street,Vector3.RIGHT,street)
	assert(fx.marks.is_empty())
	fx.blood_enabled = true
	for i in 100:
		fx.hit_person(street,Vector3.RIGHT,street)
	fx.advance(0.01)
	assert(fx.bits.size()==fx.MAX_BITS and fx.marks.size()==fx.MAX_MARKS)
	assert(fx.get_child_count()==nodes and fx.puffs.size()==fx.MAX_PUFFS)
	fx.advance(36)
	assert(fx.marks.is_empty() and fx.bits.is_empty())
	assert(fx.fragments.visible_instance_count==0 and fx.sparks.visible_instance_count==0)
	for item in fx.puffs: assert(not item.node.visible)
	print("G8.2 PASS ",RenderingServer.get_current_rendering_method()," six surfaces, sweep, fade, vehicle and pool limits")
	quit()
