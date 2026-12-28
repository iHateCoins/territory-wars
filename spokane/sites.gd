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
var checkpoint = 10.0

func setup(controller):
	war = controller
	city = war.city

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

func reason(team,i):
	if not war.live_caps:
		return "Choose Influence to build"
	if i<0 or i>=city.blocks.size() or city.gang(i)!=team:
		return "Requires friendly control"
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
		return "Building #%d   %s" % [current+1,clock(sites[current].left)]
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

func begin(team,i,id):
	if reason(team,i)!="" or not city.geo.by_block[i].has(id):
		return false
	var b = city.geo.buildings[id]
	if city.geo.conversions.has(b.id):
		return false
	sites[i] = {"building":id,"team":team,"left":BUILD}
	city.geo.convert(id,"Construction")
	war.deployment.bases[i] = "Construction"
	sync_population(i)
	mark(i)
	war.deployment.review_in = 0.0
	announce(team,"%s began a clubhouse on #%d. Six defenders requested." % [city.GANGS[team],i+1])
	return true

func captured(i):
	if not war.live_caps:
		return
	securing[i] = SECURE
	if sites.has(i):
		var site = sites[i]
		city.geo.convert(site.building,"")
		unmark(i)
		sites.erase(i)
		sync_population(i)
		announce(site.team,"%s lost %s on #%d." % [city.GANGS[site.team],"construction" if site.left>0 else "a clubhouse",i+1])
	war.dirty = true

func complete(i):
	var site = sites[i]
	site.left = 0.0
	war.deployment.bases[i] = "Clubhouse"
	city.geo.convert(site.building,"Clubhouse")
	mark(i)
	cooldowns[site.team] = COOLDOWN
	sync_population(i)
	announce(site.team,"%s completed a clubhouse on #%d." % [city.GANGS[site.team],i+1])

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
		var site = sites[i]
		if city.gang(i)!=site.team:
			war.deployment.changed(i)
			captured(i)
		elif site.left>0:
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
				if team!=war.org.team and city.owners.has(team):
					plan(team)

# Limited site selection for rival gangs. Compare the recruit capacity
# unlocked by each location against the housing lost at that address.
func plan(team):
	if active(team)>=0 or cooldowns.has(team):
		return
	var live = war.influence.coverage(team)
	var best = -INF
	var choice = -1
	var site = -1
	var rows = war.deployment.stats()
	for i in city.blocks.size():
		if reason(team,i)!="":
			continue
		if rows[i].assigned+war.deployment.available(i,rows)<6:
			continue
		var forecast = war.influence.forecast(team,i)
		var gain = 0.0
		for j in city.blocks.size():
			if city.gang(j)==team:
				gain += war.life.pop.totals[j]*(forecast[j].percent-live[j].percent)*(0.0015 if war.deployment.frontline(j) else 0.003)
		for id in city.geo.by_block[i]:
			var loss = war.life.pop.totals[i]-new_total(i,id)
			var score = gain-loss*(0.15 if war.deployment.frontline(i) else 0.30)
			if score>best:
				best = score
				choice = i
				site = id
	var backup = sites.values().any(func(s):return s.team==team)
	if choice>=0 and (best>0 or not backup):
		begin(team,choice,site)

func pack():
	return {"records":sites,"cooldowns":cooldowns,"securing":securing,"plan":plan_in}

func restore(data):
	plan_in = data.plan
	for k in data.cooldowns:
		cooldowns[int(k)] = data.cooldowns[k]
	for k in data.securing:
		securing[int(k)] = data.securing[k]
	for k in data.records:
		var r = data.records[k]
		var i = int(k)
		sites[i] = {"building":int(r.building),"team":int(r.team),"left":r.left}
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
	var tint = Color("ffca45") if building(i) else city.COLORS[site.team]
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
	tag.text = (" BUILDING " if building(i) else " CLUBHOUSE ")+"#%d " % (i+1)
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
