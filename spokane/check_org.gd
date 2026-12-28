extends SceneTree

const SCENE = preload("res://spokane/downtown.tscn")
const PATH = "user://m5_test.json"
var failed := false

func verify(ok,label):
	print(label,"   ",ok)
	if not ok:
		failed = true

func spawn():
	var scene = SCENE.instantiate()
	scene.war.save_path = PATH
	root.add_child(scene)
	scene.set_physics_process(false)
	return scene

func _initialize():
	run.call_deferred()

func run():
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	var scene = spawn()
	await physics_frame
	var war = scene.war
	var org = war.org
	var ui = scene.directory
	var key = InputEventKey.new()
	key.keycode = KEY_H
	key.pressed = true
	scene._input(key)
	await process_frame
	verify(ui.visible and ui.found.disabled,"Locked at recruit")
	verify(not org.found("Early",16),"Cannot split early")
	key.keycode = KEY_ESCAPE
	scene._input(key)
	verify(not ui.visible,"Esc resumes")
	for g in 3:
		var leaders = org.members(g)
		verify(leaders[0].rank==4 and leaders[1].rank==3,"Boss and captain")
	var boss = org.members(1)[0]
	var heir = org.members(1)[1]
	war.target = boss.block
	war.fire(scene.player.position,boss,80,Color.WHITE)
	verify(heir.rank==4 and org.members(1)[1].rank==3,"Cascading promotions")
	war.target = -1
	var first = war.roster[32]
	var second = war.roster[33]
	war.enlist(first)
	war.enlist(second)
	org.won(14)
	org.won(14)
	war.pending = 14
	verify(not org.found("Early",16),"Pending battle blocks defection")
	war.pending = -1
	var before = scene.owners.duplicate()
	ui.open()
	await process_frame
	verify(not ui.found.disabled and org.rank_name()=="Lieutenant","Lieutenant unlock")
	ui.name_field.text = "Brass"
	ui.attempt()
	verify(org.team==0,"Confirm before founding")
	ui.attempt()
	verify(org.team==3 and scene.GANGS[3]=="Brass","Founded gang")
	before[16] = 3
	verify(scene.owners==before and war.squad.size()==2 and first.team==3 and second.team==3,"Exactly one block and two original people")
	verify(org.members(0)[0].rank==4 and org.members(3)[0].rank==3,"Both chains intact")
	verify(war.border(15) and not war.border(16) and not war.border(14),"Dynamic borders")
	war.begin(15,false)
	verify(war.rivals.size()>0 and war.rivals[0].team==0,"Foundry now hostile")
	war.finish(true)
	verify(scene.gang(15)==3 and org.members(3).size()==3,"New recruit from captured block")
	war.pending = -1
	war.save_state()
	scene.free()
	scene = spawn()
	await physics_frame
	war = scene.war
	org = war.org
	verify(org.team==3 and scene.GANGS[3]=="Brass" and war.squad.size()==1 and scene.gang(16)==3 and org.members(3).size()==3,"Independent save")
	verify(org.members(1)[0].title==heir.title and boss.title in war.fallen,"Succession persisted")
	var rebel = org.members(2)[2]
	rebel.ambition = 99
	rebel.loyalty = 20
	war.target = org.members(2)[0].block
	war.fire(scene.player.position,org.members(2)[0],90,Color.WHITE)
	war.target = -1
	org.completed()
	verify(org.next_split>0 and scene.owners.count(4)==1,"NPC secession")
	war.save_state()
	scene.free()
	scene = spawn()
	await physics_frame
	verify(scene.war.org.members(4)[0].rank==4,"NPC leader restored")
	scene.free()
	var legacy = {"owners":before,"respect":30,"pending":-1,"fallen":[boss.title],"posts":{},"crew":[first.title]}
	legacy.owners[16] = 0
	var file = FileAccess.open(PATH,FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy))
	file.close()
	scene = spawn()
	await physics_frame
	verify(scene.war.org.team==0 and scene.war.squad.size()==1 and scene.war.org.rank_name()=="Captain","M4 migration")
	verify(scene.war.org.members(1)[0].rank==4 and scene.war.org.members(1)[0].title!=boss.title,"M4 vacancy filled")
	scene.free()
	DirAccess.remove_absolute(PATH)
	quit(1 if failed else 0)
