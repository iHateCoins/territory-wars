extends SceneTree
const PATH = "user://m9_supply_check.json"
var c
var w
var s
var q
var failed = false

func _initialize():
	run.call_deferred()

func check(ok,label):
	print(label,"   ",ok)
	failed = failed or not ok

func launch(fresh):
	c = preload("res://spokane/downtown.tscn").instantiate()
	w = c.war
	w.save_path = PATH
	w.fresh = fresh
	w.ground = true
	root.add_child(c)
	c.set_physics_process(false)
	w.fronts.planning = false
	s = w.start
	q = s.q
	await physics_frame

func key(code):
	var e = InputEventKey.new()
	e.keycode = code
	e.pressed = true
	c._input(e)

func click_panel(x,y):
	var e = InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = w.get_global_transform_with_canvas()*(q.PANEL.position+Vector2(x,y))
	c._input(e)
	check(not c.trigger and c.click_position==null,"Panel consumes fire input")

func run():
	await launch(true)
	var home = s.homes[0]
	var door = s.door(home)
	var b = s.wallet
	var k = b.kit
	var truck = q.freight
	for g in 3:
		var guns = 0
		var rounds = 0
		for n in w.org.members(g):
			var kit = s.funds(n).kit
			guns += kit.pistol
			rounds += kit.loaded+kit.ammo
			if (kit.pistol==1)!=(n.rank>0) or s.funds(n).wealth!=0:
				failed = true
		check(guns==5 and rounds==75,"Five pistols and 75 rounds for gang "+str(g))
	w.shoot()
	check(w.shots.is_empty() and b.wealth==0 and k.pistol==0,"Recruit starts broke and cannot shoot")
	check(q.purchase(home,0,1)!="","No overdraft")
	b.wealth = 20000
	s.ledger.seed += 20000
	c.player.position = s.door(s.homes[1])
	check(q.purchase(home,0,1)!="" and q.purchase(s.homes[1],0,1)!="","No remote or rival sale")
	c.player.position = door
	key(KEY_TAB)
	key(KEY_1)
	click_panel(105,136)
	key(KEY_4)
	key(KEY_5)
	await process_frame
	key(KEY_TAB)
	var store = q.shops[home]
	check(b.wealth==1700 and store.cut==1830 and store.supplier==16470 and store.kit.ammo==285,"Real counter input and exact 90/10 split")
	check(k.pack==1 and s.Gear.capacity(b)==15 and k.vest==1,"Equipment active")
	w.damage(null,20,Vector3.ZERO,{"team":1,"dir":Vector3.RIGHT})
	check(w.hp==85,"Vest mitigates gunfire")
	w.shoot()
	check(w.shots.is_empty(),"No firing while loading")
	s.elapsed += 1.7
	s.weapons()
	for j in 16:
		w.shoot()
	check(w.shots.size()==15 and k.loaded+k.ammo==0,"Finite loaded rounds")
	w.shots.clear()
	check(q.purchase(home,1,16)=="" and b.wealth==100,"$1 per round")
	s.elapsed += 2
	s.weapons()
	w.shoot()
	key(KEY_R)
	s.elapsed += 2
	s.weapons()
	check(k.loaded==15 and k.ammo==0,"Manual partial reload conserves rounds")
	w.shots.clear()
	var car = c.life.cars[1]
	c.player.position = car.body.position+car.body.basis.x*2
	key(KEY_6)
	check(k.pistol==1,"Trunk shortcuts require inventory")
	key(KEY_I)
	key(KEY_6)
	check(k.pistol==0 and q.trunks.has(1) and b.wealth==0,"Stow in one physical vehicle")
	click_panel(236,255)
	key(KEY_ESCAPE)
	check(not q.menu,"Escape closes kit")
	check(k.ammo==15 and b.wealth==100 and k.pistol==1,"Retrieve from same vehicle")
	c.player.position = door
	check(truck.dispatch(0,-1,home),"Restock dispatched")
	truck.tick(0.1)
	check(store.kit.ammo==269 and truck.jobs[0].kit.ammo==31,"Goods stay on van before arrival")
	check(s.ledger.discrepancy(s)==0,"Cash conservation during transit")
	w.save_state()
	c.free()
	await launch(false)
	truck = q.freight
	store = q.shops[home]
	check(w.restored and truck.jobs.size()==1 and s.wallet.kit.ammo==15,"Saved cargo, personal gear and vehicle restored")
	truck.tick(300)
	check(store.kit.ammo==300 and s.treasury[0]==101990 and truck.held_cash()==17910,"Restock on arrival and supplier collection")
	truck.tick(300)
	check(truck.jobs.is_empty() and s.ledger.discrepancy(s)==0,"Off-map wholesale settlement")
	s.ledger.seed += 1234
	q.earmark(home,"@player",1234)
	c.player.position = s.door(s.homes[1])
	check(q.collect_pay(home)==0 and s.wallet.wealth==100,"Remote wages stay at HQ")
	c.player.position = door
	check(q.collect_pay(home)==1234 and q.collect_pay(home)==0 and s.wallet.wealth==1334,"Collect named wages once")
	var j = c.CITY.blocks[home].adj[0]
	c.owners[j] = 0
	s.override_rank = true
	check(w.projects.begin(0,j,c.geo.by_block[j][0]),"Physical construction dispatch")
	w.projects.tick(10)
	check(w.projects.sites[j].left==180 and truck.held_cash()==100000,"No construction before delivery")
	truck.tick(300)
	w.projects.tick(180)
	check(q.shops[j].kit.ammo==0 and truck.dispatch(0,home,j),"Clubhouse needs a shipment")
	check(store.kit.ammo==240 and q.shops[j].kit.ammo==0,"Stock debited at source")
	truck.tick(300)
	truck.tick(300)
	check(q.shops[j].kit.ammo==60,"Clubhouse accepts shipment")
	var npc = w.org.members(0).back()
	var bag = s.funds(npc)
	bag.wealth = 4500
	s.ledger.seed += 4500
	npc.body.position = door
	npc.ambition = 20
	q.shop_task(npc,bag)
	q.shop_task(npc,bag)
	check(bag.kit.pistol==1 and bag.kit.ammo==15 and bag.wealth==0,"NPC buys on foot with own money")
	var pos = npc.body.position
	w.damage(npc,200,Vector3.ZERO)
	check(q.caches.size()==1 and q.caches[0].kit.ammo==15,"Death leaves inventory")
	c.player.position = s.door(j)
	check(not q.loot(c.player.position),"No remote looting")
	c.player.position = pos
	key(KEY_E)
	s.tick(0.01)
	check(s.wallet.kit.ammo==30,"Nearby recovery")
	c.player.position = door
	check(truck.dispatch(0,-1,home),"Replacement shipment dispatched")
	# Exercise the actual projectile sweep, with no traffic or pedestrians in the way.
	var van = truck.vans[0]
	var location = Vector3(-20,0,-20)
	van.position = location
	c.player.position = location+Vector3.RIGHT*10
	c.life.damage_rng.seed = 41
	await physics_frame
	for attempt in 150:
		if truck.jobs.is_empty():
			break
		var side = van.global_basis.x
		w.launch(location-side*3,side,12,Color.WHITE,1)
		w.advance_shots(0.1)
		if not w.shots.is_empty():
			break
	check(w.shots.is_empty(),"Freight impact consumes projectile")
	await physics_frame
	check(truck.jobs.is_empty() and q.caches.size()==2 and q.caches[0].kit.pistol==1 and q.caches[1].kit.ammo==75,"Disabled shipment drops actual cargo")
	c.player.position = location
	check(q.loot(location) and s.wallet.kit.ammo==105 and not q.loot(location),"Recover shipment once, excess equipment remains")
	c.player.position = door
	w.hp = 0
	w.tick(0.02,false)
	check(s.wallet.kit.pistol==0 and s.wallet.wealth==0 and q.caches.size()>=1,"Player death drops cash and equipment")
	check(s.ledger.discrepancy(s)==0,"Final cash conservation")
	c.free()
	DirAccess.remove_absolute(PATH)
	quit(1 if failed else 0)
