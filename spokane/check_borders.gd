extends SceneTree
var failed = false

func check(value,label):
	print(label,"   ",value)
	if not value:
		failed = true

func _initialize():
	run.call_deferred()

func run():
	var c = load("res://spokane/downtown.tscn").instantiate()
	c.war.save_path = ""
	root.add_child(c)
	c.set_physics_process(false)
	await physics_frame
	var w = c.war
	var ai = w.fronts
	var pop = c.life.pop
	var player = c.player
	var road = Vector3(533,0,384)
	var sidewalk = Vector3(533,0,378)
	player.position = road
	check(ai.territory(road)==-1 and ai.territory(sidewalk)==14,"Curb separates road from territory")
	var a = w.roster[32]
	var b = w.roster[33]
	var guard = w.roster[28]
	guard.body.position = sidewalk+Vector3.RIGHT*7
	a.body.position = road
	b.body.position = road+Vector3.RIGHT*3
	ai.scan()
	check(w.shots.is_empty(),"Passing rivals in street stay neutral")
	a.body.position = sidewalk
	ai.scan()
	check(guard.timer>0 and a.timer>0 and b.timer==0 and ai.battles.is_empty(),"Only the trespassing individual draws fire")
	var third = w.org.members(2)[0]
	third.body.position = sidewalk+Vector3.RIGHT*3
	a.timer = 0
	ai.scan()
	check(third.timer>0 and a.timer>0,"Rival intruders can fight each other")
	third.body.position = third.path.sample_baked(third.offset)
	w.shots.clear()
	# Use peer patrols for the crew formation test.
	a.rank = 0
	b.rank = 0
	w.enlist(a)
	w.enlist(b)
	a.body.position = road+Vector3.RIGHT*2.5
	b.body.position = road+Vector3.RIGHT*4
	c.aim = Vector3.RIGHT
	guard.body.position = road+Vector3.RIGHT*12
	w.rivals.assign([guard])
	for k in 90:
		w.follow(1.0/60)
	for n in w.squad:
		var offset = n.body.position-road
		check(offset.length()>=2 and offset.length()<=5.5 and not w.in_lane(offset,guard.body.position-road),"Crew clears firing lane within radius")
		check(ai.territory(n.body.position)!=14,"Crew avoids hostile sidewalk")
	check(a.body.position.distance_to(b.body.position)>2,"Crew spreads out")
	for k in 120:
		player.position.x += 5.0/60
		w.follow(1.0/60)
	check(a.body.position.distance_to(player.position)<6 and b.body.position.distance_to(player.position)<6,"Crew keeps up with moving player")
	player.position = sidewalk
	ai.tick(0.01)
	check(ai.battles.is_empty(),"On-foot entry does not trigger a push")
	w.org.player_rank = 4
	ai.target_order(14,true)
	check(ai.battles.has(14),"Boss orders adjacent push")
	var victim = w.roster[29]
	w.damage(victim,100,Vector3.RIGHT)
	var recruit = w.roster[29]
	var civilian = pop.civilians[14][-1]
	pop.civilian_hit(civilian,100,Vector3.RIGHT)
	for k in 5:
		pop.tick(40)
	check(not recruit.body.visible and not civilian.body.visible and recruit in pop.pending and civilian in pop.pending,"Contested home delays both types of replacement")
	var f = ai.battles[14]
	ai.resolve(f,false)
	for k in 5:
		pop.tick(2)
	check(recruit.body.visible and civilian.body.visible,"Replacements resume when fighting ends")
	ai.start(14,15,false)
	w.org.home = 15
	w.reset_player()
	check(not ai.battles.has(ai.territory(player.position)),"Player respawn avoids contested home")
	c.free()
	quit(1 if failed else 0)

