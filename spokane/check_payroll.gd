extends SceneTree
var failed = false
var c
var w
var s
var ledger
var ui
const PATH = "user://check_payroll.json"

func _initialize():
	run.call_deferred()

func check(ok,label):
	print(label,"   ",ok)
	failed = failed or not ok

func launch(fresh):
	c = preload("downtown.tscn").instantiate()
	w = c.war
	w.save_path = PATH
	w.fresh = fresh
	w.ground = fresh
	root.add_child(c)
	c.set_physics_process(false)
	w.fronts.planning = false
	s = w.start
	ui = c.manpower
	ledger = s.ledger
	await physics_frame

func key(code):
	var event = InputEventKey.new()
	event.pressed = true
	event.keycode = code
	c._input(event)

func click(rect):
	ui.click(ui.layout()*rect.get_center(),false)

func run():
	await launch(true)
	var h = s.homes[0]
	var j = c.CITY.blocks[h].adj[0]
	c.owners[j] = 0
	var ids = c.geo.by_block[j].duplicate()
	ids.sort_custom(func(a,b):return c.geo.buildings[a].floor_area<c.geo.buildings[b].floor_area)
	var id = ids[0]
	var sites = w.projects
	var price = sites.cost(id,true)
	s.treasury[0] += price-50000
	ledger.seed += price-50000
	var housing = c.geo.housing(j)
	check(not sites.begin(0,j,id,true) and not s.may_order(j),"Recruit permissions")
	key(KEY_F4)
	ui.open()
	ui.layers.fill(true)
	ui.select(j,id)
	click(ui.PLANT)
	await process_frame
	check(ui.industrial and ui.preview==j,"Map factory preview")
	click(ui.BUILD_BUTTON)
	click(ui.BUILD_BUTTON)
	check(sites.building(j) and s.treasury[0]==50000 and c.geo.housing(j)<housing,"HQ funds committed and housing displaced")
	ui.close()
	sites.tick(1)
	check(sites.sites[j].left==180,"Construction waits for physical payment")
	s.q.freight.tick(300)
	sites.tick(90)
	w.save_state()
	c.free()
	await launch(false)
	sites = w.projects
	check(w.restored and sites.sites[j].factory and sites.sites[j].left==90 and not s.override_rank,"Project restored with override off")
	sites.tick(90)
	s.tick(10)
	check(s.factories[j].stock>0 and not w.deployment.bases.has(j),"Finished factory produces without projecting influence")
	key(KEY_F4)
	check(sites.abandon(j) and c.geo.housing(j)==housing and not sites.abandon(h),"Restore housing and protect last factory")
	sites.tick(301)
	check(not sites.begin(0,j,id),"Deny unaffordable project")
	s.treasury[0] += 200000
	ledger.seed += 200000
	check(sites.begin(0,j,id) and sites.abandon(j) and not sites.building(j),"Cancel without refund")
	check(sites.begin(0,j,id),"Begin clubhouse")
	s.q.freight.tick(300)
	sites.tick(180)
	check(s.region(0,j)==j,"Regional command")
	var crew = w.org.members(0)
	var captain = crew[1]
	var lt = crew[2]
	var guard = crew.back()
	s.guards[guard.title] = j
	var bag = s.funds(lt)
	bag.batches[2] = 10000
	ledger.book(0).gross += 7800
	var before = s.treasury[0]
	s.route_cash(0,bag,s.door(j),j,lt)
	check(bag.earned==800 and ledger.clubs[j]==10000 and s.funds(guard).earned==800,"Local deposit and guard pay")
	var courier = s.funds(captain)
	s.pickup_club(0,courier,s.door(j),captain)
	check(ledger.carried(courier)==6200 and courier.earned==0,"Captain carries net receipts without advance wages")
	s.route_cash(0,courier,s.door(h),h,captain)
	check(courier.earned==700 and s.treasury[0]-before==3000 and ledger.discrepancy(s)==0,"Regional HQ settlement and conservation")
	for k in 60:
		ledger.close_period(s,0)
	check(ledger.discrepancy(s)==0 and ledger.history[0].size()==60,"Two hours of payroll with prolonged supply loss")
	key(KEY_J)
	await process_frame
	var time = s.elapsed
	c._physics_process(1)
	check(ui.report and c.chart.visible and time==s.elapsed,"Financial report pauses time")
	key(KEY_ESCAPE)
	check(not c.chart.visible,"Report closes")
	w.save_state()
	c.free()
	await launch(false)
	check(w.restored and ledger.discrepancy(s)==0 and ledger.history[0].size()==60,"History, balances and construction restored")
	c.owners[h] = 1
	w.org.clear_post(h,0)
	check(w.deployment.bases[j]=="HQ" and s.player_home==j and not s.factories.has(h),"HQ relocates and old factory closes")
	c.free()
	DirAccess.remove_absolute(PATH)
	await benchmark(false)
	await benchmark(true)
	await player_jobs()
	await soldier_batches()
	quit(1 if failed else 0)

# Exercise the live wage rules against the two design examples.
func benchmark(wartime):
	await launch(true)
	var g = 1
	var h = s.homes[g]
	var club = c.CITY.blocks[h].adj[0]
	c.owners[club] = g
	w.deployment.bases[club] = "Clubhouse"
	s.q.shops[club] = {"team":g,"cut":0,"supplier":0,"due":{},"kit":s.Gear.empty()}
	var sizes = [12,5,2,2,12,8,58,1] if wartime else [30,10,5,2,12,8,32,1]
	var gross = 400000 if wartime else 1000000
	var people = w.org.members(g)
	for n in w.roster:
		if people.size()>=100:
			break
		if n.role=="vacant":
			w.life.pop.replace_member(n,g,h,0)
			people.append(w.roster[n.index])
	s.guards.clear()
	var idx = 0
	for role in sizes.size():
		var pool = roundi(gross*[0.12,0.10,0.08,0.07,0,0,0,0][role])
		for k in sizes[role]:
			var n = people[idx]
			idx += 1
			n.rank = [0,1,2,3,0,0,0,4][role]
			var bag = s.funds(n)
			if role<4:
				ledger.pay(bag,pool/sizes[role]+int(k<pool%sizes[role]),role)
			elif role in [4,5]:
				s.guards[n.title] = club if role==4 else h
	var row = ledger.book(g)
	row.gross = gross
	row.sales = gross
	ledger.deposit(s,g,club,gross)
	ledger.clubs[club] = 0
	ledger.settle(s,g,h,0,gross)
	ledger.close_period(s,g)
	check(row.bonus==(48000 if wartime else 0) and row.welfare==(12000 if wartime else 76800),"Wartime guard top-ups and welfare" if wartime else "Normal guard pay and welfare cap")
	check(s.treasury[g]-s.STARTING_CASH==(120000 if wartime else 373200) and ledger.discrepancy(s)==0,"Exact treasury and ledger for $%d" % (gross/100))
	c.free()

func receive(n):
	c.player.position = s.door(s.homes[0])
	n.body.position = c.player.position
	s.staff()
	s.work()
	check(s.incoming.has(n.title),"Assigned courier brings cash to player")
	s.officer_action(0,c.player.position)

func player_jobs():
	await launch(true)
	var h = s.homes[0]
	var crew = w.org.members(0)
	w.org.player_rank = 1
	s.staff()
	var recruit = crew.filter(func(n):return s.assignments[0].get(n.title)==s.PLAYER)[0]
	var lt = crew[2]
	var captain = crew[1]
	var sale = s.funds(recruit)
	sale.cash = 1000
	sale.origin = h
	ledger.book(0).gross = 1000
	s.request = true
	receive(recruit)
	check(s.wallet.batches[1]==1000 and sale.earned==120 and not s.wallet.earned,"Soldier collects without early pay")
	key(KEY_Q)
	s.officer_action(0,lt.body.position)
	check(s.wallet.earned==100 and s.funds(lt).batches[2]==1000,"Player Soldier paid at Lieutenant")
	s.route_cash(0,s.funds(lt),captain.body.position,h,lt)
	s.route_cash(0,s.funds(captain),s.door(h),h,captain)
	check(ledger.discrepancy(s)==0,"Player work balances")
	w.org.player_rank = 2
	var soldier = s.nearest_member(0,1,c.player.position,INF)
	s.funds(soldier).batches[1] = 1000
	ledger.book(0).gross += 880
	receive(soldier)
	s.officer_action(0,captain.body.position)
	check(s.wallet.earned==180 and ledger.discrepancy(s)==0,"Player Lieutenant handoff")
	s.depart(captain)
	check(s.q.caches.back().money+s.q.caches.back().receipts==770 and ledger.discrepancy(s)==0,"Casualty leaves wealth and receipts on site")
	var j = c.CITY.blocks[h].adj[0]
	c.owners[j] = 0
	s.override_rank = true
	w.projects.begin(0,j,c.geo.by_block[j][0])
	s.q.freight.tick(300)
	w.projects.tick(180)
	s.override_rank = false
	w.org.player_rank = 3
	ledger.book(0).gross += 700
	ledger.deposit(s,0,j,1000)
	s.officer_action(0,s.door(j))
	s.officer_action(0,s.door(h))
	check(s.wallet.earned==250 and ledger.discrepancy(s)==0,"Player Captain collects and delivers regional cash")
	ledger.book(0).gross += 700
	ledger.deposit(s,0,j,1000)
	c.owners[j] = 1
	w.org.clear_post(j,0)
	check(s.q.caches.back().receipts==620 and ledger.discrepancy(s)==0,"Captured clubhouse drops stored receipts exactly once")
	c.free()

func soldier_batches():
	await launch(true)
	var h = s.homes[0]
	var crew = w.org.members(0)
	w.org.player_rank = 1
	s.staff()
	var recruit = crew.filter(func(n):return s.assignments[0].get(n.title)==s.PLAYER)[0]
	var lt = crew[2]
	var sale = s.funds(recruit)
	sale.origin = h
	s.request = true
	for i in 10:
		sale.cash = 1000*(1+i%2)
		ledger.book(0).gross += sale.cash
		receive(recruit)
		if i==2:
			key(KEY_Q)
			check(s.wallet.get("turn_in",false),"Q selects early delivery")
			key(KEY_Q)
			check(not s.wallet.turn_in,"Q resumes collection")
	check(w.respect==0 and recruit.reputation==7.5,"$150 delivered by Recruit, no pickup bonus")
	check(s.drops(s.wallet)==10 and s.wallet.batches[1]==15000 and sale.earned==1800,"Ten variable-size drop-offs")
	sale.cash = 1000
	ledger.book(0).gross += sale.cash
	s.officer_action(0,lt.body.position)
	check(w.respect==7.5 and lt.reputation==0,"$150 turn-in credits only the Soldier")
	check(sale.cash==1000 and s.drops(s.wallet)==0 and s.wallet.earned==1500 and ledger.discrepancy(s)==0,"Full load goes to Lieutenant once")
	receive(recruit)
	sale.cash = 1000
	ledger.book(0).gross += sale.cash
	key(KEY_Q)
	s.officer_action(0,lt.body.position)
	check(sale.cash==1000 and s.wallet.earned==1600 and not s.wallet.has("turn_in"),"Early delivery while another pickup is ready")
	var soldier = s.nearest_member(0,1,c.player.position,INF)
	var bag = s.funds(soldier)
	for i in 10:
		if i>0:
			sale.cash = 1000
			ledger.book(0).gross += sale.cash
		s.deliver(sale,soldier,recruit)
	sale.cash = 1000
	ledger.book(0).gross += sale.cash
	check(s.deliver(sale,soldier,recruit)==0 and sale.cash==1000 and s.drops(bag)==10,"NPC accepts ten and refuses overflow")
	w.save_state()
	var name_key = soldier.title
	c.free()
	await launch(false)
	bag = s.accounts[name_key]
	check(s.drops(bag)==10 and ledger.discrepancy(s)==0,"Load count and cash survive reload")
	lt = w.org.members(0)[2]
	soldier = w.org.members(0).filter(func(n):return n.title==name_key)[0]
	soldier.body.position = lt.body.position
	s.work()
	check(s.drops(bag)==0 and bag.earned==1000 and ledger.discrepancy(s)==0,"NPC turns in full load immediately")
	c.free()
	DirAccess.remove_absolute(PATH)
