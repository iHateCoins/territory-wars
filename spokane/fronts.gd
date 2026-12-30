extends Node

# Tune the pressure and pacing here. All clocks use unpaused simulation seconds.
const TARGET_FEE = 50000 # HQ cents per new Ground Up assault
const STABILITY_MIN = 55
const MIN_STRENGTH = 5
const PLAN_INTERVAL = 18.0
const REGROUP = 70.0
const SIGHT = 23.0
const SUPPORT_RADIUS = 145.0
const MAX_SIDE = 9
const SWEEP_INTERVAL = 0.7
const FIRING_DISTANCE = 14.0
const TARGET_LOAD = 26.0
var nav = preload("navigation.gd").new()
var cells = {}
var war
var city
var battles = {}
var lots = []
var tiles = {}
const CURB = 5.5
const TILE = 40.0
var rest = {}
var losses = {}
var links = {}
var plan_in = 12.0
var scan_in = 0.0
var incidents = {}
const RESPONSE_TIME = 16.0
var reserve_in = 75.0
var checkpoint = 12.0
var planning = true
var grace = 0.0
var alerted = 0.0
var focus = -1
var hold_time: float

func setup(controller):
	war = controller
	city = war.city
	hold_time = city.hold_seconds
	nav.build(city)
	for i in city.blocks.size():
		# The asphalt extends 5.5 m each side of the road centerline.
		var shapes = Geometry2D.offset_polygon(city.blocks[i],-CURB,Geometry2D.JOIN_MITER)
		lots.append(shapes)
		for poly in shapes:
			var bounds = Rect2(poly[0],Vector2.ZERO)
			for p in poly:
				bounds = bounds.expand(p)
			for x in range(floori(bounds.position.x/TILE),floori(bounds.end.x/TILE)+1):
				for y in range(floori(bounds.position.y/TILE),floori(bounds.end.y/TILE)+1):
					var key = Vector2i(x,y)
					if not tiles.has(key):
						tiles[key] = []
					tiles[key].append(i)
		for j in city.CITY.blocks[i].adj:
			var shared = []
			for a in city.blocks[i]:
				if city.blocks[j].has(a):
					shared.append(a)
			var best = 0.0
			var mid = (city.v(city.CITY.blocks[i].c)+city.v(city.CITY.blocks[j].c))*0.5
			for a in shared:
				for b in shared:
					if a.distance_to(b)>best:
						best = a.distance_to(b)
						mid = city.v((a+b)*0.5)
			links[Vector2i(i,j)] = mid

func sidewalk(i):
	return war.life.paths[i]

func inside(pos,i):
	if i>=0:
		for poly in lots[i]:
			if Geometry2D.is_point_in_polygon(Vector2(pos.x,pos.z),poly):
				return true
	return false

func territory(pos):
	var tile = Vector2i(floori(pos.x/TILE),floori(pos.z/TILE))
	for i in tiles.get(tile,[]):
		if inside(pos,i):
			return i
	return -1

func standing(npc):
	return npc.body.visible and npc.down<=0 and war.org.active(npc)

func on_foot():
	return war.life.riding==null and city.impact.stunned<=0 and war.hp>0 and grace<=0

func stability(team):
	var list = war.org.members(team)
	if list.is_empty():
		return 0
	var loyalty = 0.0
	for n in list:
		loyalty += n.loyalty
	var command = 20 if team==war.org.team and team!=0 else (list[0].leadership*0.25 if list[0].rank==4 else 0)
	return clampi(roundi(20+loyalty/list.size()*0.7+command-losses.get(team,0.0)),0,100)

func command_issue(g,player_led):
	if player_led:
		if g!=war.org.team or war.org.player_rank!=4:
			return "Only the Boss can target blocks"
	else:
		if g==war.org.team and war.org.player_rank==4:
			return "Awaiting your orders"
		if not war.roster.any(func(n):return n.team==g and n.rank==4 and standing(n)):
			return "No active Boss"
	if war.ground and war.start.treasury.get(g,0)<TARGET_FEE:
		return "Insufficient HQ funds"
	return ""

func eligible(g):
	if command_issue(g,false)!="":
		return false
	if rest.get(g,0.0)>0 or stability(g)<STABILITY_MIN:
		return false
	var ready = 0
	for n in war.roster:
		if n.team==g and n.role=="patrol" and standing(n) and n.hp>=30:
			ready += 1
	for f in battles.values():
		if f.attack==g:
			return false
	return ready>=MIN_STRENGTH

func nearby(team,source,goal,defending=false):
	var list = []
	for n in war.roster:
		if n.team!=team or n.role!="patrol" or not standing(n) or city.gang(n.block)!=team:
			continue
		if n.block!=source and n.block not in city.CITY.blocks[source].adj:
			continue
		if n.block==source or n.body.position.distance_to(goal)<SUPPORT_RADIUS:
			list.append(n)
	list.sort_custom(func(a,b): return a.body.position.distance_squared_to(goal)<b.body.position.distance_squared_to(goal))
	# Only defenders fighting on their own block may use the last garrison.
	var counts = {}
	for n in list:
		if n.block==source and defending:
			continue
		if not battles.has(n.block) and inside(n.body.position,n.block):
			counts[n.block] = counts.get(n.block,0)+1
	var eligible_units = []
	for n in list:
		if n.block==source and defending:
			eligible_units.append(n)
		elif not defending and (n.rank not in [0,1] or (war.ground and (war.start.guards.has(n.title) or not war.start.can_fight(n)))):
			continue
		elif defending and war.ground and war.start.protected_post(n):
			continue
		elif counts.get(n.block,0)>war.deployment.minimum(n.block) and inside(n.body.position,n.block):
			eligible_units.append(n)
			counts[n.block] -= 1
	return eligible_units

func plan():
	var best = -INF
	var choice = null
	var ready = {}
	for i in city.blocks.size():
		var g = city.gang(i)
		if g==war.start.NEUTRAL:
			continue
		if not ready.has(g):
			ready[g] = eligible(g)
		if not ready[g] or battles.has(i) or war.projects.building(i):
			continue
		for j in city.CITY.blocks[i].adj:
			var d = city.gang(j)
			if g==d or battles.has(j) or (war.live_caps and not war.influence.reaches(g,j)):
				continue
			var mid = links[Vector2i(i,j)]
			var push = nearby(g,i,mid)
			var guards = nearby(d,j,mid,true)
			if push.size()<(1 if d==war.start.NEUTRAL else 2) or push.size()+1<guards.size():
				continue
			var value = stability(g)-stability(d)*0.3+9*(mini(4,push.size())-mini(4,guards.size()))
			if value>best:
				choice = Vector2i(i,j)
				best = value
	if choice!=null:
		start(choice.x,choice.y,false)

# Nearby actor buckets bound the work for sight and swept bullets.
func reindex():
	cells.clear()
	for n in war.life.walkers:
		if not n.body.visible:
			continue
		var p = n.body.position
		var key = Vector2i(floori(p.x/24),floori(p.z/24))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(n)

func candidates(p,radius):
	if cells.is_empty():
		reindex()
	var result = []
	for x in range(floori((p.x-radius)/24),floori((p.x+radius)/24)+1):
		for y in range(floori((p.z-radius)/24),floori((p.z+radius)/24)+1):
			var key = Vector2i(x,y)
			if cells.has(key):
				result.append_array(cells[key])
	return result

func assign(f,n):
	var attacking = n.team==f.attack
	var path = sidewalk(f.block)
	var offset = path.get_closest_offset(f.gate)
	var spread = (f.units.size()%MAX_SIDE-4)*2.6
	if attacking:
		# Use three approaches along the border instead of funneling the
		# entire assault through one sidewalk position.
		var column = f.get("column",0)
		f.column = column+1
		spread = [0,-1,1][column%3]*minf(27.0,path.get_baked_length()*0.09)+((column/3)%3-1)*2.5
	var point = path.sample_baked(fposmod(offset+spread,path.get_baked_length()))
	n.detour = []
	n.route = nav.path(n.body.position,point)
	n.repath = 0.0
	n.hunting = false
	n.objective = Vector3.INF
	n.role = "assault" if attacking else "defend"
	f.units.append(n)

func reinforce(f):
	for team in [f.attack,f.owner]:
		if team==war.start.NEUTRAL:
			continue
		# A depleted AI gang finishes its current push with those already
		# committed. Keep player-led pushes and defensive backup available.
		if team==f.attack and f.elapsed>=hold_time and not (f.involved and team==war.org.team) and stability(team)<STABILITY_MIN:
			continue
		var reserve = mini(MAX_SIDE,ceili(war.life.pop.quotas[f.block if team==f.owner else maxi(0,f.source)]*0.53))
		if war.ground and team==f.attack:
			reserve = maxi(reserve,2)
		if f.owner==war.start.NEUTRAL:
			reserve = 2
		if team==f.owner:
			reserve = maxi(reserve,war.deployment.minimum(f.block))
		for n in f.units:
			if n.team==team and war.org.active(n):
				reserve -= 1
		var side = f.source if team==f.attack else f.block
		if side<0:
			continue
		var choices = nearby(team,side,f.gate,team==f.owner)
		# Reserve up to two places for neighboring defenders.
		if team==f.owner and reserve>0:
			var backup = choices.filter(func(n): return n.block!=side).slice(0,mini(2,reserve))
			for n in backup:
				assign(f,n)
				reserve -= 1
		for n in choices:
			if n.role!="patrol":
				continue
			if reserve<=0:
				break
			assign(f,n)
			reserve -= 1

# The map previews the same checks that commit an order. Pick the border
# with the most available fighters, independent of the Boss's position.
func target_order(i,commit=false):
	var team = war.org.team
	if battles.has(i):
		return "Already contested"
	var issue = command_issue(team,true)
	if issue!="":
		return issue
	if not war.border(i):
		return "Outside attack range"
	if city.owners.count(team)==0:
		if not on_foot() or not inside(city.player.position,i):
			return "Enter block to reclaim it"
		return start(-1,i,true) if commit else ""
	var src = -1
	var best = 0
	for j in city.CITY.blocks[i].adj:
		if city.gang(j)!=team or battles.has(j) or war.projects.building(j):
			continue
		var count = nearby(team,j,links[Vector2i(j,i)]).size()
		if count>best:
			best = count
			src = j
	if src<0:
		return "No armed patrols available"
	return start(src,i,true) if commit else ""

func start(src,i,player_led):
	var reclaim = src==-1
	var g = war.org.team if reclaim else city.gang(src)
	var issue = command_issue(g,player_led)
	if issue!="":
		return issue
	if battles.has(i) or g==city.gang(i):
		return "Unavailable target"
	var gate = city.player.position
	if reclaim:
		if not player_led or city.owners.count(g)>0 or not on_foot() or not inside(gate,i):
			return "Cannot reclaim"
	else:
		if battles.has(src) or war.projects.building(src) or not links.has(Vector2i(src,i)):
			return "Unavailable staging block"
		if war.live_caps and not war.influence.reaches(g,i):
			return "Outside attack range"
		gate = links[Vector2i(src,i)]
		if nearby(g,src,gate).is_empty():
			return "No armed patrols available"
	var owner = city.gang(i)
	if incidents.has(owner) and incidents[owner].block==i:
		end_incident(owner)
	if war.ground:
		war.start.treasury[g] -= TARGET_FEE
		war.start.ledger.spent += TARGET_FEE
	var f = {"attack":g,"owner":owner,"block":i,"source":src,
		"gate":gate,"units":[],"held":0.0,"elapsed":0.0,"entered":false,
		"assist":0.0,"involved":reclaim,"away":0.0}
	battles[i] = f
	reinforce(f)
	var order = "%s Boss targeted #%d" % [city.GANGS[g],i+1]
	if war.ground:
		order += "   ·   HQ −$%d" % (TARGET_FEE/100)
	war.org.record(order)
	if war.org.team in [g,owner]:
		war.life.say(order)
	war.dirty = true
	return ""

func stand_down(n):
	if n.role not in ["respond","defend","assault"]:
		return
	n.role = "patrol"
	if city.gang(n.block)!=n.team:
		war.relocate(n)
	else:
		n.offset = n.path.get_closest_offset(n.body.position)
		n.detour = nav.path(n.body.position,n.path.sample_baked(n.offset))

func end_incident(team):
	var incident = incidents[team]
	incidents.erase(team)
	for n in incident.units:
		stand_down(n)

func provoke(victim):
	var team = victim.team
	if team==war.org.team:
		return
	alerted = RESPONSE_TIME
	var i = victim.block
	for j in city.blocks.size():
		if city.gang(j)==team and inside(victim.body.position,j):
			i = j
			break
	if battles.has(i) and war.org.team in [battles[i].owner,battles[i].attack]:
		return
	if incidents.has(team) and incidents[team].block!=i:
		end_incident(team)
	if not incidents.has(team):
		incidents[team] = {"block":i,"units":[],"left":RESPONSE_TIME}
	var incident = incidents[team]
	incident.left = RESPONSE_TIME
	incident.origin = victim.body.position
	var units = incident.units
	units = units.filter(func(n): return n.role=="respond")
	incident.units = units
	var choices = nearby(team,i,victim.body.position,true)
	if victim.role=="patrol":
		choices.erase(victim)
		choices.push_front(victim)
	for local in [true,false]:
		var limit = 3 if local else 2
		for n in units:
			if (n.block==i)==local:
				limit -= 1
		for n in choices:
			if limit<=0:
				break
			if (n.block==i)!=local or n.role!="patrol":
				continue
			n.role = "respond"
			n.route = []
			n.repath = 0.0
			n.detour = []
			units.append(n)
			limit -= 1

func update_incidents(delta):
	for team in incidents.keys():
		var incident = incidents[team]
		incident.left -= delta
		var i = incident.block
		var pos = city.player.position
		if incident.left<=0 or city.gang(i)!=team or pos.distance_to(incident.origin)>SUPPORT_RADIUS:
			end_incident(team)
			continue
		for n in incident.units:
			if n.role!="respond" or not standing(n):
				continue
			n.repath -= delta
			var p = n.body.position
			if n.repath<=0:
				n.route = [] if p.distance_to(pos)<14 and war.clear_line(p,pos) else nav.flank(p,pos,float(n.slot%5-2)*2)
				n.repath = 1.2
			move_unit(n,delta)

func move_unit(n,delta):
	if not standing(n) or n.has("sidestep") or n.route.is_empty():
		return
	var p = n.body.position
	var dest = n.route[0]
	var dir = dest-p
	if dir.length()<0.35:
		n.route.pop_front()
		return
	n.body.rotation.y = atan2(-dir.x,-dir.z)
	n.body.position = p.move_toward(dest,delta*6)

# Snapshot presence before patrol reassignment or HQ succession moves anyone.
func capture_rep(i,winner,old_owner):
	var points = war.org.NEUTRAL_CAPTURE_REP if old_owner==war.start.NEUTRAL else war.org.RIVAL_CAPTURE_REP
	var present = winner==war.org.team and war.hp>0 and inside(city.player.position,i)
	if present:
		war.org.award(null,points)
	for n in war.roster:
		if n.team!=winner or n.hp<=0 or not war.org.active(n):
			continue
		var passenger = war.life.riding!=null and n.role=="crew" and n.down<=0
		if (passenger and present) or (not passenger and n.body.visible and inside(n.body.position,i)):
			war.org.award(n,points)
	return points if present else 0

func resolve(f,taken):
	var i = f.block
	battles.erase(i)
	var winner = f.attack if taken else f.owner
	var loser = f.owner if taken else f.attack
	rest[f.attack] = REGROUP
	losses[loser] = losses.get(loser,0.0)+8.0
	var result = city.GANGS[winner]+(" captured" if taken else " held")+" #%d" % (i+1)
	if taken:
		var reward = capture_rep(i,winner,loser)
		if reward:
			result += "   +%d REP" % reward
		city.owners[i] = winner
	for n in f.units:
		if not war.org.active(n):
			continue
		stand_down(n)
		if taken and n.team==winner and inside(n.body.position,i):
			war.patrol(n,i)

	var hq_lost = taken and war.live_caps and war.deployment.bases.get(i)=="HQ"
	if taken:
		war.org.clear_post(i,loser)

	if winner==war.org.team and f.involved and f.entered and f.owner!=war.start.NEUTRAL:
		war.org.won(i)
		if taken and not war.squad.is_empty():
			war.patrol(war.squad.pop_back(),i)
	war.org.record(result)
	war.org.completed()
	if war.org.team in [winner,loser] and not hq_lost:
		war.life.say(result)
	war.dirty = true

# Occupation uses physical positions, including unassigned and third-party
# enemies. A knockout does not remove a surviving defender from the block.
func opposition(f):
	var targets = []
	var remaining = 0
	if war.org.team!=f.attack and war.hp>0 and war.life.riding==null and inside(city.player.position,f.block):
		remaining += 1
		if on_foot():
			targets.append(city.player.position)
	for n in war.roster:
		if n.team==f.attack or not war.org.active(n):
			continue
		var p = n.body.position
		if n.down>0 and is_instance_valid(n.get("torso")):
			p = n.torso.global_position
		elif not n.body.visible:
			continue
		if inside(p,f.block):
			remaining += 1
			if n.down<=0:
				targets.append(Vector3(p.x,0,p.z))
	f.remaining = remaining
	return targets

func attack_route(f,n,target,partners):
	var p = n.body.position
	# Approach from opposite sides when several attackers share a target.
	var tangent = (target-p).normalized().cross(Vector3.UP)
	var side = -1 if partners%2==1 else 1
	var offset = tangent*side*minf(5.0,ceilf(partners*0.5)*2.5)
	for goal in [target+offset,target]:
		if not inside(goal,f.block) or not nav.clear(goal,target):
			continue
		var route = nav.block_path(f.block,lots[f.block],p,goal)
		if not route.is_empty():
			return route
	return []

func sweep(f,targets):
	var assigned = {}
	for n in f.units:
		if n.team!=f.attack or not standing(n):
			continue
		var p = n.body.position
		if not inside(p,f.block):
			# A crowd or knockdown can push an attacker back over the curb.
			if n.hunting or n.route.is_empty():
				var path = sidewalk(f.block)
				n.route = nav.path(p,path.sample_baked(path.get_closest_offset(p)))
				n.hunting = false
			continue
		n.hunting = true
		n.route = []
		var choices = []
		for target in targets:
			var cost = p.distance_to(target)+assigned.get(target,0)*TARGET_LOAD
			if n.objective==target:
				cost -= 3.0
			choices.append([cost,target])
		choices.sort_custom(func(a,b):return a[0]<b[0])
		for choice in choices:
			var target = choice[1]
			var partners = assigned.get(target,0)
			var ready = p.distance_to(target)<=FIRING_DISTANCE and war.clear_line(p,target)
			if not ready:
				n.route = attack_route(f,n,target,partners)
				if n.route.is_empty():
					continue
			n.objective = target
			assigned[target] = partners+1
			break

func update_front(f,delta):
	var i = f.block
	if city.gang(i)!=f.owner or (f.source>=0 and city.gang(f.source)!=f.attack):
		resolve(f,false)
		return
	f.elapsed += delta
	var present = false
	var lead = null
	var alive = false
	var arrival = false
	var local = on_foot() and inside(city.player.position,i)
	if local and war.org.team in [f.owner,f.attack]:
		f.involved = true
	if war.org.team==f.attack:
		present = local
		if local:
			lead = city.player.position
		alive = local
		for ally in war.squad:
			if standing(ally) and inside(ally.body.position,i):
				present = true
				lead = ally.body.position
				alive = true
	for n in f.units:
		if not war.org.active(n):
			continue
		n.repath -= delta
		move_unit(n,delta)
		if n.team==f.attack:
			alive = true
			if standing(n) and inside(n.body.position,i):
				arrival = arrival or not n.hunting
				present = true
				if lead==null:
					lead = n.body.position
	if not alive:
		resolve(f,false)
		return
	if present:
		# Replan toward the actual intruder, including open courtyards.
		for guard in f.units:
			if guard.team!=f.owner or not standing(guard) or guard.repath>0:
				continue
			var p = guard.body.position
			if p.distance_to(lead)>14 or not war.clear_line(p,lead):
				var side = float((guard.slot%5)-2)*2.2
				guard.route = nav.flank(p,lead,side)
			guard.repath = 1.2+0.1*(guard.slot%4)
		f.entered = true
		f.away = 0.0
		f.held = minf(f.held+delta,hold_time)
	# Replan on entry and while the fight is live, independently of capture.
	# Always verify the actual occupants before awarding a completed hold.
	f.sweep_in = f.get("sweep_in",0.0)-delta
	var due = arrival or f.sweep_in<=0
	var complete = present and f.held+0.00001>=hold_time
	if due or complete:
		var targets = opposition(f)
		if complete and f.remaining==0:
			resolve(f,true)
			return
		if due:
			sweep(f,targets)
			f.sweep_in = SWEEP_INTERVAL
	if not present:
		f.remaining = 0
		f.held = 0.0
		f.away += delta
		if f.away>55:
			resolve(f,false)
			return
	f.assist += delta
	if f.assist>=7:
		f.assist = 0
		reinforce(f)

# Incidental crossings are personal. They never mobilize an offensive or
# make a player standing on the road a target for a squadmate's trespass.
func trespass():
	var groups = {}
	var player_block = territory(city.player.position) if on_foot() or war.life.riding!=null else -1
	if player_block>=0 and city.gang(player_block)!=war.org.team:
		groups[player_block] = []
	for n in war.roster:
		if not standing(n):
			continue
		var i = territory(n.body.position)
		if i<0 or city.gang(i)==n.team:
			continue
		if not groups.has(i):
			groups[i] = []
		groups[i].append(n)
	for i in groups:
		if city.gang(i)==war.start.NEUTRAL:
			continue
		var local_player = player_block==i and city.gang(i)!=war.org.team
		var intruders = groups[i]
		var point = city.player.position if local_player else intruders[0].body.position
		var defenders = []
		for n in war.roster:
			if n.team==city.gang(i) and standing(n) and (inside(n.body.position,i) or (n.role=="patrol" and n.block==i)):
				defenders.append(n)
		# Nearby locals intercept an individual without emptying the block.
		if not battles.has(i):
			defenders.sort_custom(func(a,b):return a.body.position.distance_squared_to(point)<b.body.position.distance_squared_to(point))
			for n in defenders.slice(0,3):
				if n.role=="patrol" and n.body.position.distance_to(point)>14 and n.get("detour",[]).is_empty():
					var back = n.body.position
					var route = nav.path(back,point)
					n.detour = route+nav.path(point,back)
		engage(intruders+defenders,player_block==i,true)

func scan():
	# Local trespass and assigned fights have separate target lists.
	war.rivals.clear()
	reindex()
	trespass()
	for f in battles.values():
		engage(f.units,war.org.team in [f.attack,f.owner])
	for team in incidents:
		engage(incidents[team].units,true)

# A little wider than the 0.7 m physical hit radius. Check the finite
# segment so a bystander beyond the intended target cannot block a shot.
func civilian_in_way(origin,target,people):
	var ray = target-origin
	var length = ray.length()
	if length<0.001:
		return true
	var dir = ray/length
	for person in people:
		if person.member or not person.body.visible:
			continue
		var delta = person.body.position-origin
		var along = delta.dot(dir)
		if along>=length or along< -0.7:
			continue
		var margin = 0.82+maxf(0,along)*0.014
		if delta.distance_squared_to(dir*maxf(0,along))<margin*margin:
			return true
	return false

func find_angle(n,target,people):
	if n.has("sidestep") or n.role=="transfer":
		return
	var origin = n.body.position
	var area = territory(origin)
	var side = (target-origin).cross(Vector3.UP).normalized()
	if n.slot%2:
		side = -side
	# At close spacing a lateral step alone may never clear the bystander.
	var forward = (target-origin).normalized()*minf(5.0,origin.distance_to(target)*0.65)
	for offset in [side*1.8,-side*1.8,side*3.6,-side*3.6,side*5.4,-side*5.4,
			forward+side*3.6,forward-side*3.6,forward+side*5.4,forward-side*5.4]:
		var dest = origin+offset
		if territory(dest)!=area or dest.distance_squared_to(target)>=SIGHT*SIGHT:
			continue
		if n.role=="crew" and dest.distance_to(city.player.position)>7:
			continue
		if not war.clear_line(origin,dest) or not war.clear_line(dest,target,target==city.player.position):
			continue
		if civilian_in_way(dest,target,people) or civilian_in_way(origin,dest,people):
			continue
		n.sidestep = dest
		n.safe_in = 1.5
		return

func step_aside(n,dt):
	var p = n.body.position
	if not standing(n) or n.role=="transfer" or not war.clear_line(p,n.sidestep):
		n.erase("sidestep")
		return
	n.body.position = p.move_toward(n.sidestep,dt*5.0)
	if n.body.position.is_equal_approx(n.sidestep):
		n.erase("sidestep")

func engage(units,involved,personal=false):
	var fighters = units if personal else units.filter(func(n):return standing(n) and n.role in ["assault","defend","respond"])
	if involved and not personal:
		fighters.append_array(war.squad)
	var pos = city.player.position
	for n in fighters:
		if not standing(n):
			continue
		var origin = n.body.position
		if involved and n.team!=war.org.team and origin.distance_to(pos)<36 and n not in war.rivals:
			war.rivals.append(n)
		if n.timer>0:
			continue
		var choices = []
		if involved and n.team!=war.org.team and (on_foot() or war.life.riding!=null) and origin.distance_squared_to(pos)<SIGHT*SIGHT:
			choices.append(pos)
		for other in fighters:
			if other.team!=n.team and standing(other) and origin.distance_squared_to(other.body.position)<SIGHT*SIGHT:
				choices.append(other.body.position)
		if choices.is_empty():
			continue
		choices.sort_custom(func(a,b):return origin.distance_squared_to(a)<origin.distance_squared_to(b))
		if war.ground:
			var bag = war.start.funds(n)
			if not war.start.Gear.armed(bag):
				var away = (origin-choices[0]).normalized()
				for angle in [0.0,0.85,-0.85,1.5,-1.5]:
					var dest = city.geo.clamp_point(origin+away.rotated(Vector3.UP,angle)*6)
					if nav.clear(origin,dest) and not n.has("sidestep"):
						n.sidestep = dest
						break
				n.timer = 1.25
				continue
			var remaining = bag.kit.ammo+bag.kit.loaded
			if not n.reckless and remaining<15 and origin.distance_to(choices[0])>(8.0 if remaining<=5 else 15.0):
				continue
		var aim = null
		var blocked = null
		var people = []
		for target in choices:
			if not war.clear_line(origin,target,target==pos):
				continue
			if not n.reckless:
				if people.is_empty():
					people = candidates(origin,SIGHT+7)
				if civilian_in_way(origin,target,people):
					if blocked==null:
						blocked = target
					continue
			aim = target
			break
		if aim==null:
			if blocked!=null:
				find_angle(n,blocked,people)
			continue
		n.erase("sidestep")
		if aim==pos:
			alerted = maxf(alerted,4)
		var dir = aim-origin
		n.body.rotation.y = atan2(-dir.x,-dir.z)
		n.safe_in = 4.0
		n.timer = 0.95 if n.role=="crew" else 1.3
		n.wait = 0.6
		if war.ground:
			if not war.start.Gear.fire(war.start.funds(n),war.start.elapsed):
				continue
			war.dirty = true
		war.launch(origin,dir,12,city.COLORS[n.team],n.team,false,n)

func select_focus():
	focus = -1
	var best = INF
	for f in battles.values():
		var d = city.player.position.distance_to(f.gate)
		if war.org.team not in [f.attack,f.owner]:
			d += 2000
		if f.block==city.district:
			d -= 1000
		if d<best:
			focus = f.block
			best = d

func tick(delta):
	grace = maxf(0,grace-delta)
	alerted = maxf(0,alerted-delta)
	for g in rest:
		rest[g] = maxf(0,rest[g]-delta)
	for g in losses:
		losses[g] = maxf(0,losses[g]-delta*0.2)
	for npc in war.roster:
		if npc.has("sidestep"):
			step_aside(npc,delta)
		npc.timer -= delta
		if npc.get("safe_in",0.0)>0:
			npc.safe_in -= delta
	update_incidents(delta)
	scan_in -= delta
	if scan_in<=0:
		scan_in = 0.15
		scan()
	if planning:
		plan_in -= delta
		if plan_in<=0:
			plan_in = PLAN_INTERVAL
			plan()
	for f in battles.values():
		if battles.has(f.block):
			update_front(f,delta)
	select_focus()
	checkpoint -= delta
	if checkpoint<=0:
		checkpoint = 12
		if not battles.is_empty():
			war.dirty = true

func local_fight():
	for f in battles.values():
		if war.org.team in [f.attack,f.owner] and (f.involved or f.block==city.district or f.source==city.district):
			return true
	return alerted>0

func pack():
	var fights = []
	for f in battles.values():
		var units = []
		for n in f.units:
			if war.org.active(n):
				units.append([n.title,n.body.position.x,n.body.position.z,n.hp])
		fights.append([f.source,f.block,f.held,f.entered,f.involved,units])
	return {"fights":fights,"rest":rest,"losses":losses,"plan":plan_in,"reserve":reserve_in}

func restore(data):
	if data.is_empty():
		return
	plan_in = data.plan
	reserve_in = data.reserve
	for key in data.rest:
		rest[int(key)] = data.rest[key]
	for key in data.losses:
		losses[int(key)] = data.losses[key]
	for row in data.fights:
		var src = int(row[0])
		var i = int(row[1])
		if src>=0 and city.gang(src)==city.gang(i):
			continue
		var f = {"attack":city.gang(src) if src>=0 else war.org.team,"owner":city.gang(i),"block":i,"source":src,
			"gate":links.get(Vector2i(src,i),city.v(city.CITY.blocks[i].c)),"units":[],"held":row[2],"elapsed":0.0,"entered":row[3],
			"assist":0.0,"involved":row[4],"away":0.0}
		for entry in row[5]:
			for n in war.roster:
				if n.title==entry[0] and n.role=="patrol" and n.team in [f.attack,f.owner]:
					n.body.position = Vector3(entry[1],0,entry[2])
					n.hp = entry[3]
					assign(f,n)
					if inside(n.body.position,i):
						n.route.clear()
		battles[i] = f
	select_focus()

