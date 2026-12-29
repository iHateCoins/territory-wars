extends RefCounted

# The neutral owner is a map color, never a faction or a recruiting team.
const NEUTRAL = 7
const OPENING = 9
const CAPACITY = 10
const PRICE = 1000 # cents
const STARTING_CASH = 100000
var war
var city
var homes = []
var factories = {}
var treasury = {}
var wallet = {"goods":0,"cash":0,"earned":0}
var customers = {}
var accounts = {}
var elapsed = 0.0
var markers = {}
var player_home = -1

# Prefer two separate buildings with room left for residents.
# Original ownership is used only to spread seeds across the map.
static func address(geo,i):
	var ids = geo.by_block[i].duplicate()
	if ids.size()<2:
		return []
	ids.sort_custom(func(a,b):return geo.buildings[a].capacity<geo.buildings[b].capacity)
	var first = ids[0]
	var second = ids[1]
	return [first,second] if geo.buildings[first].floor_area<geo.buildings[second].floor_area else [second,first]

static func starts(geo):
	var chosen = []
	for g in 3:
		var best = -1
		var high = -INF
		for i in geo.blocks.size():
			if i in chosen or geo.owners[i]!=g:
				continue
			var pair = address(geo,i)
			if pair.is_empty():
				continue
			var left = geo.residents[i]-geo.buildings[pair[0]].capacity-geo.buildings[pair[1]].capacity
			var separation = geo.size.length()
			var center = Vector2(geo.source.data.blocks[i].c[0],geo.source.data.blocks[i].c[1])
			for j in chosen:
				var c = geo.source.data.blocks[j].c
				separation = minf(separation,center.distance_to(Vector2(c[0],c[1])))
			var score = mini(left,80)+separation*0.12+geo.source.data.blocks[i].adj.size()*4
			if score>high:
				best = i
				high = score
		if best<0:
			return []
		chosen.append(best)
	return chosen

func setup(controller):
	war = controller
	city = war.city
	homes = starts(city.geo)
	city.GANGS.append("Neutral")
	city.owners.fill(NEUTRAL)
	for g in 3:
		city.owners[homes[g]] = g
	player_home = homes[0]
	city.geo.start_block = player_home
	war.fronts.plan_in = 90.0

func entrance(i,id):
	var point = city.occlusion.bounds[id].get_center()
	return city.life.paths[i].get_closest_point(city.v(point))

func open_site(i):
	var team = city.gang(i)
	var pair = address(city.geo,i)
	var id = pair[1]
	if team==war.org.team:
		player_home = i
	treasury[team] = STARTING_CASH
	factories[i] = {"id":id,"stock":24,"progress":0.0,"team":team}
	city.geo.convert(pair[0],"HQ")
	city.geo.convert(id,"Factory")
	war.life.pop.totals[i] = mini(city.geo.housing(i),city.geo.street_count(i))
	mark(i)

func mark(i):
	var id = factories[i].id
	var pin = Label3D.new()
	pin.text = "FACTORY   #%d" % (i+1)
	pin.modulate = Color("9de4ff")
	pin.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pin.font_size = 35
	pin.outline_size = 14
	pin.pixel_size = 0.038
	pin.position = entrance(i,id)+Vector3.UP*3
	pin.no_depth_test = true
	city.add_child(pin)
	markers[i] = pin

func lost(i):
	if not factories.has(i):
		return
	city.geo.convert(factories[i].id,"")
	factories.erase(i)
	markers[i].queue_free()
	markers.erase(i)

func seed():
	var count = [0,0,0]
	for n in war.roster:
		var team = city.gang(n.block)
		if team==NEUTRAL or count[team]>=OPENING-int(team==0):
			n.role = "vacant"
			n.body.hide()
			continue
		count[team] += 1
		n.anchor = false
		n.offset = n.path.get_baked_length()*count[team]/10.0
		n.body.position = n.path.sample_baked(n.offset)
	# Small blocks may have fewer physical patrol slots than founding members.
	for g in 3:
		var i = homes[g]
		var path = city.life.paths[i]
		for n in war.roster:
			if count[g]>=OPENING-int(g==0):
				break
			if n.role!="vacant":
				continue
			count[g] += 1
			n.team = g
			n.home_id = i
			n.block = i
			n.path = path
			n.offset = path.get_baked_length()*count[g]/10.0
			n.body.position = path.sample_baked(n.offset)
			n.role = "patrol"
			n.body.show()
			n.anchor = false
			war.org.recolor(n)
	war.life.pop.update_capacity()
	city.player.position = entrance(player_home,war.projects.sites[player_home].building)
	city.district = player_home

func guard_target(team):
	var workers = int(war.org.team==team and war.org.player_rank<2)
	for n in war.roster:
		if n.team==team and n.rank<2 and n.role not in ["vacant","training","retired","dead"]:
			workers += 1
	return clampi(workers-3,0,8)

func pack():
	return {"reserves":reserves,"factories":factories,"treasury":treasury,"wallet":wallet,"customers":customers,"accounts":accounts,"elapsed":elapsed,"home":player_home}

func restore(data):
	for marker in markers.values():
		marker.queue_free()
	markers.clear()
	factories.clear()
	treasury.clear()
	for key in data.factories:
		var f = data.factories[key]
		f.id = int(f.id)
		f.team = int(f.team)
		f.stock = int(f.stock)
		factories[int(key)] = f
		mark(int(key))
	for key in data.reserves:
		reserves[int(key)] = int(data.reserves[key])
	for key in data.treasury:
		treasury[int(key)] = int(data.treasury[key])
	wallet = data.wallet
	customers = data.customers
	accounts = data.accounts
	elapsed = data.elapsed
	player_home = int(data.home)

# Money is stored in cents. A batch retains its gross basis until the
# Captain reaches HQ. The early campaign has no satellite payroll yet.
var reserves = {}
var guards = {}
var runners = {}
var next_review = 0.0
var next_orders = 0.0
var request = false
var returning = false
var hint = ""
var destination = Vector3.ZERO
var show_goal = false

func funds(n):
	if not accounts.has(n.title):
		accounts[n.title] = {"goods":0,"cash":0,"earned":0,"batches":[0,0,0,0]}
	return accounts[n.title]

func staff():
	guards.clear()
	runners.clear()
	for i in war.deployment.bases:
		if war.deployment.bases[i]!="HQ":
			continue
		var g = city.gang(i)
		var candidates = []
		var need = [2-int(g==war.org.team and war.org.player_rank==0),1]
		for n in war.roster:
			if n.team!=g or n.block!=i or n.rank>1 or n.role not in ["patrol","defend"] or not n.body.visible:
				continue
			candidates.append(n)
		# Keep collectors and distributors with outstanding deliveries working.
		candidates.sort_custom(func(a,b):return workload(a)>workload(b))
		var target = mini(guard_target(g),candidates.size())
		# Hold the collection post first. A distributor already deployed
		# to another block must not silently pull a guard off duty.
		for rank in [1,0]:
			for n in candidates.duplicate():
				if n.rank!=rank or need[rank]<=0:
					continue
				if rank==0 and candidates.size()<=target:
					break
				runners[n.title] = true
				need[rank] -= 1
				candidates.erase(n)
		candidates.sort_custom(func(a,b):return a.rank>b.rank)
		for n in candidates.slice(0,target):
			guards[n.title] = i
			funds(n)

func workload(n):
	var bag = accounts.get(n.title)
	if not bag:
		return 0
	return bag.goods+bag.cash+bag.batches[1]+bag.batches[2]+bag.batches[3]

func protected_post(n):
	return (n.rank>=2 and war.deployment.bases.get(n.block)=="HQ") or guards.has(n.title) or (runners.has(n.title) and (n.rank==1 or workload(n)>0))

func ready(n):
	return n.role=="patrol" and war.fronts.standing(n) and not war.fronts.battles.has(n.block)

func interested(person):
	return person.body.visible and person.down<=0 and person.title.hash()%5!=0 and customers.get(person.title,0)<=elapsed

func customer(i,p,limit):
	var best = null
	for person in war.life.pop.civilians[i]:
		if not interested(person):
			continue
		var dist = person.body.position.distance_to(p)
		if dist<limit and war.fronts.inside(person.body.position,i) and war.clear_line(p,person.body.position):
			best = person
			limit = dist
	return best

func collect(f,bag):
	var count = mini(f.stock,CAPACITY-bag.goods)
	bag.goods += count
	f.stock -= count
	war.dirty = true
	return count

func sell(person,bag):
	bag.goods -= 1
	bag.cash += PRICE
	customers[person.title] = elapsed+45
	war.dirty = true

func deliver(bag,soldier):
	var pay = roundi(bag.cash*0.12)
	funds(soldier).batches[1] += bag.cash
	bag.earned += pay
	bag.cash = 0
	war.dirty = true
	return pay

func nearest_member(team,rank,p,limit):
	var best = null
	for n in war.roster:
		if n.team!=team or n.rank!=rank or not ready(n) or guards.has(n.title) or not factories.has(n.block):
			continue
		var dist = p.distance_to(n.body.position)
		if dist<limit and (dist>5 or war.clear_line(p,n.body.position)):
			limit = dist
			best = n
	return best

func marker(point,label):
	destination = point
	show_goal = true
	var offset = point-city.player.position
	var heading = ("N" if offset.z<0 else "S") if absf(offset.z)>absf(offset.x) else ("W" if offset.x<0 else "E")
	hint = "%s   ·   %d m %s" % [label,roundi(offset.length()),heading]

func interact():
	show_goal = false
	hint = ""
	if war.life.riding!=null or city.impact.stunned>0:
		return
	var p = city.player.position
	var g = war.org.team
	var i = war.fronts.territory(p)
	var soldier = nearest_member(g,1,p,INF) if wallet.cash>0 else null
	if soldier!=null and soldier.body.position.distance_to(p)<5:
		hint = "[B]  Hand off $%.2f   ·   earn $%.2f" % [wallet.cash/100.0,wallet.cash*0.0012]
		if request:
			returning = false
			var paid = deliver(wallet,soldier)
			war.life.say("Cash delivered   •   You earned $%.2f" % (paid/100.0))
		return
	if wallet.cash>0 and returning and soldier!=null:
		marker(soldier.body.position,"Soldier")
		return
	if wallet.goods>0 and i>=0 and city.gang(i)==g:
		var buyer = customer(i,p,4.5)
		if buyer!=null:
			hint = "[B]  Sell one unit   ·   $10"
			if request:
				sell(buyer,wallet)
				war.life.say("Sold 1 unit   •   $10 to deliver")
			return
	if wallet.cash>0 and (wallet.goods==0 or soldier==null):
		if soldier!=null:
			marker(soldier.body.position,"Soldier")
		else:
			hint = "Waiting for an available Soldier"
		return
	if wallet.goods>0:
		if i>=0 and city.gang(i)==g:
			var person = customer(i,p,INF)
			if person!=null:
				marker(person.body.position,"Customer")
				return
		hint = "Find customers on friendly blocks"
		return
	for block in factories:
		var f = factories[block]
		if f.team!=g:
			continue
		var door = entrance(block,f.id)
		if p.distance_to(door)<5:
			hint = "[B]  Collect goods   ·   %d in stock" % f.stock if f.stock>0 else "Factory restocking"
			if request and f.stock>0:
				war.life.say("Collected %d goods" % collect(f,wallet))
		else:
			marker(door,"Factory #%d" % (block+1))
		return
	hint = "No active factory"

func settle(g,i,gross):
	var recipients = []
	for name in guards:
		if guards[name]==i:
			recipients.append(name)
	var share = floori(gross*0.1/maxi(1,recipients.size()))
	for name in recipients:
		accounts[name].earned += share
	var welfare = roundi(gross*0.15)
	reserves[g] = reserves.get(g,0)+welfare
	# 37% paid to carriers, unused clubhouse guard money goes to HQ.
	treasury[g] += roundi(gross*0.63)-welfare-share*recipients.size()

# Route along the actual sidewalk, so handoffs do not cut across buildings.
func walk(n,dt):
	if not n.has("errand") or not ready(n) or n.has("sidestep") or n.down>0:
		return false
	var path = n.path
	var here = n.body.position
	var length = path.get_baked_length()
	var offset = path.get_closest_offset(here)
	var goal = path.get_closest_offset(n.errand)
	var delta = wrapf(goal-offset,-length*0.5,length*0.5)
	var step = clampf(delta,-4*dt,4*dt)
	n.offset = fposmod(offset+step,length)
	var point = path.sample_baked(n.offset)
	if point.distance_to(here)>0.02:
		var dir = point-here
		n.body.rotation.y = atan2(-dir.x,-dir.z)
		n.body.position = here.move_toward(point,4*dt)
	return true

func work():
	# Patrols share physical street locations with the player. Every
	# handoff requires proximity, even if the courier changed rank.
	for n in war.roster:
		n.erase("errand")
		if not ready(n) or guards.has(n.title):
			continue
		var i = n.block
		if not factories.has(i) or city.gang(i)!=n.team:
			continue
		var p = n.body.position
		var bag = funds(n)
		var f = factories[i]
		if n.rank==0 and runners.has(n.title) and war.fronts.inside(p,i):
			var door = entrance(i,f.id)
			if bag.goods==0 and bag.cash==0:
				if p.distance_to(door)<5:
					collect(f,bag)
				else:
					n.errand = door
			if bag.goods>0 and bag.cash<3*PRICE:
				var buyer = customer(i,p,INF)
				if buyer!=null:
					if p.distance_to(buyer.body.position)<=4.5:
						sell(buyer,bag)
					else:
						n.errand = buyer.body.position
		if bag.cash>0 and (bag.goods==0 or bag.cash>=3*PRICE or not n.has("errand")):
			var collector = nearest_member(n.team,1,p,INF)
			if collector!=null and collector!=n:
				if collector.body.position.distance_to(p)<=5:
					deliver(bag,collector)
				else:
					n.errand = collector.body.position
		for rank in [3,2,1]:
			var gross = bag.batches[rank]
			if gross<=0:
				continue
			if rank==3:
				var hq = entrance(i,war.projects.sites[i].building)
				if p.distance_to(hq)>5:
					n.errand = hq
					continue
				settle(n.team,i,gross)
			else:
				var receiver = nearest_member(n.team,rank+1,p,INF)
				if receiver==null or receiver==n:
					continue
				if receiver.body.position.distance_to(p)>5:
					n.errand = receiver.body.position
					continue
				funds(receiver).batches[rank+1] += gross
			bag.earned += roundi(gross*[0,0.10,0.08,0.07][rank])
			bag.batches[rank] = 0
			war.dirty = true

func tick(dt):
	elapsed += dt
	for i in factories:
		var f = factories[i]
		if f.stock<100 and not war.fronts.battles.has(i):
			var rate = clampf(city.geo.buildings[f.id].floor_area/600.0,0.2,2.0)
			f.progress += dt*rate*war.influence.coverage(f.team)[i].percent/100.0
			var made = floori(f.progress)
			f.stock = mini(100,f.stock+made)
			f.progress -= made
	if elapsed>=next_orders:
		next_orders = elapsed+0.5
		staff()
		work()
	if request or elapsed>=next_review:
		next_review = elapsed+0.15
		interact()
		request = false

func draw():
	var gold = Color("ffcd56")
	var mint = Color("54e2ba")
	war.plate(Vector2(16,84),226,77,mint)
	war.caption(Vector2(28,105),"YOU   $%.2f      HQ   $%.2f" % [wallet.earned/100.0,treasury.get(war.org.team,0)/100.0],mint,13)
	war.caption(Vector2(28,127),"Goods   %d / 10     Carrying   $%.2f" % [wallet.goods,wallet.cash/100.0],Color.WHITE,13)
	war.caption(Vector2(28,149),"Pending  $%.2f" % (wallet.cash*0.0012)+("    V  Sell" if returning else "    V  Return" if wallet.cash else ""),gold,13)
	if hint!="":
		var p = Vector2((war.size.x-328)/2,war.size.y-134)
		war.plate(p,328,32,gold)
		war.caption(p+Vector2(14,22),hint,Color.WHITE,15,310)
	if show_goal and not city.camera.is_position_behind(destination):
		var pos = city.camera.unproject_position(destination)
		pos = pos.clamp(Vector2(20,24),war.size-Vector2(20,52))
		war.draw_arc(pos,10,0,TAU,24,gold,2,true)
