extends SceneTree

var failed = false

func _initialize():
	run.call_deferred()

func check(ok,label):
	print(label,"   ",ok)
	failed = failed or not ok

func run():
	var city = preload("res://spokane/downtown.tscn").instantiate()
	var w = city.war
	w.ground = true
	w.fresh = true
	w.save_path = ""
	root.add_child(city)
	city.set_physics_process(false)
	await physics_frame
	var s = w.start
	var home = s.homes[0]
	var crew = w.org.members(0)
	var recruits = crew.filter(func(n):return n.rank==0)
	var soldiers = crew.filter(func(n):return n.rank==1)
	var people = range(11)
	var split = s.distribute(people,["a","b","c"],{})
	check(split.values().count("a")==4 and split.values().count("b")==4 and split.values().count("c")==3,"Eleven couriers split 4/4/3")
	people.reverse()
	check(s.distribute(people,["a","b","c"],split)==split,"Pairings survive roster traversal changes")
	var revised = s.distribute(people,["a","c"],split)
	check(revised.size()==11 and revised.values().count("a")==6 and revised.values().count("c")==5,"Vacancy rebalances to 6/5")
	# Put both founding Soldiers and every Recruit on cash duty.
	for n in recruits:
		s.funds(n).cash = 3000
		s.funds(n).origin = home
		s.ledger.book(0).gross += 3000
	for n in soldiers:
		s.funds(n).batches[1] = 1000
		s.funds(n).origin = home
		s.funds(n).last_drop = s.elapsed
		s.ledger.book(0).gross += 880
	s.staff()
	var links = s.assignments[0]
	check(links.size()==4 and links.values().count(soldiers[0].title)==2 and links.values().count(soldiers[1].title)==2,"Player counts in the 2/2 split")
	var courier = recruits[0]
	var target = s.supervisor(0,1,courier,home)
	var other = soldiers[1] if target==soldiers[0] else soldiers[0]
	courier.body.position = s.door(home)
	other.body.position = courier.body.position
	target.body.position = target.path.sample_baked(fposmod(target.path.get_closest_offset(courier.body.position)+30,target.path.get_baked_length()))
	s.work()
	check(courier.get("errand",Vector3.ZERO)==target.body.position and not target.has("errand"),"Courier ignores nearer Soldier and receiver holds position")
	courier.body.position = target.body.position
	s.work()
	check(s.funds(courier).cash==0 and s.funds(courier).earned==360,"Physical handoff pays sender once")
	s.funds(target).drops = 10
	check(s.supervisor(0,1,courier,home)==other,"Full supervisor gets temporary cover")
	s.guards[other.title] = home
	check(s.supervisor(0,1,courier,home)==null,"Guard stays on duty")
	s.guards.erase(other.title)
	s.funds(target).drops = 2
	check(s.supervisor(0,1,courier,home)==target,"Original pairing resumes")
	w.org.player_rank = 1
	s.staff()
	var assigned = recruits.filter(func(n):return s.assignments[0].get(n.title)==s.PLAYER)
	check(not assigned.is_empty(),"Player Soldier receives reports")
	if not assigned.is_empty():
		var runner = assigned[0]
		city.player.position = s.door(home)
		runner.body.position = city.player.position
		s.approach_player(runner,runner.body.position,1)
		s.elapsed += s.RECEIVE_TIMEOUT
		check(typeof(s.supervisor(0,1,runner,home))==TYPE_DICTIONARY,"Unanswered delivery finds cover")
	check(s.ledger.discrepancy(s)==0,"Cash conserved")
	city.free()
	quit(1 if failed else 0)
