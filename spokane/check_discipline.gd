extends SceneTree

const PATH = "user://check_discipline.json"
var failed = false

func check(ok,label):
	print(label,"   ",ok)
	failed = failed or not ok

func _initialize():
	run.call_deferred()

func run():
	var city = preload("downtown.tscn").instantiate()
	var w = city.war
	w.save_path = PATH
	w.fresh = true
	root.add_child(city)
	city.set_physics_process(false)
	await physics_frame
	var ai = w.fronts
	var pop = city.life.pop
	var enemy = w.roster[0]
	var ally = w.roster[32]
	var civ = pop.civilians[16][0]
	var reckless = w.roster.filter(func(n):return n.reckless).size()
	print("Reckless at start ",reckless," / ",w.roster.size())
	check(reckless>0 and reckless<w.roster.size()/10,"Small minority")
	for n in city.life.walkers:
		n.body.visible = n==enemy or n==ally or n==civ
	var pos = Vector3(351,0,385)
	city.player.position = pos
	ai.grace = 0
	enemy.body.position = pos+Vector3.LEFT*8
	enemy.reckless = false
	ally.reckless = false
	ally.body.position = pos+Vector3.RIGHT*4
	civ.body.position = pos+Vector3.LEFT*4
	ai.reindex()
	ai.engage([enemy],true,true)
	check(w.shots.is_empty() and enemy.timer<=0,"Cautious rival holds without spending cooldown")
	check(enemy.has("sidestep"),"Rival finds a path around the pedestrian")
	for step in 12:
		if enemy.has("sidestep"):
			ai.step_aside(enemy,0.15)
		ai.engage([enemy],true,true)
		if not w.shots.is_empty():
			break
	w.advance_shots(0.4)
	check(w.hp==88 and civ.hp==30,"Rival reaches new angle and hits player, civilian unharmed")
	enemy.body.position = pos+Vector3.LEFT*8
	enemy.timer = 0
	civ.body.position = pos+Vector3.LEFT*1.4
	ai.engage([enemy],true,true)
	check(w.shots.is_empty() and enemy.has("sidestep") and enemy.sidestep.x>enemy.body.position.x,"Closer pedestrian requires a diagonal approach")
	enemy.erase("sidestep")
	civ.body.position = pos+Vector3.LEFT*4
	ally.timer = 1
	ally.body.position = pos+Vector3.BACK*4
	ai.reindex()
	ai.engage([enemy,ally],true,true)
	w.advance_shots(0.4)
	check(ally.hp==48 and civ.hp==30,"Clear secondary target preferred to blocked player")
	ally.body.position = pos
	ally.timer = 0
	enemy.timer = 1
	ai.engage([ally,enemy],false,true)
	check(w.shots.is_empty() and ally.has("sidestep"),"Allies also avoid firing at pedestrians")
	civ.body.position = pos+Vector3.LEFT*10
	ai.engage([ally,enemy],false,true)
	check(w.shots.size()==1,"Civilian behind target does not block fire")
	w.shots.clear()
	ally.timer = 1
	enemy.timer = 0
	enemy.reckless = true
	civ.body.position = pos+Vector3.LEFT*4
	check(enemy.reputation==2,"NPC earns one point each for hitting the player and their ally")
	var odds = w.org.promotion_weight(enemy)
	var before = w.respect
	for j in 3:
		enemy.timer = 0
		ai.engage([enemy],true,true)
		w.advance_shots(0.3)
	check(not civ.body.visible and w.hp==88,"Reckless shooter still respects physical collisions")
	check(w.respect==before and enemy.reputation==-3 and w.org.promotion_weight(enemy)<odds,"Only shooter loses reputation and promotion weight")
	var index = enemy.index
	w.save_state()
	city.free()
	city = preload("downtown.tscn").instantiate()
	city.war.save_path = PATH
	root.add_child(city)
	city.set_physics_process(false)
	var saved = city.war.roster[index]
	check(city.war.restored and saved.reputation==-3 and saved.reckless,"Fire discipline and reputation survive reload")
	city.free()
	DirAccess.remove_absolute(PATH)
	quit(1 if failed else 0)
