extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var c = preload("downtown.tscn").instantiate()
	var w = c.war
	w.ground = true
	w.fresh = true
	w.save_path = ""
	root.add_child(c)
	c.set_physics_process(false)
	await physics_frame
	var s = w.start
	var ok = true
	var minutes = 120
	if OS.get_cmdline_user_args().size():
		minutes = int(OS.get_cmdline_user_args()[0])
	for step in minutes*120:
		c.life.tick(0.5,0,0)
		w.tick(0.5,false)
		if step%120==119:
			var delta = s.ledger.discrepancy(s)
			ok = ok and delta==0
			if step%600==599 or step<600 or delta!=0:
				print((step+1)/120,"m  members ",[0,1,2].map(func(g):return w.org.members(g).size()+int(g==0)),"  areas ",[0,1,2].map(func(g):return c.owners.count(g)),"  gross ",s.ledger.books.values().map(func(row):return row.gross/100.0),"  HQ ",s.treasury,"  bases ",w.deployment.bases.size(),"  delta ",delta)
			if not ok:
				break
	c.free()
	quit(0 if ok else 1)
