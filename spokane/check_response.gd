extends SceneTree
const PATH = "user://response_test.json"
var failed = false

func verify(ok,label):
	print(label,"   ",ok)
	failed = failed or not ok

func _initialize():
	run.call_deferred()

func run():
	var scene = load("res://spokane/downtown.tscn").instantiate()
	scene.war.save_path = ""
	root.add_child(scene)
	await physics_frame
	await physics_frame
	scene.set_physics_process(false)
	var w = scene.war
	var ai = w.fronts
	var pop = scene.life.pop
	var radar = scene.radar
	for i in 20:
		radar.update_map()
	await process_frame
	print("Dots ",radar.dots_drawn," / ",w.roster.size())
	verify(radar.refreshes==1 and radar.dots_drawn>0 and radar.dots_drawn<w.roster.size(),"Radar cache and marker culling")
	var prev = scene.owners[0]
	scene.owners[0] = (prev+1)%3
	radar.update_map()
	verify(radar.refreshes==2,"Owner change invalidates map")
	scene.owners[0] = prev
	var victim = w.roster[28]
	scene.player.position = Vector3(510,0,379)
	ai.provoke(victim)
	var units = ai.incidents[victim.team].units
	var helpers = units.filter(func(n):return n.block!=14)
	verify(helpers.size()==2 and units.size()==5,"Three locals and two neighboring patrols")
	var initial = helpers[0].body.position
	for k in 12:
		ai.update_incidents(0.05)
	verify(helpers[0].body.position.distance_to(initial)>0.5,"Backup walks toward attacker")
	ai.end_incident(victim.team)
	ai.start(15,14,false)
	verify(ai.battles[14].units.any(func(n):return n.role=="defend" and n.block!=14),"Neighboring defense on territory fight")
	scene.player.position = scene.START
	scene.zoom = scene.MAX_ZOOM
	scene.camera.position = scene.player.position+Vector3(0,scene.zoom,scene.zoom*0.34)
	scene.camera.look_at(scene.player.position)
	var civ = pop.civilians[16][0]
	civ.body.position = scene.player.position
	verify(not pop.offscreen(civ.body.position),"Camera detects visible pedestrian")
	pop.civilian_hit(civ,100,Vector3.LEFT)
	verify(not civ.body.visible and civ.hit.collision_layer==0,"Pending civilian invisible and intangible")
	pop.tick(1)
	verify(civ.body.visible and pop.offscreen(civ.body.position) and not civ.detour.is_empty(),"Civilian arrives outside widest view")
	verify(scene.CITY.blocks[16].adj.any(func(j):return ai.inside(civ.body.position,j)),"Civilian starts on adjacent block")
	var guard = w.roster[32]
	w.damage(guard,100,Vector3.RIGHT)
	var replacement = w.roster[32]
	pop.tick(39)
	verify(replacement.body.visible and pop.offscreen(replacement.body.position) and not replacement.detour.is_empty(),"Recruit walks in from offscreen")
	var point = replacement.body.position
	for k in 30:
		scene.life.tick(0.016,0,0)
	verify(replacement.body.position.distance_to(point)>0.1,"Replacement moves along route")
	w.save_path = PATH
	w.respect = 61
	w.save_state(true)
	w.respect = 73
	w.finish_write()
	var data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	verify(not w.save_error and data.respect==61,"Background save isolates snapshot")
	w.dirty = true
	scene.free()
	data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	verify(data.respect==73,"Exit flushes latest changes")
	DirAccess.remove_absolute(PATH)
	quit(1 if failed else 0)
