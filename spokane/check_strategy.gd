extends SceneTree

var city
var w
var ui
var failed = false
const PATH = "user://check_strategy.json"

func _initialize():
	run.call_deferred()

func verify(ok,label):
	print(label,"   ",ok)
	failed = failed or not ok

func launch(fresh):
	city = preload("downtown.tscn").instantiate()
	w = city.war
	w.live_caps = true
	w.save_path = PATH
	w.fresh = fresh
	root.add_child(city)
	city.set_physics_process(false)
	ui = city.manpower
	w.fronts.planning = false
	await process_frame

func capture(i,winner):
	# Resolve an occupied front without waiting for AI pathing and combat.
	var fight = {"block":i,"attack":winner,"owner":city.gang(i),"units":[],"involved":false,"entered":false}
	w.fronts.battles[i] = fight
	w.fronts.resolve(fight,true)

func check_edges():
	var live = w.influence.coverage(0)
	var gold = []
	for i in city.blocks.size():
		if ui.border_color(i,live,live)==ui.GOLD:
			gold.append(i+1)
	verify(gold==[4,15,24],"Gold matches reachable Spokane blocks")
	w.fronts.start(15,14,false)
	ui.select(14)
	var preview = w.influence.forecast(0,15)
	verify(ui.border_color(14,live,preview)==ui.ALERT and ui.border_color(3,live,live)==ui.GOLD and ui.border_color(23,live,live)==ui.GOLD,"Selected battle stays red between gold neighbors")
	for scale in [1.0,2.4,9.0]:
		ui.zoom_at(ui.VIEW.get_center(),scale)
		var inset = true
		for i in [3,14,23]:
			var shape = ui.polygon(city.blocks[i])
			var rings = ui.status_rings(shape)
			inset = inset and rings.size()==1
			for point in rings[0]:
				inset = inset and Geometry2D.is_point_in_polygon(point,shape)
		verify(inset,"Status lines stay inside each block at zoom "+str(scale))
		await process_frame
	w.fronts.resolve(w.fronts.battles[14],false)
	ui.reset()
	ui.select(city.district)

func run():
	await launch(true)
	var sites = w.projects
	verify(sites.sites.size()==3 and sites.markers.size()==3,"Three physical HQs")
	ui.open()
	await process_frame
	await check_edges()
	var at = ui.origin+ui.center(17)*ui.factor
	var point = (at-ui.origin)/ui.factor
	ui.zoom_at(at,3.0)
	verify(((at-ui.origin)/ui.factor).distance_to(point)<0.01,"Cursor anchored zoom")
	var held = InputEventMouseButton.new()
	held.button_index = MOUSE_BUTTON_LEFT
	held.position = ui.layout()*ui.VIEW.get_center()
	held.pressed = true
	var before = ui.origin
	var focus = ui.selected
	ui.pointer(held)
	var move = InputEventMouseMotion.new()
	move.position = ui.layout()*(ui.VIEW.get_center()+Vector2(34,12))
	ui.pointer(move)
	held.position = move.position
	held.pressed = false
	ui.pointer(held)
	verify((ui.origin-before).is_equal_approx(Vector2(34,12)) and ui.selected==focus,"Drag pans without selecting")
	ui.layers.fill(true)
	ui.select(17)
	ui.click(ui.layout()*ui.BUILD_BUTTON.get_center(),false)
	await process_frame
	var id = city.geo.by_block[17][-1]
	var foot = city.occlusion.bounds[id].get_center()
	ui.click(ui.layout()*(ui.origin+foot*ui.factor),false)
	verify(ui.property_id==id and ui.preview==17,"Footprint selected on map")
	ui.close()
	verify(sites.begin(0,17,id),"First satellite")
	sites.tick(180)
	sites.tick(300)
	verify(sites.begin(0,15,city.geo.by_block[15][0]),"Construction at capture")
	var seats = city.life.pop.totals[17]
	w.deployment.targets[17] = 6
	capture(16,1)
	verify(w.deployment.targets[17]==8,"Maintained target raised")
	verify(w.deployment.bases.get(17)=="HQ" and w.deployment.minimum(17)==8 and not sites.sites.has(16),"HQ succeeds, eight required")
	verify(sites.sites[17].building==id and city.life.pop.totals[17]==seats,"Promotion retains building and population")
	ui.open()
	var item = ui.alerts.find(sites.news[0])
	ui.page = item/3
	ui.click(ui.layout()*ui.alert_rect(item%3).get_center(),false)
	verify(ui.selected==17 and (ui.origin+ui.center(17)*ui.factor).is_equal_approx(ui.VIEW.get_center()),"Alert centers new HQ")
	await process_frame
	ui.close()
	w.save_state()
	city.free()
	await launch(false)
	verify(w.restored and w.deployment.bases.get(17)=="HQ" and w.projects.markers.has(17),"Promoted HQ survives reload")
	capture(17,1)
	verify(not city.owners.has(0) and w.org.members(0).is_empty() and w.projects.defeated.has(0),"Unfinished site cannot rescue defeated team")
	verify(not w.projects.sites.has(15) and not w.deployment.bases.has(15),"Abandoned construction removed")
	w.save_state()
	city.free()
	await launch(false)
	verify(w.restored and w.projects.defeated.has(0) and not city.owners.has(0),"Defeat persists")
	city.free()
	await launch(true)
	var rival = w.deployment.bases.find_key("HQ")
	for i in w.deployment.bases:
		if city.gang(i)==1:
			rival = i
	var project = w.projects
	project.plan(1)
	var satellite = project.active(1)
	verify(satellite>=0,"Rival has a backup project")
	project.tick(180)
	capture(rival,0)
	verify(w.deployment.bases.get(satellite)=="HQ" and city.gang(satellite)==1,"Rival promotes clubhouse")
	capture(satellite,0)
	for step in 100:
		city.life.tick(0.1,0,0)
		w.tick(0.1,false)
	verify(w.org.members(1).is_empty() and not city.owners.has(1) and w.projects.active(1)<0,"Eliminated rival stays out of play")
	city.free()
	DirAccess.remove_absolute(PATH)
	quit(1 if failed else 0)
