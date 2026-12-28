extends SceneTree
const SCENE = preload("res://spokane/downtown.tscn")
const PATH = "user://population_test.json"
var failed = false
func check(value,label):
	print(label,"   ",value)
	if not value:
		failed = true

func _initialize():
	run.call_deferred()

func run():
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	var city = SCENE.instantiate()
	city.war.save_path = PATH
	root.add_child(city)
	city.set_physics_process(false)
	await physics_frame
	var w = city.war
	var pop = city.life.pop
	var org = w.org
	var i = 1
	check(pop.totals[i]==100 and pop.quotas[i]==30,"100 residents / 30 members")
	var active = w.roster.filter(func(n):return n.block==i)
	check(active.size()==30,"30 real members")
	var victim = active[0]
	var resident = pop.civilians[i][0].title
	var fallen = victim.title
	w.damage(victim,100,Vector3.LEFT)
	var recruit = w.roster[victim.index]
	check(recruit.rank==0 and recruit.role=="training" and recruit.title==resident,"Resident becomes a new recruit")
	check(pop.arrivals==1 and pop.civilians[i][0].title!=resident and w.roster.filter(func(n):return n.block==i).size()==30,"Civilian backfill")
	pop.tick(39)
	check(recruit.body.visible and recruit.role=="patrol","Training completes")
	var before = org.player_weight()
	w.respect = 140
	check(org.player_weight()>before and org.rank_name()=="Recruit","Reputation improves odds only")
	var boss = org.members(0)[0]
	var ladder = []
	for n in org.members(0):
		ladder.append([n,n.rank])
	org.lottery.seed = 5
	w.damage(boss,100,Vector3.RIGHT)
	var changes = []
	for pair in ladder:
		if pair[0].rank>pair[1]:
			changes.append(pair[0].rank)
	if org.player_rank>0:
		changes.append(org.player_rank)
	changes.sort()
	print("Promotions ",changes)
	check(changes==[1,2,3,4],"Boss vacancy cascades to recruit")
	var rank_before = org.player_rank
	var civ = pop.civilians[16][0]
	civ.body.position = city.player.position+Vector3.LEFT*3
	var label = civ.title
	city.aim = Vector3.LEFT
	w.fronts.reindex()
	for j in 2:
		w.shoot()
		w.advance_shots(0.11)
	check(w.respect==125 and pop.civilian_losses==1 and civ.title!=label and org.player_rank==rank_before,"Civilian fatality costs 15 without demotion")
	var nav = w.fronts.nav
	var start = Vector3(351,0,380)
	var end = Vector3(351,0,320)
	var path = nav.path(start,end)
	check(not nav.clear(start,end) and path.size()>1 and path[-1].distance_to(end)<0.1,"A* routes around building")
	var point = start
	var clear = true
	for p in path:
		clear = clear and nav.clear(point,p)
		point = p
	check(clear,"No blocked segments")
	var lot = Vector3(532,0,365)
	var from = Vector3(534,0,378)
	check(nav.clear(from,lot) and nav.flank(from,lot,0).back()==lot,"Can pursue off sidewalk")
	w.save_state()
	city.free()
	city = SCENE.instantiate()
	city.war.save_path = PATH
	root.add_child(city)
	city.set_physics_process(false)
	await physics_frame
	check(city.war.org.player_rank==rank_before and city.war.respect==125,"Career and reputation restored")
	check(city.war.roster[victim.index].title==resident and fallen in city.war.fallen and city.life.pop.civilian_losses==1,"Casualties and replacements restored")
	var legacy = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	legacy.erase("population")
	legacy.org.erase("rank")
	legacy.org.locals = [16]
	legacy.org.people["Moe Reed"] = legacy.org.people["Moe Vale"].duplicate()
	legacy.org.people["Moe Reed"].trust = 3
	legacy.org.people["Moe Reed"].rank = 0
	city.free()
	var file = FileAccess.open(PATH,FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy))
	file.close()
	city = SCENE.instantiate()
	city.war.save_path = PATH
	root.add_child(city)
	city.set_physics_process(false)
	await physics_frame
	check(city.war.org.rank_name()=="Captain" and city.war.respect==125,"M5.2 career preserved")
	check(city.war.roster.any(func(n):return n.title=="Moe Reed" and n.trust==3),"Legacy local recruit retained")
	city.free()
	DirAccess.remove_absolute(PATH)
	quit(1 if failed else 0)
