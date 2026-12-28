extends SceneTree
var failed = false

func verify(ok,label):
	print(label,"   ",ok)
	failed = failed or not ok

func _initialize():
	run.call_deferred()

func run():
	var city = load("res://spokane/downtown.tscn").instantiate()
	city.war.save_path = ""
	root.add_child(city)
	city.set_physics_process(false)
	await physics_frame
	var war = city.war
	var ai = war.fronts
	ai.planning = false
	var passed = 0
	for i in city.blocks.size():
		var path = city.life.paths[i]
		for j in 12:
			var a = path.sample_baked(path.get_baked_length()*j/12.0)
			var b = path.sample_baked(path.get_baked_length()*((j+6)%12)/12.0)
			var route = ai.nav.block_path(i,ai.lots[i],a,b)
			if not route.is_empty() and route.back().distance_to(b)<0.1:
				passed += 1
	verify(passed==city.blocks.size()*12,"Opposite-side routes across all 28 blocks")
	ai.start(15,14,false)
	var f = ai.battles[14]
	# Isolate the assault against stationary sentries beyond the warehouse.
	# No player presence, automatic backup or incoming fire to prod them.
	f.assist = -90
	var attackers = f.units.filter(func(n):return n.team==f.attack)
	f.units = attackers
	for n in war.roster:
		if n.team!=f.attack:
			n.body.hide()
	var north = war.roster[28]
	var south = war.roster[29]
	north.body.show()
	south.body.show()
	north.body.position = Vector3(606,0,321)
	south.body.position = Vector3(606,0,377)
	for k in attackers.size():
		var n = attackers[k]
		n.body.position = Vector3(530,0,345+k)
		n.route.clear()
	ai.update_front(f,0.05)
	var goals = {}
	for n in attackers:
		goals[n.objective] = true
	verify(goals.has(north.body.position) and goals.has(south.body.position),"Split across two defenders")
	verify(attackers.all(func(n):return not n.route.is_empty()),"Every attacker moves before the hold ends")
	for step in 40:
		ai.update_front(f,0.05)
	verify(attackers.all(func(n):return n.body.position.x>535),"Leave the entry sidewalk without being shot at")
	north.body.hide()
	south.body.position = Vector3(628,0,349)
	var stayed = true
	var walls = true
	var reached = false
	for step in 525:
		var before = attackers.map(func(n):return n.body.position)
		ai.update_front(f,0.05)
		for k in attackers.size():
			var p = attackers[k].body.position
			stayed = stayed and ai.inside(p,14)
			walls = walls and ai.nav.clear(before[k],p)
			if p.distance_to(south.body.position)<15 and war.clear_line(p,south.body.position):
				reached = true
		if reached:
			break
	verify(stayed and walls and f.held>2,"Sweep stays inside curb and goes around walls")
	verify(reached and f.held<30,"Retarget moving enemy around corner before 30 seconds")
	ai.scan()
	verify(war.shots.any(func(shot):return shot.team==f.attack),"Attackers open fire")
	south.body.hide()
	ai.update_front(f,0.8)
	verify(attackers.all(func(n):return n.route.is_empty()),"Clear block stops pursuit")
	verify(city.gang(14)==f.owner,"Clearing early still requires full hold")
	ai.update_front(f,30)
	verify(city.gang(14)==f.attack,"Capture after hold and clearance")
	# Reinforcement policy applies to exhausted autonomous pushes only.
	for n in war.roster:
		if n.role=="patrol":
			n.body.show()
	ai.start(7,8,false)
	var other = ai.battles[8]
	other.elapsed = ai.hold_time+1
	other.involved = false
	ai.losses[other.attack] = 99
	for n in other.units.duplicate():
		if n.team==other.attack:
			other.units.erase(n)
			ai.stand_down(n)
	ai.reinforce(other)
	verify(not other.units.any(func(n):return n.team==other.attack),"Depleted autonomous push stops replenishing")
	ai.losses[other.attack] = 0
	ai.reinforce(other)
	verify(other.units.any(func(n):return n.team==other.attack),"Stable push can reinforce")
	city.free()
	quit(1 if failed else 0)
