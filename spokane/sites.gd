extends RefCounted

# Timers advance only through war.tick. A record identifies the converted
# building for its entire lifetime, including after construction.
const BUILD = 180.0
const COOLDOWN = 300.0
const SECURE = 120.0
var war
var city
var sites = {}
var markers = {}
var cooldowns = {}
var securing = {}
var plan_in = 45.0
var news = []
var defeated = []
var checkpoint = 10.0

func setup(controller):
	war = controller
	city = war.city

# Existing headquarters occupy an address without changing opening density.
func headquarters(i):
	war.deployment.bases[i] = "HQ"
	var ids = city.geo.by_block[i]
	if ids.is_empty():
		return
	var id = ids[0]
	for candidate in ids:
		if city.geo.buildings[candidate].floor_area>city.geo.buildings[id].floor_area:
			id = candidate
	if war.ground:
		id = war.start.address(city.geo,i)[0]
		war.start.open_site(i)
	sites[i] = {"team":city.gang(i),"building":id,"left":0.0}
	mark(i)

func notify(i,line):
	news.push_front([i,line])
	news.resize(mini(6,news.size()))
	announce(war.org.team,line)

func succeed(team,lost):
	var best = -1
	var highest = -1
	var strength = -1
	var rows = war.deployment.stats()
	for i in sites:
		if city.gang(i)!=team or war.deployment.bases.get(i)!="Clubhouse":
			continue
		var field = war.influence.calculate(city.CITY.blocks,city.owners,{i:"HQ"},team)
		var score = 0
		for j in field.size():
			if city.gang(j)==team:
				score += war.life.pop.totals[j]*field[j].percent
		if score>highest or (score==highest and (rows[i].present>strength or (rows[i].present==strength and i<best))):
			best = i
			highest = score
			strength = rows[i].present
	if best<0:
		eliminate(team,lost)
		return
	war.deployment.bases[best] = "HQ"
	if war.deployment.targets.has(best):
		war.deployment.targets[best] = maxi(8,war.deployment.targets[best])
	city.geo.convert(sites[best].building,"HQ")
	mark(best)
	if team==war.org.team:
		war.org.home = best
		if war.ground:
			war.start.player_home = best
	war.deployment.review_in = 0
	notify(best,"%s HQ moved to #%d" % [city.GANGS[team],best+1])

# Resolve abandoned blocks in waves from the surviving borders. Preserve
# the captured block for its victor without handing them the entire gang.
func eliminate(team,lost):
	defeated.append(team)
	var ai = war.fronts
	for i in ai.battles.keys():
		var f = ai.battles[i]
		if team in [f.attack,f.owner]:
			ai.battles.erase(i)
			for n in f.units:
				ai.stand_down(n)
	if ai.incidents.has(team):
		ai.end_incident(team)
	for n in war.org.members(team):
		war.squad.erase(n)
		war.deployment.moving.erase(n)
		war.life.pop.pending.erase(n)
		war.life.pop.vacancy(n)
	cooldowns.erase(team)
	while city.owners.has(team):
		var wave = {}
		for i in city.owners.size():
			if city.gang(i)!=team:
				continue
			for j in city.CITY.blocks[i].adj:
				if city.gang(j)!=team:
					wave[i] = city.gang(j)
					break
		if wave.is_empty():
			wave[city.owners.find(team)] = city.gang(lost)
		for i in wave:
			city.owners[i] = wave[i]
			war.deployment.changed(i)
			captured(i)
	notify(lost,"%s eliminated at #%d" % [city.GANGS[team],lost+1])

func build_status(i):
	return "DeadDrop en route" if sites[i].has("shipment") else clock(sites[i].left)

static func clock(seconds):
	var t = ceili(seconds)
	return "%d:%02d" % [t/60,t%60]

func active(team):
	for i in sites:
		if sites[i].team==team and sites[i].left>0:
			return i
	return -1

func building(i):
	return sites.has(i) and sites[i].left>0

func cost(id,factory):
	if not war.ground:
		return 0
	if not factory:
		return 100000
	var area = city.geo.buildings[id].floor_area
	return 50000 if area<500 else 150000 if area<1500 else 400000

func reason(team,i):
	if not war.live_caps:
		return "Choose Influence to build"
	if i<0 or i>=city.blocks.size() or city.gang(i)!=team:
		return "Requires friendly control"
	if war.ground and war.start.factories.has(i):
		return "Factory operating"
	if war.deployment.bases.has(i):
		return "Block already has a base"
	if city.geo.by_block[i].is_empty():
		return "No mapped building here"
	if war.fronts.battles.has(i):
		return "Block contested"
	if securing.has(i):
		return "Securing block   "+clock(securing[i])
	if not war.influence.reaches(team,i):
		return "Outside friendly influence"
	var current = active(team)
	if current>=0:
		return "Building #%d   %s" % [current+1,build_status(current)]
	if cooldowns.has(team):
		return "Next project in "+clock(cooldowns[team])
	return ""

func new_total(i,id):
	var remaining = city.geo.housing(i)-city.geo.buildings[id].capacity
	return clampi(remaining,0,city.geo.street_count(i))

func sync_population(i):
	war.life.pop.totals[i] = mini(city.geo.street_count(i),city.geo.housing(i))
	war.life.pop.update_capacity()

func announce(team,line):
	war.org.record(line)
	if team==war.org.team:
		war.life.say(line)
	war.dirty = true

func begin(team,i,id,factory=false,automatic=false):
	if reason(team,i)!="" or not city.geo.by_block[i].has(id):
		return false
	var b = city.geo.buildings[id]
	if city.geo.conversions.has(b.id):
		return false
	if factory and not war.ground:
		return false
	var price = cost(id,factory)
	if war.ground:
		if not automatic and (team!=war.org.team or not war.start.may_order(i,true)):
			return false
		if war.start.treasury.get(team,0)<price:
			return false
		war.start.treasury[team] -= price

	sites[i] = {"building":id,"team":team,"left":BUILD,"factory":factory}
	if war.ground:
		var hq = war.start.base_for(team)
		var freight = war.start.q.freight
		if hq<0 or not freight.dispatch(team,hq,i,price):
			war.start.treasury[team] += price
			sites.erase(i)
			return false
		sites[i].shipment = freight.serial
	city.geo.convert(id,"Construction")
	war.deployment.bases[i] = "Construction"
	sync_population(i)
	mark(i)
	war.deployment.review_in = 0.0
	announce(team,"%s began a %s on #%d. Six defenders requested." % [city.GANGS[team],"factory" if factory else "clubhouse",i+1])
	return true

func captured(i,was_hq=false):
	if war.ground:
		war.start.q.captured(i,was_hq)
		war.start.lost(i)
	if war.live_caps:
		securing[i] = SECURE
	if sites.has(i):
		var site = sites[i]
		city.geo.convert(site.building,"")
		unmark(i)
		sites.erase(i)
		if war.live_caps:
			sync_population(i)
		if was_hq:
			return
		announce(site.team,"%s lost %s on #%d." % [city.GANGS[site.team],"construction" if site.left>0 else "a clubhouse",i+1])
	war.dirty = true

func cancel_shipment(i):
	unmark(i)
	city.geo.convert(sites[i].building,"")
	sites.erase(i)
	war.deployment.bases.erase(i)
	sync_population(i)
	notify(i,"Contract payment lost on the way to #%d" % (i+1))

func abandon(i):
	var g = war.org.team
	if not war.ground or city.gang(i)!=g or not war.start.may_order(i,true) or war.fronts.battles.has(i):
		return false
	if building(i):
		unmark(i)
		city.geo.convert(sites[i].building,"")
		sites.erase(i)
		war.deployment.bases.erase(i)
		sync_population(i)
	elif war.start.factories.has(i) and war.start.factories.values().filter(func(f):return f.team==g).size()>1:
		war.start.lost(i)
	else:
		return false
	announce(g,"Housing restored on #%d." % (i+1))
	return true

func complete(i):
	var site = sites[i]
	site.left = 0.0
	if site.get("factory",false):
		unmark(i)
		sites.erase(i)
		war.deployment.bases.erase(i)
		city.geo.convert(site.building,"Factory")
		war.start.factories[i] = {"id":site.building,"team":site.team,"stock":0,"progress":0.0}
		war.start.mark(i)
		cooldowns[site.team] = COOLDOWN
		sync_population(i)
		notify(i,"%s opened a factory on #%d." % [city.GANGS[site.team],i+1])
		return
	war.deployment.bases[i] = "Clubhouse"
	if war.ground:
		war.start.q.open(i)
	city.geo.convert(site.building,"Clubhouse")
	mark(i)
	cooldowns[site.team] = COOLDOWN
	sync_population(i)
	notify(i,"%s completed a clubhouse on #%d." % [city.GANGS[site.team],i+1])

func tick(dt):
	if not war.live_caps:
		return
	for g in cooldowns.keys():
		cooldowns[g] -= dt
		if cooldowns[g]<=0:
			cooldowns.erase(g)
			war.dirty = true
	for i in securing.keys():
		if not war.fronts.battles.has(i):
			securing[i] -= dt
			if securing[i]<=0:
				securing.erase(i)
				war.dirty = true
	for i in sites.keys():
		if not sites.has(i):
			continue
		var site = sites[i]
		if city.gang(i)!=site.team:
			war.org.clear_post(i,site.team)
		elif site.left>0 and not site.has("shipment"):
			site.left -= dt
			if site.left<=0.00001:
				complete(i)
	checkpoint -= dt
	if checkpoint<=0:
		checkpoint = 10.0
		if not cooldowns.is_empty() or not securing.is_empty() or war.deployment.bases.values().has("Construction"):
			war.dirty = true
	if war.fronts.planning:
		plan_in -= dt
		if plan_in<=0:
			plan_in = 30.0
			for team in city.GANGS.size():
				if (team!=war.org.team or (war.ground and war.org.player_rank<3)) and team!=war.start.NEUTRAL and city.owners.has(team):
					plan(team)

# Limited site selection for rival gangs. Compare the recruit capacity
# unlocked by each location against the housing lost at that address.
func plan(team):
	if active(team)>=0 or cooldowns.has(team):
		return
	var factory = false
	var budget = war.start.treasury.get(team,0)
	var rebuilding = false
	if war.ground:
		var plants = war.start.factories.values().filter(func(f):return f.team==team)
		rebuilding = plants.is_empty()
		factory = rebuilding or (plants.all(func(f):return f.stock<5) and war.org.members(team).size()>=15*plants.size())
		if not rebuilding and budget<(75000 if factory else 125000):
			return
	var live = war.influence.coverage(team)
	var best = -INF
	var choice = -1
	var site = -1
	var rows = war.deployment.stats()
	for i in city.blocks.size():
		if reason(team,i)!="":
			continue
		if not rebuilding and rows[i].assigned+war.deployment.available(i,rows)<6:
			continue
		var forecast = war.influence.forecast(team,i)
		var gain = 0.0
		for j in city.blocks.size():
			if city.gang(j)==team:
				gain += war.life.pop.totals[j]*(forecast[j].percent-live[j].percent)*(0.0015 if war.deployment.frontline(j) else 0.003)
		for id in city.geo.by_block[i]:
			var loss = war.life.pop.totals[i]-new_total(i,id)
			if war.ground and cost(id,factory)>budget:
				continue
			var score = gain-loss*(0.15 if war.deployment.frontline(i) else 0.30)
			if factory:
				score = live[i].percent*clampf(city.geo.buildings[id].floor_area/600.0,0.2,2.0)-loss-cost(id,true)/10000.0
			if score>best:
				best = score
				choice = i
				site = id
	var backup = sites.keys().any(func(i):return sites[i].team==team and war.deployment.bases.get(i)=="Clubhouse")
	if choice>=0 and (factory or best>0 or not backup):
		begin(team,choice,site,factory,true)

func pack():
	return {"defeated":defeated,"news":news,"records":sites,"cooldowns":cooldowns,"securing":securing,"plan":plan_in}

func restore(data):
	for i in markers.keys():
		unmark(i)
	sites.clear()
	defeated = data.defeated.map(func(g):return int(g))
	news = data.news
	plan_in = data.plan
	for k in data.cooldowns:
		cooldowns[int(k)] = data.cooldowns[k]
	for k in data.securing:
		securing[int(k)] = data.securing[k]
	for k in data.records:
		var r = data.records[k]
		var i = int(k)
		sites[i] = {"building":int(r.building),"team":int(r.team),"left":r.left,"factory":r.get("factory",false)}
		if r.has("shipment"):
			sites[i].shipment = int(r.shipment)
		mark(i)
		war.life.pop.totals[i] = mini(city.geo.street_count(i),city.geo.housing(i))

# Match the existing roof perimeter. Keep the mesh outside saved state
# and hide it with the building during camera occlusion.
func mark(i):
	unmark(i)
	var site = sites[i]
	var id = site.building
	var poly = city.occlusion.footprints[id]
	var h = city.occlusion.heights[id]+0.13
	var root = MeshInstance3D.new()
	var surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hq = war.deployment.bases.get(i)=="HQ"
	var tint = Color("ffe38a") if hq else Color("ffca45") if building(i) else city.COLORS[site.team]
	for j in poly.size():
		var a = city.v(poly[j-1],h)
		var b = city.v(poly[j],h)
		var side = (b-a).normalized().cross(Vector3.UP)*0.38
		var count = maxi(1,ceili(a.distance_to(b)/2.2)) if building(i) else 1
		for k in count:
			var left = a.lerp(b,float(k)/count)
			var right = a.lerp(b,(k+(0.70 if building(i) else 1.0))/count)
			for p in [left-side,left+side,right+side,left-side,right+side,right-side]:
				surface.add_vertex(p)
	root.mesh = surface.commit()
	var color = StandardMaterial3D.new()
	color.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	color.cull_mode = BaseMaterial3D.CULL_DISABLED
	color.albedo_color = tint
	root.material_override = color
	root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	city.add_child(root)
	markers[i] = root
	var tag = Label3D.new()
	tag.text = (" HQ " if hq else " BUILDING " if building(i) else " CLUBHOUSE ")+"#%d " % (i+1)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = tint
	tag.font_size = 36
	tag.outline_size = 14
	tag.pixel_size = 0.038
	tag.position = city.v(city.occlusion.bounds[id].get_center(),h+2.5)
	root.add_child(tag)

func unmark(i):
	if markers.has(i):
		markers[i].hide()
		markers[i].queue_free()
		markers.erase(i)

func visibility():
	for i in markers:
		markers[i].visible = not city.occlusion.fading.has(sites[i].building)
