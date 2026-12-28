extends SceneTree

const SCENE = preload("res://spokane/downtown.tscn")
const TEST_PATH = "user://m4_test.json"
var failed = false

func verify(condition,label):
	print(label,"   ",condition)
	failed = failed or not condition

func _initialize():
	run.call_deferred()

func spawn():
	var scene = SCENE.instantiate()
	scene.war.save_path = TEST_PATH
	root.add_child(scene)
	scene.set_physics_process(false)
	return scene

func run():
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(TEST_PATH)
	var scene = spawn()
	await physics_frame
	var war = scene.war
	war.recruit = true
	war.challenge = true
	war.tick(0.02,false)
	verify(war.squad.size()==1 and war.target==-1,"Recruit and protect friendly turf")
	verify(war.border(14) and not war.border(13),"Border rule")
	scene.player.position = Vector3(533,0,378)
	scene.district = 14
	war.squad[0].body.position = scene.player.position+Vector3(1,0,0)
	war.challenge = true
	war.tick(0.02,false)
	verify(war.rivals.size()==3 and war.target==14,"Two locals plus one reinforcement")
	for step in 4000:
		if war.target<0:
			break
		var enemy = war.nearest(scene.player.position,war.rivals,22)
		if enemy!=null:
			scene.aim = (enemy.body.position-scene.player.position).normalized()
		war.tick(1.0/60,true)
	print("HP ",war.hp," fallen ",war.fallen," ",scene.life.message)
	verify(war.fallen.size()>=3 and scene.gang(14)==0 and war.respect==10,"Live victory")
	verify(war.pending==14,"Counterattack queued")
	var deaths = war.fallen.duplicate()
	var captured = FileAccess.get_file_as_string(TEST_PATH)
	scene.free()
	scene = spawn()
	war = scene.war
	await physics_frame
	verify(war.roster[32].block==14,"Posted guard restored")
	verify(scene.gang(14)==0 and war.fallen==deaths and war.pending==14,"Campaign restored")
	for npc in war.roster:
		if npc.title in deaths:
			verify(not npc.body.visible and npc.role=="dead","Casualty removed")
	war.delay = 0
	war.tick(0.01,false)
	verify(war.defense and war.rivals.size()>0,"Counterattack uses surviving neighbors")
	war.clock = 0
	war.tick(0.01,false)
	verify(scene.gang(14)!=0 and war.target==-1,"Unopposed loss")
	scene.free()
	var f = FileAccess.open(TEST_PATH,FileAccess.WRITE)
	f.store_string(captured)
	f.close()
	scene = spawn()
	war = scene.war
	await physics_frame
	scene.player.position = Vector3(533,0,378)
	scene.district = 14
	war.delay = 0
	for step in 4000:
		var enemy = war.nearest(scene.player.position,war.rivals,22)
		if enemy!=null:
			scene.aim = (enemy.body.position-scene.player.position).normalized()
		war.tick(1.0/60,true)
		if war.target<0:
			break
	verify(scene.gang(14)==0 and war.respect==20 and war.pending<0,"Defended on foot")
	scene.player.position = Vector3(649,0,378)
	scene.district = 13
	war.begin(13,false)
	war.hp = 1
	for step in 4000:
		war.tick(1.0/60,false)
		if war.target<0:
			break
	verify(scene.player.position==scene.START and war.hp==100 and scene.gang(13)!=0,"Downed and respawned")
	DirAccess.remove_absolute(TEST_PATH)
	quit(1 if failed else 0)
