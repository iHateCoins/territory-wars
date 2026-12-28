extends SceneTree
# Accelerated strategic soak. Streets, projectiles and the war advance in
# fixed 100 ms steps. Render and rigid-body physics are covered separately.
func _initialize():
	run.call_deferred()

func run():
	var c = preload("downtown.tscn").instantiate()
	c.war.live_caps = "--influence" in OS.get_cmdline_user_args()
	c.war.save_path = ""
	root.add_child(c)
	c.set_physics_process(false)
	await physics_frame
	var w = c.war
	var d = w.deployment
	var count = w.roster.size()
	print("Initial strength ",w.roster.filter(w.org.active).size(),"   /   ",c.life.pop.quotas.reduce(func(a,b):return a+b))
	var ok = true
	for step in 6000:
		if step%300==0:
			var i = c.owners.find(0)
			if i>=0:
				d.order(i,5 if step%600==0 else -5)
		c.life.tick(0.1,0,0)
		w.tick(0.1,false)
		if step%100==99:
			var names = {}
			var orders = {}
			for n in w.roster:
				names[n.title] = true
				ok = ok and n.body.position.is_finite() and n.home_id in range(c.blocks.size()) and n.block in range(c.blocks.size())
				if n.role=="transfer":
					orders[n.title] = true
					ok = ok and n in d.moving and n.chain.size()<=3
			ok = ok and names.size()==count and d.moving.size()==orders.size()
			for f in w.fronts.battles.values():
				for n in f.units:
					ok = ok and not orders.has(n.title)
			if not ok:
				print("Inconsistency at step ",step)
				break
		if step%600==599:
			print((step+1)/10,"s   conflicts ",w.org.conflicts,"   losses ",w.fallen.size(),"   orders ",d.moving.size(),"   bases ",d.bases.size(),"   members ",w.roster.filter(w.org.active).size())
	print("Unique identities, exclusive orders, valid posts and positions   ",ok)
	c.free()
	quit(0 if ok else 1)
