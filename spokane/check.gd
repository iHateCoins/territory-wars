extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var world = load("res://spokane/downtown.tscn").instantiate()
	world.war.save_path = ""
	root.add_child(world)
	await physics_frame
	await physics_frame
	var start = world.player.position
	var hits = 0
	for dir in [Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD,Vector3.BACK]:
		world.player.position = start
		var collision = world.player.move_and_collide(dir*90)
		print(dir," distance ",world.player.position.distance_to(start))
		if collision:
			hits += 1
	world.player.position = start
	world.chart.show()
	await process_frame
	await physics_frame
	print("Hits ",hits," district ",world.district+1)
	quit(0 if hits>=1 and world.district==16 else 1)
