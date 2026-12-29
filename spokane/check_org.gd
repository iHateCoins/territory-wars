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
	war.damage(boss,80,Vector3.LEFT)
	verify(org.members(1)[0].rank==4 and org.members(1)[1].rank==3,"Cascading promotions")
	var first = war.roster[32]
	var second = war.roster[33]
	var start = scene.player.position
	var original = [first.body.position,second.body.position]
	scene.player.position = Vector3(351,0,385)
	first.body.position = scene.player.position+Vector3.RIGHT*0.1
	second.body.position = scene.player.position+Vector3.RIGHT*0.2
	first.rank = 1
	second.rank = 0
	war.enlist(first)
	verify(war.squad.is_empty() and first.role=="patrol" and first.trust==0,"Recruit cannot enlist a Soldier")
	verify(war.available()==second,"Closer officer does not hide eligible peer")
	var correct = true
	for rank in 5:
		org.player_rank = rank
		for candidate in 5:
			first.rank = candidate
			correct = correct and war.can_enlist(first)==(candidate<=rank)
	verify(correct,"All 25 rank combinations")
	scene.player.position = start
	first.body.position = original[0]
	second.body.position = original[1]
	first.rank = 0
	second.rank = 0
	org.player_rank = 0
	war.enlist(first)
	war.enlist(second)
	org.won(14)
	org.won(14)
	war.fronts.alerted = 4
	verify(not org.found("Early",16),"Active threat blocks defection")
	war.fronts.alerted = 0
	var before = scene.owners.duplicate()
	ui.open()
	await process_frame
	verify(ui.found.disabled and org.rank_name()=="Recruit","Respect alone never promotes")
	org.player_rank = 2
	ui.refresh()
	verify(not ui.found.disabled,"Lieutenant unlock")
	ui.name_field.text = "Brass"
	ui.attempt()
	verify(org.team==0,"Confirm before founding")
	ui.attempt()
	verify(org.team==3 and scene.GANGS[3]=="Brass","Founded gang")
	before[16] = 3
	verify(scene.owners==before and war.squad.size()==2 and first.team==3 and second.team==3,"Exactly one block and two original people")
	verify(org.members(0)[0].rank==4 and org.members(3)[0].rank==3,"Both chains intact")
	verify(war.border(15) and not war.border(16) and not war.border(14),"Dynamic borders")
	war.fronts.start(16,15,true)
	verify(war.fronts.battles[15].owner==0,"Foundry now hostile")
	scene.player.position = scene.life.walkers[15*6+2].path.sample_baked(40)
	scene.district = 15
	for n in war.roster:
		if n.team!=org.team and (war.fronts.inside(n.body.position,15) or n.role=="defend"):
			n.body.position = Vector3(521,0,350)
			n.route = []
	war.fronts.update_front(war.fronts.battles[15],30.0)
	verify(scene.gang(15)==3 and org.members(3).size()==2,"Capture preserves the two founding members without free recruits")
	war.fronts.alerted = 0
	war.save_state()
	scene.free()
	scene = spawn()
	await physics_frame
	war = scene.war
	org = war.org
	verify(org.team==3 and scene.GANGS[3]=="Brass" and war.squad.size()==1 and scene.gang(16)==3 and org.members(3).size()==2,"Independent save")
	verify(org.members(1)[0].rank==4 and boss.title in war.fallen,"Succession persisted")
	var rebel = org.members(2)[4]
	rebel.ambition = 99
	rebel.loyalty = 20
	war.damage(org.members(2)[0],90,Vector3.LEFT)
	org.completed()
	verify(org.next_split>0 and scene.owners.count(4)==1,"NPC secession")
	war.save_state()
	scene.free()
	scene = spawn()
	await physics_frame
	verify(scene.war.org.members(4)[0].rank==4,"NPC leader restored")
	scene.free()
	var data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	data.erase("format")
	var file = FileAccess.open(PATH,FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	verify(preload("war.gd").read_slot(PATH,preload("geography.gd").SPOKANE)==null,"Missing version rejected")
	DirAccess.remove_absolute(PATH)
	quit(1 if failed else 0)

