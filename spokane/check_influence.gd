extends SceneTree

const Influence = preload("influence.gd")
var failed = false

func verify(ok,label):
	print(label,"   ",ok)
	failed = failed or not ok

func _initialize():
	run.call_deferred()

func run():
	var blocks = []
	var owners = []
	for i in 13:
		var adj = []
		if i>0:
			adj.append(i-1)
		if i<12:
			adj.append(i+1)
		blocks.append({"adj":adj})
		owners.append(0)
	var f = Influence.calculate(blocks,owners,{0:"HQ",12:"Construction"},0)
	verify(f.map(func(p):return p.percent)==[100,100,80,40,20,10,5,0,0,0,0,0,0],"Half-life and unfinished site")
	f = Influence.calculate(blocks,owners,{0:"HQ",12:"Clubhouse"},0)
	verify(f[6].percent==10 and f[6].sources.size()==2,"Two distant contributions")
	f = Influence.calculate(blocks,owners,{0:"HQ",4:"Clubhouse"},0)
	verify(f[2].percent==100,"Overlap cap")
	owners[3] = 1
	f = Influence.calculate(blocks,owners,{0:"HQ"},0)
	verify(f[3].percent==40 and f[4].percent==0,"Border projection without crossing")
	owners[3] = 0
	blocks[0].adj.append(2)
	f = Influence.calculate(blocks,owners,{0:"HQ"},0)
	verify(f[2].percent==100 and f[2].sources.size()==1,"Shortest path counted once")
	var city = preload("downtown.tscn").instantiate()
	city.war.save_path = ""
	city.war.live_caps = true
	root.add_child(city)
	await physics_frame
	var w = city.war
	var ui = city.manpower
	var potential = 0.0
	var supported = true
	for i in city.blocks.size():
		var field = w.influence.coverage(city.gang(i))
		potential += ui.estimate(i,field)
		supported = supported and field[i].percent>0
	verify(supported,"All starting territory connected")
	var opening = w.roster.filter(w.org.active).size()
	print("Forecast ",potential," vs active ",opening)
	verify(absf(opening-potential)<1.51 and opening<400,"Per-gang fractional capacity")
	var victim = w.roster[32]
	w.damage(victim,100,Vector3.RIGHT)
	verify(w.roster.filter(w.org.active).size()==opening-1 and w.roster[victim.index].role=="vacant","Vacancy waits")
	w.fronts.start(15,14,false)
	var gone = w.fronts.battles[14]
	w.fronts.battles[16] = {}
	city.life.pop.enroll()
	verify(w.roster.filter(w.org.active).size()==opening-1,"Contested home blocks recruitment")
	w.fronts.battles.erase(16)
	w.fronts.resolve(gone,false)
	city.life.pop.enroll()
	verify(w.roster.filter(w.org.active).size()==opening and w.roster.any(func(n):return n.role=="training" and n.home_id==16),"New member trains at home")
	var key = InputEventKey.new()
	key.keycode = KEY_M
	key.pressed = true
	root.push_input(key)
	await process_frame
	var site = 17
	var c = city.CITY.blocks[site].c
	ui.click(ui.layout()*(ui.origin+Vector2(c[0],c[1])*ui.factor),false)
	await process_frame
	await process_frame
	ui.click(ui.layout()*ui.BUILD_BUTTON.get_center(),false)
	verify(ui.preview==site and ui.preview_field[26].percent>w.influence.coverage(0)[26].percent,"Map preview")
	verify(not w.deployment.bases.has(site) and w.influence.coverage(0)[26].percent==80,"No live changes")
	key.keycode = KEY_ESCAPE
	root.push_input(key)
	verify(not city.chart.visible,"Escape closes map")
	verify(w.border(14),"Supported attack")
	city.owners[15] = 1
	verify(w.influence.coverage(0)[14].percent==0 and not w.border(14),"Cache invalidation on loss")
	city.free()
	quit(1 if failed else 0)
