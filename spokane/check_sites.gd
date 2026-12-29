extends SceneTree

const PATH = "user://check_sites.json"
const BLOCK = 17
var failed = false
var city
var w
var d
var projects
var ui
var pop

func _initialize():
	run.call_deferred()

func verify(value,label):
	print(label,"   ",value)
	failed = failed or not value

func launch(fresh=true):
	city = preload("downtown.tscn").instantiate()
	w = city.war
	w.live_caps = fresh
	w.save_path = PATH
	w.fresh = fresh
	root.add_child(city)
	city.set_physics_process(false)
	w.fronts.planning = false
	d = w.deployment
	ui = city.manpower
	projects = w.projects
	pop = city.life.pop
	await physics_frame

func click(at):
	var e = InputEventMouseButton.new()
	e.position = ui.layout()*at
	e.pressed = true
	e.button_index = MOUSE_BUTTON_LEFT
	root.push_input(e,true)
	e.pressed = false
	root.push_input(e,true)

func reload():
	w.save_state()
	city.free()
	await launch(false)
	verify(w.restored and w.live_caps,"Campaign restored")

func run():
	await launch()
	var ids = city.geo.by_block[BLOCK]
	verify(projects.reason(0,16)!="" and projects.reason(0,14)!="","HQ and rival block protected")
	verify(not projects.begin(0,BLOCK,city.geo.by_block[15][0]),"Wrong address rejected")
	w.fronts.battles[BLOCK] = {}
	verify(not projects.begin(0,BLOCK,ids[0]),"Contested site rejected")
	w.fronts.battles.erase(BLOCK)
	var initial = pop.totals[BLOCK]
	var reach = w.influence.coverage(0)[26].percent
	var n = w.roster.filter(func(m):return m.block==BLOCK and m.role=="patrol")[0]
	w.damage(n,100,Vector3.RIGHT)
	pop.enroll()
	var recruit = w.roster.filter(func(m):return m.home_id==BLOCK and m.role=="training")[0]
	ui.open()
	await process_frame
	click(ui.origin+Vector2(243,352)*ui.factor)
	await process_frame
	click(ui.BUILD_BUTTON.get_center())
	verify(ui.preview==BLOCK and ui.property_id==ids[0],"Block opens building picker")
	click(ui.BUILD_BUTTON.get_center())
	verify(ui.confirming and not projects.sites.has(BLOCK),"Explicit confirmation before conversion")
	click(ui.PREVIOUS.get_center())
	verify(not ui.confirming and ui.property_id==ids[-1],"Switching site cancels confirmation")
	click(ui.BUILD_BUTTON.get_center())
	click(ui.BUILD_BUTTON.get_center())
	await process_frame
	var id = ids[-1]
	verify(projects.building(BLOCK) and projects.markers.has(BLOCK),"Site visible in world")
	verify(initial==33 and pop.totals[BLOCK]==27 and pop.quotas[BLOCK]==0,"Exact displacement and recruitment pause")
	verify(not projects.begin(0,15,city.geo.by_block[15][0]),"Only one project per gang")
	verify(d.minimum(BLOCK)==6 and w.influence.coverage(0)[26].percent==reach,"Garrison without early influence")
	city._physics_process(15.0)
	verify(projects.sites[BLOCK].left==180,"Map pauses timer")
	city.chart.hide()
	pop.tick(10.0)
	verify(recruit.ready==pop.TRAINING,"Local training paused")
	verify(ui.estimate(BLOCK,w.influence.coverage(0))==0,"No forecast recruitment at an active site")
	projects.tick(71.5)
	await reload()
	verify(projects.sites[BLOCK].left==108.5 and pop.totals[BLOCK]==27 and projects.markers.has(BLOCK),"Restore site without double displacement")
	projects.tick(108.4)
	verify(projects.building(BLOCK) and pop.quotas[BLOCK]==0,"Still building before 180 seconds")
	projects.tick(0.1)
	verify(d.bases[BLOCK]=="Clubhouse" and w.influence.coverage(0)[26].percent==100 and pop.quotas[BLOCK]>0,"Operational on completion")
	projects.tick(13)
	await reload()
	verify(projects.cooldowns[0]==287 and projects.active(0)==-1 and projects.sites[BLOCK].building==id,"Cooldown and property persist")
	var other = city.geo.by_block[15][0]
	verify(not projects.begin(0,15,other),"Cooldown enforced")
	projects.tick(287)
	verify(projects.begin(0,15,other),"Next project permitted")
	verify(pop.totals[15]==0 and pop.quotas[15]==0,"Single building can displace a whole block")
	d.tick(0.1)
	verify(d.stats()[15].assigned>=6,"Priority garrison requested on the first tick")
	w.fronts.start(15,14,false)
	verify(not w.fronts.battles.has(14),"Construction blocks autonomous offensive")
	w.fronts.start(14,15,false)
	var battle = w.fronts.battles[15]
	verify(battle.units.any(func(u):return u.role=="defend"),"Defenders dispatched despite zero recruitment")
	w.fronts.resolve(battle,true)
	verify(city.gang(15)==1 and not projects.sites.has(15) and not projects.markers.has(15) and pop.totals[15]==40,"Capture cancels work and frees building")
	verify(projects.securing.has(15) and projects.reason(1,15).begins_with("Securing"),"New owner waits for consolidation")
	w.fronts.battles[15] = {}
	projects.tick(35)
	w.fronts.battles.erase(15)
	verify(projects.securing[15]==120,"Active fight pauses consolidation")
	projects.tick(120)
	verify(projects.reason(1,15)=="","Construction unlocked after secure interval")
	city.owners[BLOCK] = 1
	w.org.clear_post(BLOCK,0)
	verify(not d.bases.has(BLOCK) and pop.totals[BLOCK]==initial and not projects.sites.has(BLOCK),"Captured clubhouse does not transfer")
	projects.plan(1)
	verify(projects.active(1)>=0,"Rival starts an eligible project")
	city.free()
	DirAccess.remove_absolute(PATH)
	quit(1 if failed else 0)
