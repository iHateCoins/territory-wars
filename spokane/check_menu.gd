extends SceneTree

var app
var failed = false

func verify(value,label):
	print(label,"   ",value)
	failed = failed or not value

func press(id):
	var b = app.buttons[id]
	verify(b.visible and not b.disabled,id+" available")
	b.grab_focus()
	for down in [true,false]:
		var event = InputEventKey.new()
		event.keycode = KEY_ENTER
		event.pressed = down
		root.push_input(event)
	await process_frame
	await process_frame

func escape():
	var e = InputEventKey.new()
	e.keycode = KEY_ESCAPE
	e.pressed = true
	root.push_input(e)
	await process_frame

func _initialize():
	run.call_deferred()

func run():
	app = preload("main.tscn").instantiate()
	app.auto_path = "user://check_menu_auto.json"
	app.manual_path = "user://check_menu_manual.json"
	for path in [app.auto_path,app.manual_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	root.add_child(app)
	await process_frame
	verify(app.buttons.new.has_focus() and app.buttons.load.disabled,"New install")
	await press("new")
	verify(app.city!=null and not paused and not app.screen.visible,"New campaign")
	var key = InputEventKey.new()
	key.keycode = KEY_M
	key.pressed = true
	root.push_input(key)
	await process_frame
	verify(app.city.chart.visible,"M opens map")
	await escape()
	verify(not app.city.chart.visible and not paused and not app.screen.visible,"Escape closes only the map")
	app.city.geo.conversions["test"] = "clubhouse"
	app.city.war.respect = 104
	app.city.war.fronts.plan_in = 42.0
	app.city.war.hp = 63
	app.city.zoom = 60
	app.city.player.position = Vector3(533,0,384)
	app.city.trigger = true
	await escape()
	var hp = app.city.war.hp
	await physics_frame
	await physics_frame
	verify(paused and not app.city.trigger and app.city.war.fronts.plan_in==42.0,"Escape pauses simulation")
	await press("save")
	verify(app.buttons.load.disabled==false and app.notice.text.contains("complete"),"Manual stored")
	await escape()
	verify(not paused,"Escape resumes")
	app.city.war.respect = 207
	await escape()
	await press("main")
	verify(app.city==null and app.buttons["continue"].has_focus(),"Main menu")
	await press("continue")
	verify(app.city.war.respect==207,"Autosave is current")
	await escape()
	await press("load")
	await press("cancel")
	verify(app.city.war.respect==207,"Cancel load")
	await press("load")
	await press("accept")
	verify(app.city.war.respect==104 and app.city.zoom==60 and app.city.player.position.distance_to(Vector3(533,0,384))<0.25 and absf(app.city.war.hp-hp)<1,"Manual rollback")
	await escape()
	await press("main")
	await press("new")
	await press("accept")
	verify(app.city.war.respect==0,"Fresh campaign ignores old save")
	await escape()
	await press("main")
	await press("load")
	await press("accept")
	verify(app.city.war.respect==104 and app.city.geo.conversions.get("test")=="clubhouse","Manual survives new game")
	var car = app.city.life.cars[1]
	app.city.life.riding = car
	app.city.player.position = car.body.position
	await escape()
	await press("main")
	await press("continue")
	verify(app.city.life.riding==app.city.life.cars[1] and not app.city.player.visible,"Driving restored")
	await escape()
	await press("main")
	await press("influence")
	await press("accept")
	var w = app.city.war
	var opening = w.roster.filter(w.org.active).size()
	verify(w.live_caps and opening<400,"Influence launch")
	await escape()
	await press("main")
	await press("continue")
	w = app.city.war
	verify(w.live_caps and w.roster.filter(w.org.active).size()==opening and w.roster.all(func(n):return n.role!="vacant" or not n.body.visible),"Vacancies restored")
	await escape()
	await press("main")
	await press("ground")
	await press("accept")
	w = app.city.war
	verify(w.ground and w.live_caps and w.org.members(0).size()==8,"Ground Up launch")
	await escape()
	await press("main")
	await press("continue")
	w = app.city.war
	verify(w.restored and w.ground and w.start.factories.size()==3,"Ground Up continue")
	await escape()
	await press("main")
	for path in [app.auto_path,app.manual_path]:
		DirAccess.remove_absolute(path)
	app.free()
	quit(1 if failed else 0)
