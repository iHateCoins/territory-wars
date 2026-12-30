extends SceneTree

func _initialize():
	check.call_deferred()

func check():
	var city = preload("res://spokane/downtown.tscn").instantiate()
	city.war.save_path = ""
	city.war.fresh = true
	root.add_child(city)
	city.set_physics_process(false)
	var war = city.war
	var fx = war.gunfire
	var count = fx.get_child_count()
	var origin = Vector3(-25,0,-25)
	var dir = Vector3.RIGHT
	city.player.position = origin
	city.aim = dir
	war.shoot()
	assert(war.shots.size()==1 and is_equal_approx(war.cooldown,0.34))
	var shot = war.shots[0]
	assert(shot.pos==origin and shot.dir==dir and shot.damage==20 and shot.personal)
	assert(shot.speed==46.0 and shot.time==1.55)
	var first = fx.bursts[0]
	assert(first.flare.visible and first.puff.visible and fx.lights[0].node.visible)
	assert(first.flare.basis.z.normalized().is_equal_approx(dir))
	assert(first.flare.position.distance_to(origin+dir*0.75+Vector3.UP*1.65)<0.25)
	assert(city.model.kick==1.0 and fx.shells[0].velocity.z>0)
	war.advance_shots(0.05)
	assert(shot.pos.is_equal_approx(origin+dir*2.3))
	assert(is_equal_approx(shot.speed,46.0*exp(-0.38*0.05)))
	fx.trace(war.shots,origin)
	assert(fx.traces.visible_instance_count==1)
	fx.advance(0.08)
	assert(not first.flare.visible and not fx.lights[0].node.visible and first.puff.visible)
	for i in 120:
		fx.advance(1.0/60.0)
		city.model.pose(1.0/60.0,Vector3.ZERO)
	assert(city.model.kick==0 and not first.puff.visible)
	assert(fx.shells[0].bounces==3 and fx.shells[0].node.visible)
	var resting = fx.shells[0].node.position
	fx.advance(1.0)
	assert(fx.shells[0].node.position==resting)
	war.advance_shots(1.6)
	assert(war.shots.is_empty())
	# Overflow the visual pools and fire an NPC round through the player's position.
	var npc = city.life.walkers.filter(func(n):return n.member and n.body.visible)[0]
	npc.body.position = origin-dir*3
	for i in 150:
		war.launch(origin,dir,20,Color.GOLD,war.org.team,i==149)
	war.launch(npc.body.position,dir,12,Color.RED,war.org.team+1,false,npc)
	assert(npc.body.kick>0 and war.shots.size()==151)
	war.advance_shots(0.03)
	fx.trace(war.shots,origin)
	assert(fx.traces.visible_instance_count==fx.TRACES)
	assert(fx.lights.filter(func(l):return l.node.visible).size()==fx.LIGHTS)
	war.advance_shots(0.04)
	assert(war.hp==88 and war.shots.size()==150)
	fx.advance(8.0)
	fx.trace([],origin)
	assert(fx.traces.visible_instance_count==0 and fx.get_child_count()==count)
	for node in fx.shells: assert(not node.node.visible)
	for burst in fx.bursts: assert(not burst.puff.visible and not burst.flare.visible)
	for lamp in fx.lights: assert(not lamp.node.visible)
	print("G8.1 PASS ",RenderingServer.get_current_rendering_method()," 151 shots, ",count," fixed effect nodes")
	quit()
