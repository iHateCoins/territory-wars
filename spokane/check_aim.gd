extends SceneTree

var failed := false

func verify(ok,label):
	print(label,"   ",ok)
	failed = failed or not ok

func _initialize():
	run.call_deferred()

func run():
	var scene = load("res://spokane/downtown.tscn").instantiate()
	scene.war.save_path = ""
	root.add_child(scene)
	await physics_frame
	await physics_frame
	scene.set_physics_process(false)
	var war = scene.war
	var pos = scene.player.position
	verify(scene.zoom==44,"Default camera height unchanged")
	var wheel = InputEventMouseButton.new()
	wheel.pressed = true
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	for i in 20:
		scene._input(wheel)
	verify(scene.zoom==16,"Scroll in to half the old minimum")
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	for i in 20:
		scene._input(wheel)
	verify(scene.zoom==74,"Scroll out with the same 58 m range")
	scene.zoom = 90
	verify(scene.zoom==74,"Clamp legacy camera height")
	for height in [16,44,74]:
		scene.zoom = height
		scene._physics_process(0.016)
		for dir in [Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD,Vector3.BACK]:
			scene.face_pointer(scene.camera.unproject_position(pos+Vector3.UP*1.3+dir*8))
			verify((-scene.model.basis.z).dot(dir)>0.999,"Facing %s at %d" % [dir,height])
	war.shots.clear()
	war.fronts.scan_in = 10
	var click = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = scene.camera.unproject_position(pos+Vector3.UP*1.3+Vector3.RIGHT*10)
	click.pressed = true
	scene._input(click)
	click.pressed = false
	scene._input(click)
	var key = InputEventKey.new()
	key.keycode = KEY_W
	key.pressed = true
	Input.parse_input_event(key.duplicate())
	Input.flush_buffered_events()
	scene._physics_process(0.016)
	verify(scene.player.position.z<pos.z and scene.aim.x>0.99,"Move north while aiming east")
	verify(war.shots.size()==1 and not scene.trigger,"Quick click between ticks")
	key.pressed = false
	Input.parse_input_event(key.duplicate())
	Input.flush_buffered_events()
	click.pressed = true
	scene._input(click)
	scene._physics_process(0.016)
	verify(war.shots.size()==1,"Cooldown")
	scene._physics_process(0.35)
	verify(war.shots.size()>=1 and war.cooldown>0.3,"Held fire")
	key.keycode = KEY_M
	key.pressed = true
	scene._input(key)
	verify(scene.chart.visible and not scene.trigger,"Map cancels fire")
	scene._input(key)
	scene.player.position = pos
	war.shots.clear()
	var near = war.roster[0]
	var far = war.roster[1]
	near.body.position = pos+Vector3.LEFT*8
	far.body.position = pos+Vector3.LEFT*12
	for n in scene.life.walkers:
		if not n.member:
			n.body.hide()
	war.fronts.reindex()
	scene.aim = Vector3.LEFT
	war.shoot()
	war.advance_shots(0.09)
	verify(near.hp==60 and far.hp==60 and war.shots.size()==1,"Travel time")
	war.advance_shots(0.2)
	verify(near.hp==40 and far.hp==60 and war.shots.is_empty(),"Swept hit on first rival")
	war.shoot()
	war.advance_shots(0.07)
	near.body.position.z += 2
	war.advance_shots(0.3)
	verify(near.hp==40 and far.hp==40,"Dodge exposes second target")
	scene.aim = Vector3.FORWARD
	near.body.position = pos+Vector3.FORWARD*12
	war.shoot()
	war.advance_shots(0.4)
	verify(near.hp==40 and war.shots.is_empty(),"Building stops shot")
	scene.aim = (scene.life.cars[33].body.position-pos).normalized()
	near.body.position = pos+scene.aim*10
	war.shoot()
	war.advance_shots(0.4)
	verify(near.hp==40 and war.shots.is_empty(),"Parked car stops shot")
	# The same civilian should intercept a round travelling either way.
	var pop = scene.life.pop
	var civ = pop.civilians[16][0]
	civ.body.show()
	civ.body.position = pos+Vector3.LEFT*4
	near.body.position = pos+Vector3.LEFT*8
	far.body.position = pos+Vector3.LEFT*12
	war.fronts.reindex()
	var reputation = war.respect
	verify(reputation==2,"Two nonfatal enemy hits earn two points")
	var losses = pop.civilian_losses
	var health = war.hp
	scene.aim = Vector3.LEFT
	war.shoot()
	war.advance_shots(0.3)
	verify(civ.hp==10 and near.hp==40 and war.shots.is_empty(),"Pedestrian stops player round before rival")
	civ.hp = 30
	var ally = war.roster[32]
	ally.body.position = pos+Vector3.LEFT*2
	war.fronts.reindex()
	war.launch(ally.body.position,Vector3.LEFT,12,Color.WHITE,ally.team,false,ally)
	war.advance_shots(0.3)
	verify(civ.hp==18 and near.hp==40 and war.shots.is_empty(),"Pedestrian stops allied round before rival")
	ally.body.position = pos+Vector3.BACK*4
	war.launch(near.body.position,Vector3.RIGHT,12,Color.WHITE,near.team,false,near)
	war.advance_shots(0.3)
	verify(civ.hp==6 and war.hp==health and war.shots.is_empty(),"Pedestrian stops enemy round before player")
	war.launch(near.body.position,Vector3.RIGHT,12,Color.WHITE,near.team,false,near)
	war.advance_shots(0.3)
	verify(not civ.body.visible and civ in pop.pending and pop.civilian_losses==losses+1 and war.hp==health and war.respect==reputation-1,"Fatal NPC hit stops round and preserves player reputation")
	war.launch(near.body.position,Vector3.RIGHT,12,Color.WHITE,near.team,false,near)
	war.advance_shots(0.3)
	verify(war.hp==health-12,"Next shot clears the now empty lane")
	ally.body.position = pos+Vector3.LEFT*4
	war.fronts.reindex()
	war.shoot()
	war.advance_shots(0.3)
	verify(ally.team==war.org.team and ally.hp==40 and near.hp==40 and war.hp==health-12,"Ally intercepts player round without self damage")
	war.launch(ally.body.position,Vector3.RIGHT,12,Color.WHITE,ally.team,false,ally)
	war.advance_shots(0.3)
	verify(war.hp==health-24 and ally.hp==40,"Allied shooter can hit player but not self")
	war.launch(far.body.position,Vector3.RIGHT,12,Color.WHITE,far.team,false,far)
	war.advance_shots(0.3)
	verify(near.team==far.team and near.hp==28 and far.hp==40 and ally.hp==40,"Same-gang NPC blocks friendly shot")
	verify(war.respect==reputation-2 and ally.reputation==-2 and far.reputation==-1 and near.reputation==-3,"Each shooter owns their penalties")
	ally.hp = 20
	war.shoot()
	war.advance_shots(0.3)
	verify(war.respect==reputation-5,"Fatal ally shot costs three only")
	near.hp = 20
	war.fronts.reindex()
	war.shoot()
	war.advance_shots(0.3)
	verify(war.respect==reputation-2,"Enemy kill earns three")
	quit(1 if failed else 0)

