extends SceneTree

const PATH = "user://check_ground.json"
var city
var w
var s
var failed = false

func _initialize():
	run.call_deferred()

func check(ok,label):
	print(label,"   ",ok)
	failed = failed or not ok

func launch(fresh):
	city = preload("downtown.tscn").instantiate()
	w = city.war
	w.fresh = fresh
	w.ground = fresh
	w.save_path = PATH
	s = w.start
	root.add_child(city)
	city.set_physics_process(false)
	w.fronts.planning = false
	await physics_frame

func press_e():
	var event = InputEventKey.new()
	event.keycode = KEY_E
	event.pressed = true
	city._input(event)
	s.tick(0.01)

func run():
	await launch(true)
	check(w.live_caps and w.ground and city.owners.count(s.NEUTRAL)==25,"25 neutral blocks")
	check(s.wallet.earned==0 and s.customers.is_empty() and w.org.player_rank==0 and w.respect==0,"No established demand or player wealth")
	for g in 3:
		var i = s.homes[g]
		var ranks = [int(g==0),0,0,0,0]
		for n in w.org.members(g):
			ranks[n.rank]+=1
		check(ranks==[4,2,1,1,1],"Nine members including the player for team "+str(g))
		var f = s.factories[i]
		var hq = w.projects.sites[i].building
		check(city.owners.count(g)==1 and f.id!=hq and city.geo.by_block[i].has(hq) and city.geo.by_block[i].has(f.id) and s.treasury[g]==100000 and f.stock==24,"Independent factory and HQ with $1,000")
		check(w.deployment.minimum(i)==3 and s.guards.values().count(i)==3,"Three HQ guards")
		check(w.fronts.territory(s.entrance(i,f.id))==i,"Factory entrance inside home block")
	for count in [5,9,15,30,50,100,200,500]:
		var remaining = count-1-w.org.openings(3,count)-w.org.openings(2,count)
		check(w.org.openings(1,count)==roundi(remaining/3.0),"Soldier allocation at "+str(count))
	var home = s.homes[0]
	check(w.fronts.territory(city.player.position)==home,"Player spawns on home sidewalk")
	var ui = city.manpower
	ui.open()
	ui.click(ui.layout()*ui.factory_position(home),false)
	check(ui.selected==home and ui.property_id==s.factories[home].id,"Factory icon opens its own footprint")
	city._physics_process(30)
	check(s.elapsed==0,"Map pauses production")
	ui.close()
	s.next_orders = 10
	city.player.position = s.entrance(home,s.factories[home].id)
	press_e()
	check(s.wallet.goods==10 and s.factories[home].stock==14,"Factory pickup by key")
	var buyer = city.life.pop.civilians[home].filter(func(n):return s.interested(n))[0]
	city.player.position = buyer.body.position
	press_e()
	check(w.respect==0,"No credit at sale")
	check(s.wallet.goods==9 and s.wallet.cash==1000 and s.wallet.earned==0 and not s.interested(buyer),"Walk-up sale, no premature wage or immediate repeat")
	w.save_state()
	city.free()
	await launch(false)
	check(w.restored and w.ground and s.wallet.cash==1000 and s.wallet.goods==9 and s.customers.size()==1 and s.factories[home].stock==14,"Goods, cash, factories and first customer restored")
	var soldier = s.supervisor(0,1,null,home)
	check(s.assignments[0][s.PLAYER]==soldier.title,"Assigned Soldier available after load")
	var choose_return = InputEventKey.new()
	choose_return.pressed = true
	choose_return.keycode = KEY_Q
	city._input(choose_return)
	city.player.position = soldier.body.position
	s.next_orders = 10
	press_e()
	check(w.respect==0.5 and soldier.reputation==0,"First handoff credits sender only")
	check(s.wallet.cash==0 and s.wallet.earned==120 and s.funds(soldier).batches[1]==1000,"12 percent on delivery")
	var lt = w.org.members(0)[2]
	var captain = w.org.members(0)[1]
	var door = s.entrance(home,w.projects.sites[home].building)
	for person in [soldier,lt,captain]:
		person.body.position = door
	s.work()
	check(s.funds(soldier).batches[1]==1000,"NPC Soldier waits for further drops")
	s.elapsed += s.COLLECTION_IDLE
	for k in 3:
		s.work()
	check(s.funds(soldier).earned==100 and s.funds(lt).earned==80 and s.funds(captain).earned==70,"NPC delivery shares")
	var total = s.q.held_cash()+s.wallet.wealth+s.reserves.get(0,0)+s.treasury[0]-100000
	for bag in s.accounts.values():
		total += bag.wealth
	check(soldier.reputation==0.5 and lt.reputation==0.5 and captain.reputation==0.5,"Each link earns half a point")
	check(total==1000,"First sale balances to the cent")
	var next = city.CITY.blocks[home].adj[0]
	var pop = w.life.pop
	pop.enroll()
	check(w.org.members(0).size()==8 and pop.quotas[next]==0,"Single-block ceiling and neutral recruitment")
	city.player.position = city.life.paths[next].sample_baked(20)
	w.fronts.tick(0.01)
	var balance = s.treasury[0]
	ui = city.manpower
	ui.open()
	ui.select(next)
	var click = ui.layout()*ui.ASSAULT.get_center()
	for rank in 4:
		w.org.player_rank = rank
		ui.click(click,false)
	check(w.fronts.battles.is_empty() and s.treasury[0]==balance,"Entry and lower ranks cannot target")
	w.org.player_rank = 4
	check(not w.fronts.eligible(0),"AI cannot order for a player Boss")
	s.treasury[0] = 49999
	ui.click(click,false)
	check(w.fronts.battles.is_empty() and s.treasury[0]==49999,"Cannot overdraw HQ")
	s.treasury[0] = balance
	city.player.position = door
	ui.click(click,false)
	ui.click(click,false)
	ui.close()
	check(s.treasury[0]==balance-50000 and s.wallet.earned==120 and s.ledger.discrepancy(s)==0,"One HQ fee for remote order")
	check(w.fronts.battles.has(next) and city.gang(next)==s.NEUTRAL,"Claim requires a hold")
	var battle = w.fronts.battles[next]
	w.fronts.reinforce(battle)
	check(not battle.units.is_empty() and battle.units.all(func(n):return n.rank in [0,1] and not s.guards.has(n.title)),"Only unguarded low ranks mobilize")
	check(s.treasury[0]==balance-50000,"No reinforcement fee")
	city.player.position = city.life.paths[next].sample_baked(20)
	w.fronts.update_front(battle,city.hold_seconds)
	check(w.respect==5.5,"One handoff and one neutral capture")
	check(city.gang(next)==0 and pop.quotas[next]>0,"Neutral claim unlocks growth")
	for k in 10:
		s.elapsed += 6
		pop.enroll()
	check(w.org.members(0).size()>8,"Recruits after expansion")
	w.save_state()
	city.free()
	await launch(false)
	check(w.restored and city.gang(next)==0 and s.wallet.earned==120 and w.org.members(0).size()>8,"Expansion and personal earnings restored")
	check(w.respect==5.5,"Reputation survives reload")
	var target = city.CITY.blocks[home].adj.filter(func(i):return city.gang(i)==s.NEUTRAL)[0]
	var force = w.org.members(0).filter(func(n):return w.fronts.standing(n) and n.role=="patrol")
	var here = force[0]
	var away = force[1]
	var scores = [here.reputation,away.reputation]
	city.player.position = door
	here.body.position = city.life.paths[target].sample_baked(20)
	away.body.position = door
	var remote = {"block":target,"attack":0,"owner":s.NEUTRAL,"units":[here,away],"entered":true,"involved":true}
	w.fronts.resolve(remote,true)
	check(w.respect==5.5 and here.reputation==scores[0]+5 and away.reputation==scores[1],"Only present winners score even if the Boss fought earlier")
	city.free()
	DirAccess.remove_absolute(PATH)
	quit(1 if failed else 0)
