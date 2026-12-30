extends RefCounted

const TRAINING = 38.0
var hire_in = 6.0
var totals := []
var quotas := []
var next_id := 10000
var civilian_losses := 0
var arrivals := 0
var archive := []
var war
var life
var street := []
var civilians := []
var pending := []
var dead_view := MeshInstance3D.new()

func quota(count):
	return roundi(count*0.30)

func spawn_slot(i,j,member):
	var route = life.paths[i]
	var color = life.world.COLORS[life.world.gang(i)] if member else Color(["ca9c84","889bbc","c3b985","7d8177"][j%4])
	var body = life.appearance(false,color,member)
	life.add_child(body)
	var offset = route.get_baked_length()*fposmod(0.618034*(j+1)+0.211*i,1.0)
	body.position = route.sample_baked(offset)
	if body.position.distance_to(life.world.START)<7:
		offset = fposmod(offset+15,route.get_baked_length())
		body.position = route.sample_baked(offset)
	life.walkers.append({"body":body,"path":route,"offset":offset,"block":i,"member":member,
		"title":life.NAMES[(j*3+i)%life.NAMES.size()]+" B"+str(i+1)+"-"+str(j),"coat":color,"pace":1.55*(1 if j%2 else -1),
		"wait":0.0,"left":23.0,"met":false,"anchor":false})

func populate(sim):
	life = sim
	life.add_child(dead_view)
	dead_view.hide()
	for i in life.world.blocks.size():
		# The street simulation requires two guards and four civilian slots.
		var count = life.world.geo.street_count(i)
		totals.append(count)
		quotas.append(quota(count))
		civilians.append([])
		for j in range(2,quota(count)):
			spawn_slot(i,j,true)
		# Only a portion of civilians are outdoors at once.
		for j in range(4,ceili(count*0.22)):
			spawn_slot(i,40+j,false)
	for idx in life.walkers.size():
		var npc = life.walkers[idx]
		npc.slot = idx
		npc.home_id = npc.block
		npc.hp = 60.0 if npc.member else 30.0
		npc.ready = 0.0
		if not npc.member:
			npc.title = life.NAMES[(idx*13)%life.NAMES.size()]+" C"+str(idx)
			civilians[npc.block].append(npc)

func identity():
	next_id += 1
	return life.NAMES[next_id%life.NAMES.size()]+" "+str(next_id)

func refresh_civilian(n):
	n.title = identity()
	n.hp = 30.0
	n.met = false
	n.offset = fposmod(n.offset+83,n.path.get_baked_length())
	n.body.hide()
	n.ready = 0.5
	pending.append(n)
	n.detour = []
	n.wait = 2
	arrivals += 1

func civilian_hit(n,amount,impulse,personal=true,shooter=null):
	if not n.body.visible or n.member:
		return
	if amount<=0 or n.hp<=0:
		return
	n.hp -= amount
	if personal or shooter!=null:
		war.org.score_hit(null if personal else shooter,true,n.hp<=0)
	if n.hp>0:
		return
	war.city.impact.ragdoll(n.body.position,n.body,impulse,6)
	civilian_losses += 1
	var penalty = war.org.KILL_PENALTY
	if personal:
		war.org.record(n.title+" killed on #%d. Reputation %d." % [n.block+1,penalty])
		life.say("Civilian killed   •   %d reputation" % penalty)
	elif shooter!=null:
		war.org.record("%s killed civilian %s. Reputation %d." % [shooter.title,n.title,penalty],shooter)
	else:
		war.org.record(n.title+" killed in crossfire on #%d." % [n.block+1])
	refresh_civilian(n)
	war.dirty = true

func record_departure(old):
	if war.ground:
		war.start.depart(old)
	old.body = dead_view
	old.role = "dead" if old.hp<=0 else "retired"
	archive.push_front({"reputation":old.reputation,"reckless":old.reckless,"title":old.title,"rank":old.rank,"team":old.team,"history":old.history,"role":old.role,
		"block":old.block,"home_id":old.home_id,"friend":old.friend,"loyalty":old.loyalty,"leadership":old.leadership,"ambition":old.ambition,
		"grudge":old.grudge,"wins":old.wins,"trust":old.trust})

func replace_member(old,g,block,delay=TRAINING):
	# Preserve the fallen person's record while reusing the physical actor slot.
	var donor = null
	for person in civilians[block]:
		if person.down<=0 and person.body.visible and offscreen(person.body.position):
			donor = person
			break
	var title = identity()
	if donor!=null:
		title = donor.title
		refresh_civilian(donor)
	else:
		arrivals += 1
	var n = old.duplicate()
	var idx = old.slot
	if old.role!="vacant":
		record_departure(old)
	n.title = title
	n.team = g
	n.rank = 0
	n.hp = 60.0
	n.timer = 0.0
	n.ready = delay
	n.down = 0.0
	n.grace = 0.0
	n.trust = 0
	n.served = false
	n.met = false
	n.wins = 0
	n.erase("errand")
	war.org.start_reputation(n)
	n.anchor = false
	n.wait = 0
	n.detour = []
	n.search = []
	n.search_in = 0.0
	n.grudge = ""
	n.ambition = 25+(next_id*37)%75
	n.loyalty = 30+(next_id*29)%66
	n.leadership = 20+(next_id*43)%81
	n.friend = war.city.GANGS[g]
	n.history = ["Recruited from block #%d." % (block+1)]
	n.role = "training" if delay>0 else "patrol"
	n.home_id = block
	n.safe_in = 0.0
	n.route = []
	n.chain = []
	n.block = block
	n.path = life.paths[block]
	n.offset = n.path.get_baked_length()*fposmod(next_id*0.618034,1.0)
	n.body.position = n.path.sample_baked(n.offset)
	n.body.visible = delay<=0
	war.org.recolor(n)
	life.walkers[idx] = n
	war.roster[old.index] = n
	if delay>0:
		pending.append(n)

func offscreen(p):
	var camera = war.city.camera
	if camera.is_position_behind(p):
		return true
	var rect = camera.get_viewport().get_visible_rect().grow(36)
	return not rect.has_point(camera.unproject_position(p)) and not rect.has_point(camera.unproject_position(p+Vector3.UP*2.5))

func arrive(n):
	if war.fronts.battles.has(n.block):
		return false
	var nav = war.fronts.nav
	var goal = n.path.sample_baked(n.offset)
	var adj = war.city.CITY.blocks[n.block].adj
	var options = []
	for j in adj:
		if war.fronts.battles.has(j):
			continue
		# Use the neutral curb lane if the neighboring sidewalk is hostile.
		var path = life.cars[j*2].path if n.member and war.city.gang(j)!=n.team else life.paths[j]
		for k in 10:
			var start = path.sample_baked(path.get_baked_length()*fposmod(n.slot*0.618034+k*0.1,1.0))
			if offscreen(start) and war.fronts.territory(start) in [j,-1]:
				options.append(start)
	options.sort_custom(func(a,b):return a.distance_squared_to(goal)<b.distance_squared_to(goal))
	for start in options.slice(0,5):
		var route = nav.path(start,goal)
		if route.is_empty() or route.back().distance_to(goal)>0.2:
			continue
		var blocked = false
		var last = start
		for waypoint in route:
			for i in war.fronts.battles:
				for poly in war.fronts.lots[i]:
					if not Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([Vector2(last.x,last.z),Vector2(waypoint.x,waypoint.z)]),poly).is_empty():
						blocked = true
			last = waypoint
		if blocked:
			continue
		n.body.position = start
		n.detour = route
		n.wait = 0.0
		n.ready = 0.0
		if n.member:
			n.role = "patrol"
			if war.ground:
				war.org.fill(n.team)
		n.body.show()
		return true
	return false

func tick(dt):
	if war.live_caps:
		hire_in -= dt
		if hire_in<=0:
			enroll()
			hire_in = 6.0
	var budget = 2
	for n in pending.duplicate():
		if n.member and n.role!="training":
			pending.erase(n)
			continue
		if n.member and war.projects.building(n.home_id):
			continue
		n.ready = maxf(0.001,n.ready-dt)
		if n.ready>0.001 or budget<=0:
			continue
		budget -= 1
		if arrive(n):
			pending.erase(n)
		else:
			n.ready = 0.8

func pack():
	var slots = []
	for n in life.walkers:
		slots.append([n.title,n.ready])
	return {"hire_in":hire_in,"slots":slots,"serial":next_id,"losses":civilian_losses,"arrivals":arrivals,"archive":archive}

func unpack(data):
	if data.is_empty():
		return
	hire_in = data.hire_in
	next_id = int(data.serial)
	civilian_losses = int(data.losses)
	arrivals = int(data.arrivals)
	archive = data.archive
	for n in life.walkers:
		var row = data.slots[n.slot]
		n.title = row[0]
		n.ready = row[1]
		if n.ready>0:
			pending.append(n)
			if n.member:
				n.role = "training"
			n.body.hide()

# Enrollment is counted by origin, even while a survivor is deployed abroad.
# Allocate the fractional remainder once per faction, then by largest fraction.
func update_capacity():
	var grouped = {}
	var fractions = []
	for i in totals.size():
		var g = war.city.gang(i)
		var pct = 0 if g==war.start.NEUTRAL else war.influence.coverage(g)[i].percent
		if war.projects.building(i):
			pct = 0
		var raw = totals[i]*pct*(15 if war.deployment.frontline(i) else 30)
		quotas[i] = floori(raw/10000.0)
		fractions.append(raw%10000)
		if not grouped.has(g):
			grouped[g] = []
		grouped[g].append(i)
	for group in grouped.values():
		var remainder = 0
		for i in group:
			remainder += fractions[i]
		group.sort_custom(func(a,b):return fractions[a]>fractions[b] or (fractions[a]==fractions[b] and a<b))
		for j in roundi(remainder/10000.0):
			quotas[group[j]] += 1

	if war.ground:
		for i in war.deployment.bases:
			if war.deployment.bases[i]=="HQ" and war.city.owners.count(war.city.gang(i))==1:
				quotas[i] = mini(quotas[i],war.start.OPENING)

func opening_strength(controller):
	war = controller
	update_capacity()
	var free = quotas.duplicate()
	for n in war.roster:
		if free[n.home_id]>0:
			free[n.home_id] -= 1
		else:
			n.role = "vacant"
			n.body.hide()

func vacancy(n):
	# Leave historic battle lists pointing at the old identity.
	var empty = n.duplicate()
	record_departure(n)
	empty.role = "vacant"
	empty.ready = 0.0
	empty.down = 0.0
	empty.body.hide()
	life.walkers[n.slot] = empty
	war.roster[n.index] = empty

func enroll():
	update_capacity()
	var open = quotas.duplicate()
	var free = []
	if war.ground and war.city.gang(war.start.player_home)==war.org.team:
		open[war.start.player_home] -= 1
	for n in war.roster:
		if n.role=="vacant":
			free.append(n)
		elif war.org.active(n):
			open[n.home_id] -= 1
	if free.is_empty():
		return
	var options = []
	for i in open.size():
		if open[i]>0 and not war.fronts.battles.has(i) and war.deployment.bases.get(i)!="Construction":
			options.append(i)
	options.sort_custom(func(a,b):return open[a]>open[b])
	var used = {}
	for i in options:
		var g = war.city.gang(i)
		if used.has(g):
			continue
		used[g] = true
		if war.ground and not war.start.hiring(g,open[i]):
			continue
		replace_member(free.pop_back(),g,i)
		war.dirty = true
		if free.is_empty():
			return
