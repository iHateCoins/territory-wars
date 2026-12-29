extends RefCounted

# A post (n.block) is a standing order. Home is immutable for a person's
# lifetime. Physical presence is always queried from the street simulation.
var war
var city
var ai
var bases = {}
var targets = {}
var moving = []
var review_in = 1.0
var checkpoint = 6.0

func setup(controller):
	war = controller
	city = war.city
	ai = war.fronts
	for g in 3:
		var center = Vector3.ZERO
		var count = city.owners.count(g)
		if not count:
			continue
		for i in city.blocks.size():
			if city.gang(i)==g:
				center += city.v(city.CITY.blocks[i].c)/count
		var best = -1
		var distance = INF
		for i in city.blocks.size():
			if city.gang(i)!=g:
				continue
			var d = city.v(city.CITY.blocks[i].c).distance_squared_to(center)
			if d<distance:
				best = i
				distance = d
		bases[best] = "HQ"

func changed(i):
	targets.erase(i)
	bases.erase(i)
	review_in = 0.0

func frontline(i):
	for j in city.CITY.blocks[i].adj:
		if city.gang(j)!=war.start.NEUTRAL and city.gang(j)!=city.gang(i):
			return true
	return false

func minimum(i):
	if war.ground:
		if city.gang(i)==war.start.NEUTRAL:
			return 0
		if bases.get(i)=="HQ":
			return war.start.guard_target(city.gang(i))
	match bases.get(i,""):
		"HQ": return 8
		"Clubhouse","Construction": return 6
	return 1

func priority(i):
	return 20 if bases.get(i)=="HQ" else minimum(i)*2+int(frontline(i))

func location(n):
	if n.down>0 and is_instance_valid(n.get("torso")):
		return ai.territory(n.torso.global_position)
	if n.role=="crew" and war.life.riding!=null:
		return ai.territory(city.player.position)
	return ai.territory(n.body.position) if n.body.visible else -1

func location_name(n):
	if n.role=="training":
		return "In training"
	if not war.org.active(n):
		return "Off duty"
	var i = location(n)
	return "Road" if i<0 else "#%d" % (i+1)

# Build shortest friendly chains outward from the selected destination.
func neighbors(i):
	var chains = {i:[i]}
	var queue = [i]
	while not queue.is_empty():
		var j = queue.pop_front()
		if chains[j].size()>=3 or (j!=i and ai.battles.has(j)):
			continue
		for k in city.CITY.blocks[j].adj:
			if city.gang(k)==city.gang(i) and not chains.has(k):
				chains[k] = [k]+chains[j]
				queue.append(k)
	chains.erase(i)
	return chains

func deployed(n):
	return n.role not in ["crew","training","dead","retired"] and city.gang(n.block)==n.team

func stats():
	var rows = []
	for i in city.blocks.size():
		rows.append({"assigned":0,"present":0,"incoming":0,"local":0,"idle":[]})
	for n in war.roster:
		if not war.org.active(n):
			continue
		if city.gang(n.home_id)==n.team:
			rows[n.home_id].local += 1
		var pos = location(n)
		if pos>=0 and city.gang(pos)==n.team and ai.standing(n):
			rows[pos].present += 1
		if not deployed(n):
			continue
		var row = rows[n.block]
		row.assigned += 1
		if n.role=="transfer":
			row.incoming += 1
		if n.role=="patrol" and ai.standing(n) and pos==n.block and n.timer<=0 and not ai.battles.has(pos) and n.get("safe_in",0.0)<=0:
			row.idle.append(n)
	if war.ground:
		var home = war.start.player_home
		if city.gang(home)==war.org.team:
			rows[home].local += 1
	return rows

func surplus(rows,i,urgent=false):
	var floor_count = minimum(i)
	if not urgent:
		floor_count = maxi(floor_count,targets.get(i,0))
	var row = rows[i]
	var spare = maxi(0,mini(row.idle.size()-minimum(i),row.assigned-floor_count))
	if war.ground:
		spare = mini(spare,row.idle.filter(func(n):return not war.start.protected_post(n)).size())
	return spare

func candidates(i,rows,urgent=false):
	var chains = neighbors(i)
	var options = []
	for j in chains:
		var spare = surplus(rows,j,urgent)
		if spare<=0:
			continue
		var cost = 10*int(frontline(j))+chains[j].size()
		var gate = ai.links[Vector2i(j,chains[j][1])]
		var pool = rows[j].idle.duplicate()
		pool.sort_custom(func(a,b):return a.body.position.distance_squared_to(gate)<b.body.position.distance_squared_to(gate))
		options.append({"cost":cost,"chain":chains[j],"pool":pool,"spare":spare})
	options.sort_custom(func(a,b):return a.cost<b.cost)
	return options

func available(i,rows):
	var count = 0
	for opt in candidates(i,rows):
		count += opt.spare
	return count

func route(n,chain):
	var points = []
	var p = n.body.position
	for index in range(1,chain.size()):
		var source = chain[index-1]
		var dest = chain[index]
		var gate = ai.links[Vector2i(source,dest)]
		var a = city.life.paths[source].get_closest_point(gate)
		var b = city.life.paths[dest].get_closest_point(gate)
		var leg = ai.nav.block_path(source,ai.lots[source],p,a)
		if leg.is_empty() or not ai.nav.clear(a,b):
			return []
		points.append_array(leg)
		points.append(b)
		p = b
	return points

func dispatch(n,chain):
	if war.ground and war.start.protected_post(n):
		return false
	var points = route(n,chain)
	if points.is_empty():
		return false
	n.block = chain.back()
	n.role = "transfer"
	n.anchor = false
	n.wait = 0
	n.route = points
	n.chain = chain
	n.detour = []
	moving.append(n)
	war.dirty = true
	return true

func request(i,count,rows,urgent=false):
	var sent = 0
	for opt in candidates(i,rows,urgent):
		var source = opt.chain[0]
		var moved = 0
		for n in opt.pool:
			if sent>=count or moved>=opt.spare:
				break
			if dispatch(n,opt.chain):
				sent += 1
				moved += 1
		if urgent and moved and targets.has(source) and city.gang(i)==war.org.team:
			var msg = "%d reassigned from #%d to protect #%d." % [moved,source+1,i+1]
			war.life.say(msg)
			war.org.record(msg)
		if sent>=count:
			break
	return sent

func release(i,count,rows):
	var chains = neighbors(i)
	var choices = chains.keys()
	choices.sort_custom(func(a,b):return rows[a].assigned-minimum(a)<rows[b].assigned-minimum(b))
	var sent = 0
	for n in rows[i].idle:
		if sent>=mini(count,surplus(rows,i,true)):
			break
		var options = choices.duplicate()
		if n.home_id in options:
			options.erase(n.home_id)
			options.push_front(n.home_id)
		for j in options:
			if ai.battles.has(j):
				continue
			var chain = chains[j].duplicate()
			chain.reverse()
			if dispatch(n,chain):
				sent += 1
				break
	return sent

func order(i,amount):
	if war.ground and not war.start.may_order(i):
		return 0
	if city.gang(i)!=war.org.team:
		return 0
	var rows = stats()
	var moved = request(i,amount,rows) if amount>0 else release(i,-amount,rows)
	if moved and targets.has(i):
		targets[i] = maxi(minimum(i),rows[i].assigned+signi(amount)*moved)
	return moved

func toggle(i):
	if war.ground and not war.start.may_order(i):
		return
	if city.gang(i)!=war.org.team:
		return
	if targets.has(i):
		targets.erase(i)
	else:
		targets[i] = maxi(minimum(i),stats()[i].assigned)
	war.dirty = true

func shortage(i,rows):
	if war.ground and bases.get(i)=="HQ":
		# Command and working couriers do not fill guard vacancies.
		var active = war.start.guards.values().count(i)
		return maxi(0,minimum(i)-active-rows[i].incoming)
	return maxi(0,minimum(i)-rows[i].assigned)

func review():
	var rows = stats()
	var needs = []
	for i in rows.size():
		if shortage(i,rows)>0:
			needs.append(i)
	needs.sort_custom(func(a,b):return priority(a)>priority(b))
	# Bound pathfinding after a large battle. Recompute availability after
	# each batch so no two orders can claim the same patrol.
	for i in needs:
		if request(i,mini(5,shortage(i,rows)),rows,true):
			return
	for i in targets:
		if rows[i].assigned<targets[i] and request(i,mini(5,targets[i]-rows[i].assigned),rows):
			return

func tick(dt):
	for n in moving.duplicate():
		if n.role!="transfer":
			moving.erase(n)
			continue
		if n.chain.any(func(i):return city.gang(i)!=n.team):
			moving.erase(n)
			war.relocate(n)
			war.dirty = true
			continue
		if not ai.standing(n):
			continue
		ai.move_unit(n,dt)
		if n.route.is_empty():
			moving.erase(n)
			war.patrol(n,n.block)
			war.dirty = true
	if not moving.is_empty():
		checkpoint -= dt
		if checkpoint<=0:
			war.dirty = true
			checkpoint = 6.0
	review_in -= dt
	if review_in<=0:
		review_in = 1.0
		review()

func pack():
	var orders = {}
	for n in moving:
		if n.role=="transfer":
			orders[n.title] = [n.chain,n.route.map(func(p):return [p.x,p.z])]
	return {"bases":bases,"targets":targets,"orders":orders}

func restore(data):
	bases.clear()
	for key in data.bases:
		bases[int(key)] = data.bases[key]
	for key in data.targets:
		targets[int(key)] = int(data.targets[key])
	for n in war.roster:
		if not data.orders.has(n.title) or n.role!="patrol":
			continue
		var order = data.orders[n.title]
		n.role = "transfer"
		n.chain = order[0].map(func(i):return int(i))
		n.route = order[1].map(func(p):return Vector3(p[0],0,p[1]))
		moving.append(n)
