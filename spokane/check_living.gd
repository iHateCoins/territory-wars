extends SceneTree

var failed := false
func verify(value, label):
	print(label,": ",value)
	if not value:
		failed = true

func _initialize():
	run.call_deferred()

func run():
	var world = load("res://spokane/downtown.tscn").instantiate()
	world.war.save_path = ""
	root.add_child(world)
	await physics_frame
	await physics_frame
	world.set_physics_process(false)
	Engine.physics_ticks_per_second = 600
	Engine.max_fps = 600
	var life = world.life
	print(world.prompt.text)
	verify(life.walkers.size()>700 and world.war.roster.size()==550 and life.cars.size()==56,"Population")
	var first_walker = life.walkers[2].body.position
	life.request = KEY_F
	print(life.tick(0.016,0,0))
	verify(life.walkers[96].met,"Talk")
	verify(life.walkers[2].body.position!=first_walker,"Pedestrian movement")
	life.request = KEY_F
	verify("again" in life.tick(0.016,0,0),"Recognizes player")
	life.request = KEY_E
	life.tick(0.016,0,0)
	verify(life.riding!=null and not world.player.visible,"Enter")
	if life.riding==null:
		quit(1)
		return
	var start = world.player.position
	for i in 60:
		life.drive(1.0/60,0,1,false)
	print(start,world.player.position,life.speed)
	verify(start.distance_to(world.player.position)>4,"Forward")
	var heading = life.riding.body.rotation.y
	life.drive(1.0/60,1,1,false)
	verify(life.riding.body.rotation.y!=heading,"Steering")
	life.exit_car()
	verify(life.riding!=null,"Exit blocked at speed")
	for i in 40:
		life.drive(1.0/60,0,0,true)
	life.exit_car()
	verify(life.riding==null and world.player.visible,"Brake and exit")
	life.reset()
	verify(world.player.position==world.START,"Reset")
	var previous = []
	for car in life.cars:
		previous.append(car.offset)
	for j in 3:
		for k in 600:
			life.traffic(0.1)
			await physics_frame
		var count = 0
		for i in range(0,life.cars.size(),2):
			if previous[i]!=life.cars[i].offset:
				count += 1
			previous[i] = life.cars[i].offset
		print("Cars moving during minute ",j+1,": ",count)
		verify(count==28,"Traffic flow")
	quit(1 if failed else 0)
