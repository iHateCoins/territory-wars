extends SceneTree

const SCENE = preload("res://spokane/downtown.tscn")
const PATH = "user://front_test.json"
var failed := false
var world
var war
var ai

func verify(value,label):
	print(label,"   ",value)
	if not value:
		failed = true

func _initialize():
	run.call_deferred()

func fresh(reload=false):
	if is_instance_valid(world):
		world.free()
	if not reload and FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	world = SCENE.instantiate()
	world.war.save_path = PATH
	root.add_child(world)
	world.set_physics_process(false)
	war = world.war
	ai = war.fronts
	ai.planning = false
	await physics_frame

func withdraw_enemies(f):
	for n in war.roster:
		if n.team!=f.attack and (ai.inside(n.body.position,f.block) or n in f.units):
			n.body.position = world.v(world.CITY.blocks[f.block].poly[0])
			n.route = []

func run():
	await fresh()
	world.player.position = Vector3(351,0,385)
	var enemy = war.roster[0]
	war.roster[32].body.position = world.player.position+Vector3.RIGHT*8
	enemy.body.position = world.player.position+Vector3.LEFT*6
	ai.scan()
	war.advance_shots(0.18)
	verify(war.hp==100 and ai.battles.is_empty() and war.shots.is_empty(),"No combat on sight")
	world.aim = Vector3.LEFT
	war.shoot()
	war.advance_shots(0.18)
	verify(enemy.hp<60 and ai.incidents.has(enemy.team),"Hit triggers local response")
	ai.scan()
	war.advance_shots(0.18)
	verify(war.hp<100,"Victim returns fire")
	ai.update_incidents(17)
	verify(ai.incidents.is_empty() and enemy.role=="patrol","Response expires")
	war.hp = 0
	war.tick(0.016,false)
	verify(war.hp==100 and world.player.position==world.START,"Respawn")
	await fresh()
	verify(war.border(14) and not war.border(13),"Adjacent expansion")
	world.district = 14
	world.player.position = Vector3(534,0,379)
	ai.tick(0.01)
	verify(ai.battles.is_empty(),"Road is neutral")
	world.player.position = Vector3(533,0,378)
	ai.tick(0.01)
	verify(ai.battles.is_empty(),"Entry alone does not start a battle")
	war.org.player_rank = 4
	ai.target_order(14,true)
	var f = ai.battles[14]
	var attackers = f.units.filter(func(n): return n.role=="assault")
	var guards = f.units.filter(func(n): return n.role=="defend")
	verify(attackers.size()>=2 and guards.size()>=2,"Both sides mobilize")
	for k in 450:
		ai.update_front(f,0.05)
	verify(f.held>22 and world.gang(14)==1,"Ownership retained before deadline")
	verify(attackers.any(func(n): return ai.inside(n.body.position,14)),"Allies cross border")
	verify(guards.any(func(n): return ai.inside(n.body.position,14) and n.body.position.distance_to(world.player.position)<30),"Defenders reach foothold")
	war.save_state()
	await fresh(true)
	f = ai.battles[14]
	verify(f.held>22 and f.units.size()>=4,"Live front restored")
	for k in 149:
		ai.update_front(f,0.05)
	verify(world.gang(14)==1,"29.95 seconds is not a capture")
	ai.update_front(f,0.05)
	verify(world.gang(14)==1 and f.remaining>0,"Surviving defenders stop capture after 30 seconds")
	withdraw_enemies(f)
	var third = war.org.members(2)[0]
	third.body.position = Vector3(533,0,378)
	ai.update_front(f,0.05)
	verify(f.remaining==1 and world.gang(14)==1,"One unassigned third-party enemy blocks capture")
	third.body.position = Vector3(533,0,384)
	ai.update_front(f,0.05)
	verify(world.gang(14)==0 and ai.battles.is_empty() and war.respect==25,"Clear block wins after continuous hold")
	await fresh()
	ai.start(15,14,false)
	f = ai.battles[14]
	for n in f.units:
		if n.team==0:
			n.body.position = Vector3(533,0,378)
			n.route.clear()
	ai.update_front(f,3)
	verify(f.held==3,"Real bodies start hold")
	for n in f.units:
		if n.team==0:
			n.body.position = Vector3(505,0,378)
	ai.update_front(f,0.1)
	verify(f.held==0,"Withdrawal resets progress")
	for n in f.units:
		if n.team==0:
			war.damage(n,100,Vector3.RIGHT)
	ai.update_front(f,0.05)
	verify(ai.battles.is_empty() and world.gang(14)==1,"Wipe leaves defenders in control")
	await fresh()
	ai.losses[1] = 99
	verify(not ai.eligible(1),"Unstable gang waits")
	ai.losses[1] = 0
	verify(ai.eligible(1),"Stable gang can attack")
	ai.plan()
	verify(ai.battles.size()==1,"Autonomous operation")
	world.player.position = world.START
	for k in 3000:
		war.tick(0.05,false)
		if ai.battles.is_empty():
			break
	verify(ai.battles.is_empty() and war.org.conflicts>0,"AI resolves without player input")
	print("Events ",war.org.events.slice(0,4))
	await fresh()
	for i in world.owners.size():
		if world.gang(i)==0:
			world.owners[i] = 1
	world.district = 16
	war.roster[0].body.position = world.START
	ai.provoke(war.roster[0])
	war.org.player_rank = 4
	ai.target_order(16,true)
	withdraw_enemies(ai.battles[16])
	ai.update_front(ai.battles[16],30.0)
	verify(world.gang(16)==0,"Last-block recovery")
	await fresh()
	ai.start(15,14,false)
	ai.start(7,8,false)
	verify(ai.battles.size()==2,"Concurrent fights")
	for n in ai.battles[14].units:
		verify(n not in ai.battles[8].units,"Single assignment")
	ai.hold_time = 2
	world.player.position = Vector3(533,0,378)
	world.district = 14
	withdraw_enemies(ai.battles[14])
	ai.update_front(ai.battles[14],2)
	verify(world.gang(14)==0 and ai.battles.has(8),"Tunable hold and independent resolution")
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	quit(1 if failed else 0)
