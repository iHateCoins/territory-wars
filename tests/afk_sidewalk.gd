extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var c = preload("res://spokane/downtown.tscn").instantiate()
	c.war.fresh = true
	c.war.ground = true
	c.war.save_path = ""
	root.add_child(c)
	c.set_physics_process(false)
	await physics_frame
	var life = c.life
	var home = c.war.start.homes[0]
	var path = life.paths[home]
	var offset = path.get_closest_offset(c.player.position)
	c.player.position = path.sample_baked(offset)
	var sample = []
	# Send both pedestrians and patrols down the same sidewalk. Keep job
	# scheduling off so the test measures walking and normal separation.
	for n in life.walkers:
		if n.block!=home or not n.body.visible or n.anchor or n.get("role","patrol")!="patrol":
			continue
		if sample.filter(func(x):return x.member==n.member).size()>=4:
			continue
		n.erase("errand")
		n.pace = 1.55
		n.offset = fposmod(offset-2-sample.size()*1.5,path.get_baked_length())
		n.body.position = path.sample_baked(n.offset)
		n.left = 60.0
		n.wait = 0.0
		sample.append(n)
	var passed = {}
	var peak = 0
	for step in 900:
		c.impact.separate()
		life.tick(0.1,0,0)
		var nearby = 0
		for n in sample:
			if n.body.position.distance_to(c.player.position)<5.6:
				nearby += 1
				if not passed.has(n.slot):
					passed[n.slot] = false
			elif passed.has(n.slot):
				passed[n.slot] = true
		peak = maxi(peak,nearby)
	var cleared = passed.values().count(true)
	print("90s stationary player. Walkers ",sample.size(),", peak nearby ",peak,", entered ",passed.size(),", cleared ",cleared)
	var ok = sample.size()==8 and cleared==sample.size()
	c.free()
	quit(0 if ok else 1)
