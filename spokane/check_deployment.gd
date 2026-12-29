extends SceneTree

const PATH = "user://test_deployment.json"
var failed = false
var city
var w
var d

func verify(ok,label):
	print(label,"   ",ok)
	failed = failed or not ok

func _initialize():
	run.call_deferred()

func launch():
	city = preload("downtown.tscn").instantiate()
	w = city.war
	w.save_path = PATH
	root.add_child(city)
	city.set_physics_process(false)
	w.fronts.planning = false
	d = w.deployment
	await physics_frame

func key(code):
	var e = InputEventKey.new()
	e.keycode = code
	e.pressed = true
	root.push_input(e)

func click(point,bulk=false):
	var e = InputEventMouseButton.new()
	e.position = city.manpower.layout()*point
	e.pressed = true
	e.button_index = MOUSE_BUTTON_LEFT
	e.shift_pressed = bulk
	root.push_input(e,true)
	e.pressed = false
	root.push_input(e,true)

func run():
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	await launch()
	print("HQ ",d.bases)
	verify(d.bases.size()==3 and d.minimum(16)==8 and d.minimum(15)==1,"Opening garrisons")
	verify(d.frontline(15) and not d.frontline(16),"Border classification")
	verify(d.neighbors(15).has(17) and not d.neighbors(15).has(26) and not d.neighbors(15).has(14),"Two friendly steps only")
	var start = d.stats()
	key(KEY_M)
	await process_frame
	await process_frame
	var ui = city.manpower
	verify(city.chart.visible,"Unified map")
	click(ui.origin+Vector2(463,350)*ui.factor)
	verify(ui.selected==15 and ui.pool>5,"Select friendly donor pool")
	click(ui.PLUS.get_center(),true)
	verify(d.moving.size()==5 and ui.rows[15].assigned==start[15].assigned+5,"Bulk order")
	click(ui.LOCK.get_center())
	verify(d.targets[15]==start[15].assigned+5,"Maintain strength target")
	var n = d.moving[0]
	var home = n.home_id
	var title = n.title
	var initial = n.body.position
	verify(n.block==15 and home!=15 and d.location(n)==home and n.role=="transfer","Independent post, home, street")
	verify(d.stats()[home].local==start[home].local and d.stats()[15].local==start[15].local,"Reassignment doesn't generate recruits")
	verify(not w.fronts.nearby(0,home,initial).has(n),"Reserved from combat dispatch")
	key(KEY_M)
	for k in 12:
		d.tick(0.05)
	var point = n.body.position
	verify(point.distance_to(initial)>1 and point.distance_to(initial)<=3.61,"Walk without teleporting")
	w.save_state()
	city.free()
	await launch()
	n = d.moving.filter(func(m):return m.title==title)[0]
	verify(d.moving.size()==5 and d.targets.has(15) and n.home_id==home and n.block==15 and n.body.position.distance_to(point)<0.01,"Transfer and target restored")
	for k in 1600:
		d.tick(0.05)
		if d.moving.is_empty():
			break
	verify(n.role=="patrol" and d.location(n)==15 and d.moving.is_empty(),"Patrol after arrival")
	w.damage(n,100,Vector3.RIGHT)
	verify(w.roster[n.index].home_id==home and w.roster[n.index].block==home and w.roster[n.index].role=="training","Replacement trains at origin")
	d.review()
	verify(d.stats()[15].incoming==1,"Maintained vacancy receives reinforcement")
	var released = d.order(15,-5)
	verify(released==5 and d.stats()[15].assigned>=1,"Release surplus")
	var before = d.stats()
	var two = before[17].idle[0]
	verify(d.dispatch(two,[17,16,15]),"Two-block route built")
	var walls = true
	for k in 1800:
		var previous = two.body.position
		d.tick(0.05)
		walls = walls and w.fronts.nav.clear(previous,two.body.position)
		if two.role!="transfer":
			break
	verify(walls and d.location(two)==15,"Walk both legs around buildings")
	city.free()
	DirAccess.remove_absolute(PATH)
	await launch()
	d.bases[15] = "Clubhouse"
	for i in [16,15,17]:
		for m in d.stats()[i].idle:
			m.role = "crew"
	d.review()
	var after = d.stats()
	verify(after[16].incoming>0 and after[15].incoming==0 and after[17].incoming==0,"HQ first")
	for k in 8:
		d.review()
	after = d.stats()
	verify(after[16].assigned==8 and after[15].assigned==6 and after[17].assigned==1,"All mandatory targets filled once")
	var chain = d.moving[0].chain
	var dest = chain.back()
	city.owners[dest] = 1
	d.tick(0.1)
	verify(d.moving.all(func(m):return m.block!=dest),"Lost destination recalls orders")
	city.free()
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	quit(1 if failed else 0)
