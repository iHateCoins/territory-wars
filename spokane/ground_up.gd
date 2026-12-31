extends RefCounted

# The neutral owner is a map color, never a faction or a recruiting team.
const NEUTRAL = 7
const OPENING = 9
const Gear = preload("inventory.gd")
const DROP_LIMIT = 10
const COLLECTION_IDLE = 20.0
const PRICE = 1000 # cents
const STARTING_CASH = 100000
var q
var war
var city
var homes = []
var factories = {}
var treasury = {}
const Payroll = preload("payroll.gd")
var ledger = Payroll.new()
var wallet = Payroll.purse()
var override_rank = false
var blocks = {}
var routes = {}
var workers_by_rank = {}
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
	ledger.seed += STARTING_CASH
	ledger.book(team)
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
	if ledger.clubs.has(i):
		ledger.losses += roundi(ledger.clubs[i]*0.62)
		ledger.clubs.erase(i)
	if not factories.has(i):
		return
	city.geo.convert(factories[i].id,"")
	factories.erase(i)
	markers[i].queue_free()
	markers.erase(i)
	war.projects.sync_population(i)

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

func issue_initial():
	for n in war.roster:
		if war.org.active(n) and n.rank>=1:
			var b = funds(n)
			b.kit.pistol = 1
			b.kit.loaded = Gear.MAG
	for b in accounts.values()+[wallet]:
		if not b.has("kit"):
			b.kit = Gear.empty()

func can_fight(n):
	return accounts.has(n.title) and Gear.armed(accounts[n.title])

func weapons():
	Gear.finish(wallet,elapsed)
	city.model.armed = wallet.kit.pistol>0
	for n in war.roster:
		var b = accounts.get(n.title)
		n.body.armed = b!=null and b.kit.pistol>0
		if b!=null:
			Gear.finish(b,elapsed)
			if n.body.armed and b.kit.loaded==0:
				Gear.reload_weapon(b,elapsed)

func guard_target(team):
	var workers = int(war.org.team==team and war.org.player_rank<2)
	for n in war.roster:
		if n.team==team and n.rank<2 and n.role not in ["vacant","training","retired","dead"]:
			workers += 1
	return clampi(workers-3,0,8)

func pack():
	return {"assignments":assignments,"supply":q.pack(),"ledger":ledger.pack(),"blocks":blocks,"reserves":reserves,"factories":factories,"treasury":treasury,"wallet":wallet,"customers":customers,"accounts":accounts,"elapsed":elapsed,"home":player_home}

func restore(data):
	for marker in markers.values():
		marker.queue_free()
	markers.clear()
	factories.clear()
	treasury.clear()
	reserves.clear()
	ledger.restore(data.ledger)
	assignments.clear()
	for slot in data.get("assignments",{}):
		assignments[int(slot)] = data.assignments[slot]
	for i in city.blocks.size():
		war.life.pop.totals[i] = mini(city.geo.street_count(i),city.geo.housing(i))
	for k in data.blocks:
		blocks[int(k)] = data.blocks[k]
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
	for b in accounts.values()+[wallet]:
		if not b.has("kit"):
			b.kit = Gear.empty()
	elapsed = data.elapsed
	player_home = int(data.home)
	if data.has("supply"):
		q.restore(data.supply)

# Money is stored in cents. A batch retains its gross basis until the
# Captain reaches HQ. Clubhouse receipts travel separately.
var reserves = {}
var guards = {}
var runners = {}
var next_review = 0.0
var next_orders = 0.0
var request = false
var returning = false
var officer_duty = true
var hint = ""
var destination = Vector3.ZERO
var show_goal = false

func funds(n):
	if not accounts.has(n.title):
		accounts[n.title] = Payroll.purse()
	return accounts[n.title]

func staff():
	guards.clear()
	runners.clear()
	for i in war.deployment.bases:
		if war.deployment.bases[i] not in ["HQ","Clubhouse"]:
			continue
		var g = city.gang(i)
		var candidates = []
		var need = [2-int(g==war.org.team and war.org.player_rank==0),1]
		for n in war.roster:
			if n.team!=g or n.block!=i or n.rank>1 or n.role not in ["patrol","defend"] or not n.body.visible:
				continue
			if workload(n)>0:
				runners[n.title] = true
				need[n.rank] -= 1
				continue
			candidates.append(n)
		# Keep collectors and distributors with outstanding deliveries working.
		candidates.sort_custom(func(a,b):return workload(a)>workload(b))
		var target = mini(guard_target(g) if war.deployment.bases[i]=="HQ" else 6,candidates.size())
		if war.deployment.bases[i]=="Clubhouse":
			need = [0,0]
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

	workers_by_rank.clear()
	for n in war.roster:
		if n.rank in [1,2,3] and ready(n) and not guards.has(n.title):
			var key = n.team*10+n.rank
			if not workers_by_rank.has(key):
				workers_by_rank[key] = []
			workers_by_rank[key].append(n)

	# Cover the player's post while they are away. Keep a real courier on
	# the street even when the player holds the only Captain slot.
	var rank = war.org.player_rank
	var team = war.org.team
	var slot = team*10+rank
	if rank in [1,2,3] and not workers_by_rank.has(slot):
		for n in war.roster:
			if n.team==team and n.rank==(4 if rank==3 else rank-1) and ready(n) and not guards.has(n.title):
				workers_by_rank[slot] = [n]
				break
	assign_posts()

# Names are stable across roster updates. Distance never changes a pairing.
const PLAYER = "@player"
const RECEIVE_TIMEOUT = 12.0
var assignments = {}
var incoming = {}
var player_wait = {}
var relief_until = {}
var posts = {}

static func distribute(senders,receivers,previous):
	var result = {}
	if receivers.is_empty():
		return result
	var free = {}
	for i in receivers.size():
		free[receivers[i]] = int(senders.size()/receivers.size())+int(i<senders.size()%receivers.size())
	# Retain existing pairs first, then fill the remaining slots evenly.
	for name_key in senders:
		var old = previous.get(name_key,"")
		if free.get(old,0)>0:
			result[name_key] = old
			free[old] -= 1
	var cursor = 0
	for name_key in senders:
		if result.has(name_key):
			continue
		while free[receivers[cursor]]==0:
			cursor = (cursor+1)%receivers.size()
		result[name_key] = receivers[cursor]
		free[receivers[cursor]] -= 1
		cursor = (cursor+1)%receivers.size()
	return result

func assign_posts():
	var groups = {}
	for n in war.roster:
		if n.rank>3 or not ready(n) or guards.has(n.title) or city.gang(n.block)!=n.team:
			continue
		if n.rank==0 and war.deployment.bases.has(n.block) and not runners.has(n.title):
			continue
		var slot = n.team*10+n.rank
		if not groups.has(slot):
			groups[slot] = []
		groups[slot].append(n.title)
	var player_slot = war.org.team*10+war.org.player_rank
	if war.org.player_rank<=3 and (war.org.player_rank==0 or officer_duty):
		if not groups.has(player_slot):
			groups[player_slot] = []
		groups[player_slot].push_front(PLAYER)
	var updated = {}
	posts.clear()
	for slot in groups:
		if slot%10==3:
			continue
		var links = distribute(groups[slot],groups.get(slot+1,[]),assignments.get(slot,{}))
		updated[slot] = links
		for name_key in links.values():
			posts[name_key] = true
	assignments = updated

func reporting_line(g,rank,name_key):
	var slot = g*10+rank
	var lead = assignments.get(slot,{}).get(name_key,"")
	var line = ""
	if lead!="":
		line = "Reports to    "+("You" if lead==PLAYER else lead)+"\n"
	var reports = []
	for sender in assignments.get(slot-1,{}):
		if assignments[slot-1][sender]==name_key:
			reports.append("You" if sender==PLAYER else sender)
	if not reports.is_empty():
		line += "Receives from    "+", ".join(reports)+"\n"
	return line

func collecting_load(b):
	return drops(b)>0 and drops(b)<DROP_LIMIT and elapsed-b.get("last_drop",-COLLECTION_IDLE)<COLLECTION_IDLE

# The ledger tracks gross sales. Transfer whole gross dollars so every
# percentage in the chain still settles to exact cents.
const LT_CENTS_PER_DOLLAR = 78
const LT_MAX_CASH = 100000

func lieutenant_limit():
	return clampi(roundi(war.respect*500),LT_CENTS_PER_DOLLAR*10,LT_MAX_CASH)

func lieutenant_room():
	var dollars = floori(lieutenant_limit()/float(LT_CENTS_PER_DOLLAR))
	return maxi(0,dollars*100-int(wallet.batches[2]))

func can_toggle_delivery():
	if war.org.player_rank==1:
		return drops(wallet)>0 and drops(wallet)<DROP_LIMIT
	return war.org.player_rank==2 and wallet.batches[2]>0 and lieutenant_room()>0

func accepts(g,rank,b,source):
	if rank==2 and is_same(b,wallet):
		if b.cash>0 or b.goods>0 or b.regional>0 or b.batches[1]+b.batches[3]>0:
			return false
		if lieutenant_room()==0 or b.get("turn_in",false):
			return false
		return b.batches[2]==0 or region(g,b.origin)==region(g,source)
	if b.cash>0 or b.goods>0 or b.regional>0 or b.batches[2]+b.batches[3]>0:
		return false
	if b.batches[1]==0:
		return true
	if rank!=1 or drops(b)>=DROP_LIMIT or region(g,b.origin)!=region(g,source):
		return false
	return not b.get("turn_in",false) if is_same(b,wallet) else collecting_load(b)

func player_available(g,rank,source):
	if g!=war.org.team or rank!=war.org.player_rank or not officer_duty or war.life.riding!=null or city.impact.stunned>0 or war.hp<=0:
		return false
	var here = war.fronts.territory(city.player.position)
	return here>=0 and city.gang(here)==g and not war.fronts.battles.has(here) and accepts(g,rank,wallet,source)

# An empty post can be covered temporarily without changing the reporting line.
func supervisor(g,rank,actor,source,point=null):
	var name_key = PLAYER if actor==null else actor.title
	var preferred = assignments.get(g*10+rank-1,{}).get(name_key,"")
	if preferred==PLAYER and elapsed>=relief_until.get(name_key,0) and player_available(g,rank,source):
		if elapsed-player_wait.get(name_key,elapsed)<RECEIVE_TIMEOUT:
			return PLAYER
		relief_until[name_key] = elapsed+30
		player_wait.erase(name_key)
	var backup = null
	var best_score = -1
	for n in workers_by_rank.get(g*10+rank,[]):
		if n==actor or n.team!=g or guards.has(n.title) or not ready(n) or city.gang(n.block)!=g:
			continue
		var bag = funds(n)
		if not accepts(g,rank,bag,source):
			# A passing officer can add compatible receipts face to face.
			# Never send someone after a moving officer on an outbound run.
			if rank==1 or bag.batches[rank]<=0 or point==null or not close_to(point,n.body.position):
				continue
			if rank==2 and region(g,bag.get("origin",n.block))!=region(g,source):
				continue
		if n.title==preferred:
			return n
		var score = (name_key+"|"+n.title).hash()
		if score>best_score:
			best_score = score
			backup = n
	return backup

func approach_player(actor,p,rank):
	incoming[actor.title] = rank
	if close_to(p,city.player.position):
		if not player_wait.has(actor.title):
			player_wait[actor.title] = elapsed
		actor.wait = maxf(actor.wait,0.6)
	else:
		actor.errand = city.player.position


func workload(n):
	var bag = accounts.get(n.title)
	if not bag:
		return 0
	return bag.regional+bag.goods+bag.cash+bag.batches[1]+bag.batches[2]+bag.batches[3]

func protected_post(n):
	return workload(n)>0 or (n.rank>=2 and war.deployment.bases.get(n.block)=="HQ") or guards.has(n.title) or (runners.has(n.title) and (n.rank==1 or workload(n)>0))

func ready(n):
	return n.role=="patrol" and war.fronts.standing(n) and not war.fronts.battles.has(n.block)

func interested(person):
	return person.body.visible and person.down<=0 and person.title.hash()%5!=0 and customers.get(person.title,0)<=elapsed

# A call belongs to one seller and one civilian identity. Street slots can
# be reused, so keep the name that was present when the call started.
const CALL_IDLE = 12.0
const CALL_LIMIT = 45.0
var calls = {}
var reserved = {}
var skipped = {}
var buyer_ready = false
var showing_buyer = false

func release_call(seller,expired=false):
	if not calls.has(seller):
		return
	var order = calls[seller]
	reserved.erase(order.name_key)
	calls.erase(seller)
	if expired:
		skipped[seller] = {"buyer":order.name_key,"until":elapsed+CALL_IDLE}

func eligible_buyer(person,g):
	return interested(person) and city.gang(person.block)==g and not war.fronts.battles.has(person.block) and war.fronts.inside(person.body.position,person.block)

func customer(seller,g,blocks_to_try,p):
	if calls.has(seller):
		var order = calls[seller]
		var person = order.person
		if person.title!=order.name_key or person.block not in blocks_to_try or not eligible_buyer(person,g):
			release_call(seller)
		elif elapsed>=order.deadline or elapsed>=order.idle:
			release_call(seller,true)
		else:
			var distance = p.distance_to(person.body.position)
			if distance<order.best-1.0:
				order.best = distance
				order.idle = elapsed+CALL_IDLE
			return person
	var best = null
	var distance = INF
	var avoid = skipped.get(seller,{})
	for i in blocks_to_try:
		for person in war.life.pop.civilians[i]:
			if reserved.has(person.title) or (avoid.get("buyer")==person.title and elapsed<avoid.until):
				continue
			var d = person.body.position.distance_to(p)
			if d>=distance or not eligible_buyer(person,g):
				continue
			if d<=5 and not war.clear_line(p,person.body.position):
				continue
			best = person
			distance = d
		if best!=null:
			break
	if best!=null:
		reserved[best.title] = seller
		calls[seller] = {"person":best,"name_key":best.title,"best":distance,"idle":elapsed+CALL_IDLE,"deadline":elapsed+CALL_LIMIT}
	return best

func collect(f,bag):
	var count = mini(f.stock,Gear.capacity(bag)-bag.goods)
	bag.goods += count
	f.stock -= count
	war.dirty = true
	return count

func district(i):
	if not blocks.has(i):
		blocks[i] = {"gross":0,"buyers":{}}
	return blocks[i]

func sell(person,bag,seller):
	if bag.goods<=0 or reserved.get(person.title)!=seller or not interested(person):
		return false
	release_call(seller)
	var row = ledger.book(city.gang(person.block))
	row.gross += PRICE
	row.sales += PRICE
	row.sold += 1
	var area = district(person.block)
	area.gross += PRICE
	area.buyers[person.title] = true
	bag.goods -= 1
	if bag.cash==0:
		bag.origin = person.block
	bag.cash += PRICE
	customers[person.title] = elapsed+45
	war.dirty = true
	return true

func drops(b):
	return int(b.get("drops",1)) if b.batches[1]>0 else 0

# Pay the sender once, using the same gross receipts as the commission.
func pay_delivery(bag,sender,gross,rank):
	var pay = roundi(gross*[0.12,0.10,0.08,0.07][rank])
	Payroll.pay(bag,pay,rank)
	war.org.award(sender,gross/1000.0*war.org.REP_PER_TEN)
	return pay

func take_drop(bag,target,origin,sender):
	if bag.cash<=0 or drops(target)>=DROP_LIMIT:
		return 0
	target.drops = drops(target)+1
	target.last_drop = elapsed
	if target.batches[1]==0:
		target.origin = origin
	target.batches[1] += bag.cash
	var pay = pay_delivery(bag,sender,bag.cash,0)
	bag.cash = 0
	war.dirty = true
	return pay

func deliver(bag,soldier,sender):
	return take_drop(bag,funds(soldier),bag.get("origin",soldier.block),sender)

func nearest_member(team,rank,p,limit,exclude=null,source=-1):
	var best = null
	for n in workers_by_rank.get(team*10+rank,[]):
		if n==exclude or n.team!=team or not ready(n) or guards.has(n.title) or city.gang(n.block)!=team:
			continue
		if rank==1 and accounts.has(n.title) and drops(accounts[n.title])>=DROP_LIMIT:
			continue
		if source>=0 and rank<3 and accounts.has(n.title):
			var existing = accounts[n.title]
			if existing.batches[rank]>0 and region(team,existing.get("origin",n.block))!=region(team,source):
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

var local_action = false

func interact():
	buyer_ready = false
	interact_street()
	if not showing_buyer:
		release_call(PLAYER)

func interact_street():
	showing_buyer = false
	local_action = false
	show_goal = false
	hint = ""
	if war.life.riding!=null or city.impact.stunned>0:
		return
	var p = city.player.position
	var g = war.org.team
	if not q.caches.is_empty() and q.loot(p,null,true):
		local_action = true
		hint = "[E]  Loot supplies"
		if request:
			q.loot(p)
			war.life.say("Recovered supplies")
		return
	var i = war.fronts.territory(p)
	if wallet.cash==0 and wallet.goods==0 and officer_action(g,p):
		return
	var soldier = supervisor(g,1,null,wallet.get("origin",i)) if wallet.cash>0 else null
	var local_sales = i>=0 and city.gang(i)==g and not war.fronts.battles.has(i)
	var compatible = wallet.cash==0 or region(g,i)==region(g,wallet.origin)
	if wallet.goods>0 and local_sales and compatible and not (returning and wallet.cash>0):
		var buyer = customer(PLAYER,g,[i],p)
		if buyer!=null:
			showing_buyer = true
			var point = buyer.body.position
			buyer_ready = p.distance_to(point)<4.5 and war.clear_line(p,point)
			if buyer_ready:
				# Only the caller pauses, and only while their offer is valid.
				buyer.wait = maxf(buyer.wait,0.3)
				local_action = true
				hint = "[E]  Sell to "+buyer.title+"   ·   $10"
				if request and sell(buyer,wallet,PLAYER):
					showing_buyer = false
					buyer_ready = false
					war.life.say("Sold 1 unit   •   $10 to deliver")
					next_review = 0
			else:
				marker(point,"Buyer   "+buyer.title)
			return
	if wallet.cash>0:
		if soldier==null:
			hint = "Waiting for an available Soldier"
		elif close_to(p,soldier.body.position):
			local_action = true
			hint = "[E]  Hand off $%.2f   ·   earn $%.2f" % [wallet.cash/100.0,wallet.cash*0.0012]
			if request:
				returning = false
				var paid = deliver(wallet,soldier,null)
				war.life.say("Cash delivered   •   You earned $%.2f" % (paid/100.0))
		else:
			marker(soldier.body.position,soldier.title)
		return
	if wallet.goods>0:
		hint = "Waiting for a buyer on this block" if local_sales else "Find buyers on a safe friendly block"
		return
	var block = factory_for(g,p)
	if block>=0:
		var f = factories[block]
		var door = entrance(block,f.id)
		if p.distance_to(door)<5:
			local_action = f.stock>0
			hint = "[E]  Collect goods   ·   %d in stock" % f.stock if f.stock>0 else "Factory restocking"
			if request and f.stock>0:
				war.life.say("Collected %d goods" % collect(f,wallet))
		else:
			marker(door,"Factory #%d" % (block+1))
		return
	hint = "No active factory"

func rate(id):
	return clampf(city.geo.buildings[id].floor_area/600.0,0.2,2.0)

func storage(id):
	return clampi(roundi(city.geo.buildings[id].floor_area/5.0),40,400)

func region(g,i):
	if i<0 or city.gang(i)!=g:
		return -1
	var best = -1
	var distance = 99
	for source in war.influence.coverage(g)[i].sources:
		if source.steps<distance or (source.steps==distance and source.block<best):
			best = source.block
			distance = source.steps
	return best

func may_order(i,build=false):
	if override_rank or war.org.player_rank==4:
		return true
	var rank = war.org.player_rank
	var here = war.fronts.territory(city.player.position)
	if rank==3:
		var base = region(war.org.team,i)
		return base>=0 and base==region(war.org.team,here)
	if build or rank==0:
		return false
	return here==i or (rank==2 and here>=0 and i in city.CITY.blocks[here].adj)

func factory_for(g,p):
	var best = -1
	var score = INF
	for i in factories:
		var f = factories[i]
		if f.team!=g or war.fronts.battles.has(i):
			continue
		var d = p.distance_to(entrance(i,f.id))+(10000 if f.stock==0 else 0)
		if d<score:
			score = d
			best = i
	return best

func base_for(g,club=false,origin=Vector3.ZERO):
	var best = -1
	var distance = INF
	for i in war.deployment.bases:
		if city.gang(i)!=g or war.fronts.battles.has(i) or (not club and war.deployment.bases[i]!="HQ"):
			continue
		if club and ledger.clubs.get(i,0)<=0:
			continue
		var d = origin.distance_to(door(i))
		if d<distance:
			distance = d
			best = i
	return best

func door(i):
	return entrance(i,war.projects.sites[i].building)

func close_to(p,q):
	return p.distance_to(q)<=5 and war.clear_line(p,q)

# Both player and NPC carriers finish old obligations even after promotion.
func route_cash(g,b,p,origin,actor=null):
	var rank = 3 if b.regional+b.batches[3]>0 else 2 if b.batches[2]>0 else 1 if b.batches[1]>0 else 0
	if rank==0:
		return false
	var site = -1
	var label = ""
	var receiver = null
	var goal
	if rank==3:
		site = base_for(g)
		label = "HQ"
	elif rank==2:
		var base = region(g,int(b.get("origin",origin)))
		if war.deployment.bases.get(base)=="Clubhouse" and not war.fronts.battles.has(base):
			site = base
			label = "Clubhouse"
	if site>=0:
		goal = door(site)
	elif rank<3:
		receiver = supervisor(g,rank+1,actor,b.get("origin",origin),p)
		if typeof(receiver)==TYPE_STRING:
			approach_player(actor,p,rank+1)
			return true
		if receiver!=null and receiver!=actor:
			goal = receiver.body.position
			label = receiver.title
	if goal==null:
		if actor!=null:
			actor.wait = maxf(actor.wait,0.6)
		if actor==null:
			hint = "Waiting for a receiver"
		return true
	if not close_to(p,goal):
		if actor==null:
			marker(goal,label)
		else:
			actor.errand = goal
		return true
	if actor==null:
		local_action = true
		hint = "[E]  Deliver to "+label
		if not request:
			return true
	var gross = b.batches[rank]
	if rank==3:
		ledger.settle(self,g,site,gross,b.regional)
		gross += b.regional
		b.regional = 0
	elif site>=0:
		ledger.deposit(self,g,site,gross)
	else:
		var target = funds(receiver)
		if rank==1 and target.batches[2]==0:
			target.origin = b.get("origin",origin)
		target.batches[rank+1] += gross
	pay_delivery(b,actor,gross,rank)
	b.batches[rank] = 0
	if rank==1:
		Payroll.clear_drops(b)
	elif rank==2:
		b.erase("turn_in")
	war.dirty = true
	return true

func pickup_club(g,b,p,actor=null):
	var i = base_for(g,true,p)
	if i<0:
		return false
	if not close_to(p,door(i)):
		if actor==null:
			marker(door(i),"Collect at clubhouse")
		else:
			actor.errand = door(i)
	elif actor==null and not request:
		local_action = true
		hint = "[E]  Collect clubhouse receipts"
	else:
		if actor==null:
			local_action = true
		b.regional += ledger.clubs[i]
		ledger.clubs[i] = 0
		war.dirty = true
	return true

func officer_action(g,p):
	var rank = war.org.player_rank
	var origin = war.fronts.territory(p)
	var collecting = can_toggle_delivery() and not wallet.get("turn_in",false)
	if not collecting and route_cash(g,wallet,p,origin):
		return true
	if not officer_duty:
		return false
	if rank not in [1,2,3]:
		return false
	var expected = 0
	for n in war.roster:
		if incoming.get(n.title)!=rank or n.team!=g or not ready(n):
			continue
		var b = funds(n)
		var amount = b.cash if rank==1 else b.batches[rank-1]
		if amount<=0 or not accepts(g,rank,wallet,b.get("origin",n.block)):
			continue
		if rank==2:
			amount = mini(amount,lieutenant_room())
		expected += 1
		if not close_to(p,n.body.position):
			continue
		local_action = true
		hint = "[E]  Take receipts from "+n.title
		if rank==2:
			hint = "[E]  Take $%.2f from %s" % [amount*LT_CENTS_PER_DOLLAR/10000.0,n.title]
		if request:
			if rank==1:
				take_drop(b,wallet,b.get("origin",n.block),n)
			else:
				pay_delivery(b,n,amount,rank-1)
				b.batches[rank-1] -= amount
				if rank==2 and b.batches[1]==0:
					Payroll.clear_drops(b)
				if wallet.batches[rank]==0:
					wallet.origin = b.get("origin",n.block)
				wallet.batches[rank] += amount
				war.dirty = true
			incoming.erase(n.title)
			player_wait.erase(n.title)
		return true
	if expected>0:
		hint = "Hold position   ·   %d incoming" % expected
		return true
	if rank==3 and pickup_club(g,wallet,p):
		return true
	hint = "Receiving cash   ·   Waiting for couriers"
	return true

func walk(n,dt):
	if not n.has("errand") or not ready(n) or n.has("sidestep") or n.down>0:
		return false
	n.detour = []
	var here = n.body.position
	var path = routes.get(n.title,[])
	if path.is_empty() or path.back().distance_to(n.errand)>4:
		path = war.fronts.nav.path(here,n.errand)
		routes[n.title] = path
	if path.is_empty():
		return false
	var dir = path[0]-here
	if dir.length()>0.01:
		n.body.rotation.y = atan2(-dir.x,-dir.z)
	n.body.position = here.move_toward(path[0],4*dt)
	if n.body.position.distance_to(path[0])<0.05 or (here.distance_to(city.player.position)<1.2 and war.life.occupied_waypoint(path[0])):
		path.pop_front()
	n.offset = n.path.get_closest_offset(n.body.position)
	return true

func work():
	var selling = {}
	incoming.clear()
	for n in war.roster:
		if not n.has("errand"):
			routes.erase(n.title)
		n.erase("errand")
		if not ready(n) or city.gang(n.block)!=n.team:
			continue
		var p = n.body.position
		var b = funds(n)
		var g = n.team
		if not Gear.armed(b) and not q.caches.is_empty():
			q.loot(p,n)
		if workload(n)==0 and q.shop_task(n,b):
			continue
		if guards.has(n.title):
			continue
		# Let distributors converge before starting the trip upstream.
		if collecting_load(b):
			n.wait = maxf(n.wait,0.6)
			continue
		if route_cash(g,b,p,n.block,n):
			continue
		if (n.rank==3 or (n.rank==4 and n in workers_by_rank.get(g*10+3,[]))) and pickup_club(g,b,p,n):
			continue
		if n.rank==0 and b.goods+b.cash==0 and (runners.has(n.title) or not war.deployment.bases.has(n.block)):
			var i = factory_for(g,p)
			if i>=0 and factories[i].stock>0:
				var goal = entrance(i,factories[i].id)
				if close_to(p,goal):
					collect(factories[i],b)
				else:
					n.errand = goal
		if b.goods>0 and b.cash<3*PRICE and (b.cash==0 or region(g,n.block)==region(g,b.origin)):
			var areas = [n.block]
			for i in city.CITY.blocks[n.block].adj:
				if city.gang(i)==g and not war.fronts.battles.has(i) and (b.cash==0 or region(g,i)==region(g,b.origin)):
					areas.append(i)
			var buyer = customer(n.title,g,areas,p)
			if buyer!=null:
				selling[n.title] = true
				if close_to(p,buyer.body.position):
					sell(buyer,b,n.title)
				else:
					n.errand = buyer.body.position
					continue
		if b.cash>0:
			var collector = supervisor(g,1,n,b.get("origin",n.block))
			if typeof(collector)==TYPE_STRING:
				approach_player(n,p,1)
				continue
			if collector!=null:
				if close_to(p,collector.body.position):
					deliver(b,collector,n)
				else:
					n.errand = collector.body.position
		if not n.has("errand") and (posts.has(n.title) or b.cash>0):
			n.wait = maxf(n.wait,0.6)
		elif not n.has("errand") and p.distance_to(n.path.sample_baked(n.offset))>4:
			n.errand = n.path.sample_baked(n.offset)

	for seller in calls.keys():
		if seller!=PLAYER and not selling.has(seller):
			release_call(seller)
	for seller in skipped.keys():
		if elapsed>=skipped[seller].until:
			skipped.erase(seller)
	for name_key in player_wait.keys():
		if not incoming.has(name_key):
			player_wait.erase(name_key)

func hiring(g,free):
	var row = ledger.book(g)
	var people = war.org.members(g)
	var count = people.size()+int(g==war.org.team)
	var ceiling = 2 if count<=15 else 3 if count<=30 else 4 if count<=60 else 6 if count<=120 else 8 if count<=250 else 10
	var rep = war.respect if g==war.org.team else 0
	for n in people:
		rep += n.reputation
	var prosperity = 0.0
	if not ledger.history[g].is_empty():
		var last = ledger.history[g].back()
		prosperity = clampf(last[1]/maxi(1,count)/20.0,0,0.3)-last[6]*0.2/maxi(1,count)
	var pace = clampf(0.58+prosperity+rep/float(maxi(count,1))/200.0,0.25,1.0)
	# Each new cohort needs experienced members to supervise it.
	pace *= 1.0 if count<=15 else 0.62 if count<=30 else 0.50 if count<=60 else 0.38
	row.credit = minf(1.15,row.credit+ceiling*0.1*pace*clampf(free/5.0,0.45,1.0))
	while not row.hired.is_empty() and row.hired[0]<=elapsed-60:
		row.hired.pop_front()
	if row.credit<1 or row.hired.size()>=ceiling:
		return false
	row.hired.append(elapsed)
	row.credit -= 1
	return true

func tick(dt):
	elapsed += dt
	weapons()
	q.freight.tick(dt)
	if elapsed>=ledger.due:
		ledger.due += Payroll.PERIOD
		for g in treasury:
			ledger.close_period(self,g)
		for name in customers.keys():
			if customers[name]<=elapsed:
				customers.erase(name)
	for i in factories:
		var f = factories[i]
		if f.stock<storage(f.id) and not war.fronts.battles.has(i):
			var output = rate(f.id)
			f.progress += dt*output*war.influence.coverage(f.team)[i].percent/100.0
			var made = floori(f.progress)
			made = mini(storage(f.id)-f.stock,made)
			ledger.book(f.team).made += made
			f.stock += made
			f.progress -= made
	if elapsed>=next_orders:
		next_orders = elapsed+0.5
		staff()
		work()
	if request or elapsed>=next_review:
		next_review = elapsed+0.15
		interact()
		if request and not local_action and war.life.riding==null and city.impact.stunned<=0:
			war.life.talk()
		request = false

func draw():
	var gold = Color("ffcd56")
	var mint = Color("54e2ba")
	war.plate(Vector2(16,84),226,77,mint)
	war.caption(Vector2(28,105),"YOU   $%.2f      HQ   $%.2f" % [wallet.wealth/100.0,treasury.get(war.org.team,0)/100.0],mint,13)
	var load_text = "Drops %d/%d" % [drops(wallet),DROP_LIMIT] if drops(wallet)>0 else "Goods %d/%d" % [wallet.goods,Gear.capacity(wallet)]
	var carried = Payroll.carried(wallet)
	var load_line = "%s    Carrying $%.2f" % [load_text,carried/100.0]
	if war.org.player_rank==2 and wallet.goods==0 and wallet.cash==0 and drops(wallet)==0:
		var state = "Full" if lieutenant_room()==0 else "Cash"
		load_line = "%s  $%.2f / $%.2f" % [state,carried/100.0,lieutenant_limit()/100.0]
	war.caption(Vector2(28,127),load_line,Color.WHITE,13)
	var toggle = ""
	if wallet.cash:
		toggle = "    Q  Sell" if returning else "    Q  Return"
	elif can_toggle_delivery():
		toggle = "    Q  Collect" if wallet.get("turn_in",false) else "    Q  Deliver"
	elif war.org.player_rank in [1,2,3] and not wallet.goods and not Payroll.carried(wallet):
		toggle = "    Q  Sales" if officer_duty else "    Q  Courier"
	war.caption(Vector2(28,149),"Pending  $%.2f" % (Payroll.pending(wallet)/100.0)+toggle,gold,13)
	if hint!="":
		var p = Vector2((war.size.x-328)/2,war.size.y-134)
		war.plate(p,328,32,mint if showing_buyer else gold)
		war.caption(p+Vector2(14,22),hint,Color.WHITE,15,310)
	if showing_buyer and calls.has(PLAYER):
		draw_buyer(calls[PLAYER].person.body.position,mint)
	elif show_goal and not city.camera.is_position_behind(destination):
		var pos = city.camera.unproject_position(destination)
		pos = pos.clamp(Vector2(20,24),war.size-Vector2(20,52))
		war.draw_arc(pos,10,0,TAU,24,gold,2,true)

func draw_buyer(point,mint):
	if war.size.x<=80 or war.size.y<=140:
		return
	var camera = city.camera
	var screen = camera.unproject_position(point)
	var center = war.size*0.5
	var direction = (screen-center).normalized()
	var safe = Rect2(Vector2(30,56),war.size-Vector2(60,116))
	var on_screen = safe.has_point(screen) and not camera.is_position_behind(point)
	var ink = Color("081b20")
	var badge = screen+Vector2(0,-40)
	if on_screen:
		var radius = 15+sin(elapsed*5)*1.5
		war.draw_arc(screen,radius,0,TAU,32,ink,6,true)
		war.draw_arc(screen,radius,0,TAU,32,mint,3,true)
		direction = Vector2.DOWN
	else:
		if camera.is_position_behind(point):
			direction = -direction
		var extent = safe.size*0.5
		badge = safe.get_center()+direction*minf(extent.x/maxf(0.001,absf(direction.x)),extent.y/maxf(0.001,absf(direction.y)))
	var side = direction.orthogonal()*7
	var tip = badge+direction*22
	var base = badge+direction*11
	war.draw_colored_polygon(PackedVector2Array([tip,base+side,base-side]),mint)
	war.draw_circle(badge,16,ink)
	war.draw_circle(badge,13,mint if not buyer_ready else Color.WHITE)
	war.caption(badge+Vector2(-6,7),"$",ink,19)

func depart(n):
	release_call(n.title)
	routes.erase(n.title)
	guards.erase(n.title)
	if accounts.has(n.title):
		var b = accounts[n.title]
		q.drop(b,n.team,n.body.position)
		q.release_pay(n.title)
		accounts.erase(n.title)
