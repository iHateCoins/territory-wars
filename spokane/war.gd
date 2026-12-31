extends Control

# Street roster entries are the source of truth. A fighter keeps its identity
# even when it leaves its own patrol route to reinforce another block.
const SAVE = "user://territory_auto.json"
const FORMAT = 11
var live_caps = false
var ground = false
var start = preload("ground_up.gd").new()
const Geography = preload("geography.gd")
var initial = null
var fresh = false
var restored = false
var org = preload("organization.gd").new()
var city
var life
var roster := []
const OCCUPANT_MISS = [70,64,44,35]
const CREW_LIMIT = 3
var penetration_rng = RandomNumberGenerator.new()
var squad := []
var rivals := []
var fallen := []
var gunfire = preload("gunfire.gd").new()
var shots := []
var impacts = preload("bullet_impacts.gd").new()
var hp := 100.0
var cooldown := 0.0
var projects = preload("sites.gd").new()
var influence = preload("influence.gd").new()
var deployment = preload("deployment.gd").new()
var fronts = preload("fronts.gd").new()
var respect := 0.0
var recruit := false
var save_path := SAVE
var save_error := false
var dirty := false
var write_in := 0.0
var refresh_in := 0.0

func setup(world):
	world.add_child(gunfire)
	world.add_child(impacts)
	impacts.fade = world.occlusion.pixels
	city = world
	life = city.life
	life.pop.war = self
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not fresh and initial==null:
		initial = read_slot(save_path,city.profile)
	var initial_equipped = initial!=null and initial.get("ground")!=null and initial.ground.wallet.has("kit")
	if initial!=null:
		ground = initial.get("ground")!=null
		live_caps = initial.live_caps
	if ground:
		live_caps = true
		start.setup(self)
		start.q = preload("quartermaster.gd").new()
		start.q.setup(self)
	for npc in life.walkers:
		if npc.member:
			npc.team = city.gang(npc.block)
			npc.hp = 60.0
			npc.timer = 0.0
			npc.role = "patrol"
			roster.append(npc)
	add_child(fronts)
	fronts.setup(self)
	influence.city = city
	deployment.setup(self)
	projects.setup(self)
	for i in deployment.bases:
		projects.headquarters(i)
	if ground:
		start.seed()
	elif live_caps:
		life.pop.opening_strength(self)
	add_child(org)
	org.setup(self)
	if not fresh:
		restore()
	for g in city.GANGS.size():
		org.fill(g,false)
	if ground:
		if not restored or not initial_equipped:
			start.issue_initial()
		for i in deployment.bases:
			if deployment.bases[i] in ["HQ","Clubhouse"]:
				start.q.open(i,deployment.bases[i]=="HQ")
		start.weapons()
		start.staff()
	if not restored and (org.team!=0 or city.gang(city.geo.start_block)!=org.team or fronts.battles.has(city.geo.start_block)):
		reset_player()

var writer = Thread.new()

func finish_write():
	if writer.is_started():
		save_error = not writer.wait_to_finish()
		if save_error:
			dirty = true

func _exit_tree():
	finish_write()
	if dirty and is_instance_valid(org) and is_instance_valid(fronts):
		save_state()

func snapshot():
	var posts = {}
	var locations = {}
	var companions = []
	for npc in roster:
		posts[npc.title] = npc.block
		var p = npc.body.position
		locations[npc.title] = [npc.home_id,p.x,p.z,npc.hp,npc.role,npc.get("safe_in",0.0)]
		if npc.role=="crew":
			companions.append(npc.title)
	var pos = city.player.position
	var car = life.cars.find(life.riding)
	var person = [pos.x,pos.z,hp,city.zoom,car,life.riding.body.rotation.y if car>=0 else 0.0]
	return {"ground":start.pack() if ground else null,"live_caps":live_caps,"format":FORMAT,"map":Geography.signature(city.profile),"player":person,"disabled_cars":life.disabled_cars(),
		"projects":projects.pack(),"deployment":deployment.pack(),"locations":locations,"properties":city.geo.conversions,"saved":Time.get_unix_time_from_system(),
		"population":life.pop.pack(),"org":org.pack(),"owners":city.owners,"fallen":fallen,"respect":respect,
		"posts":posts,"crew":companions,"fronts":fronts.pack()}

static func write_snapshot(path,data):
	var temp = path+".tmp"
	var file = FileAccess.open(temp,FileAccess.WRITE)
	if file==null:
		return false
	file.store_string(JSON.stringify(data))
	file.flush()
	var ok = file.get_error()==OK
	file.close()
	return ok and DirAccess.rename_absolute(temp,path)==OK

func save_state(background=false):
	if background and writer.is_alive():
		return
	finish_write()
	dirty = false
	if save_path.is_empty():
		return
	var data = snapshot()
	# Only private value data crosses the thread boundary.
	if background and writer.start(write_snapshot.bind(save_path,data.duplicate(true)))==OK:
		return
	save_error = not write_snapshot(save_path,data)
	dirty = save_error

static func read_slot(path,profile):
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	var parser = JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path))!=OK:
		return null
	var data = parser.data
	if typeof(data)!=TYPE_DICTIONARY or data.get("format")!=FORMAT:
		return null
	var key = data.get("map")
	if not key is Array or key.size()!=3 or key[0]!=profile.id or key[1]!=profile.version or key[2]!=profile.seed:
		return null
	for field in ["org","fronts","posts","population","properties","deployment","locations","projects"]:
		if not data.get(field) is Dictionary:
			return null
	for field in ["owners","crew","fallen","player"]:
		if not data.get(field) is Array:
			return null
	if not data.get("disabled_cars",[]) is Array:
		return null
	for row in data.get("disabled_cars",[]):
		if not row is Array or row.size()!=4:
			return null
		for value in row:
			if typeof(value) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(value):
				return null
	if data.owners.size()!=profile.data.blocks.size() or data.player.size()!=6 or not data.has("respect"):
		return null
	if not data.org.has_all(["rank","team","names","people","events","grievances","home","conflicts","next_split"]):
		return null
	if not data.org.names is Array or not data.org.people is Dictionary:
		return null
	if data.get("ground")!=null:
		var mode = data.ground
		if not mode is Dictionary or not mode.has_all(["factories","treasury","ledger","blocks","wallet","accounts","reserves","customers","elapsed","home"]):
			return null
		if not mode.wallet is Dictionary or not mode.wallet.has_all(["goods","cash","earned"]) or not mode.factories is Dictionary:
			return null
		for key_name in mode.factories:
			var ix = int(key_name)
			var f = mode.factories[key_name]
			if ix<0 or ix>=data.owners.size() or not f is Dictionary or not f.has_all(["id","team","stock","progress"]):
				return null
			if f.team!=data.owners[ix] or f.id<0 or f.id>=profile.data.buildings.size():
				return null
	if not data.has("live_caps") or not data.population.has_all(["hire_in","slots","serial","losses","arrivals","archive"]) or not data.fronts.has_all(["plan","reserve","rest","losses","fights"]):
		return null
	if not data.population.slots is Array or not data.fronts.fights is Array:
		return null
	for row in data.population.slots:
		if not row is Array or row.size()!=2 or not row[0] is String:
			return null
	for value in data.player+data.owners+data.posts.values():
		if not (value is float or value is int):
			return null
	for owner in data.owners:
		if owner<0 or owner>=data.org.names.size():
			return null
	if not data.projects.has_all(["defeated","news","records","cooldowns","securing","plan"]):
		return null
	for site_key in data.projects.records:
		var r = data.projects.records[site_key]
		if not r is Dictionary or not r.has_all(["building","team","left"]):
			return null
		if int(site_key)<0 or int(site_key)>=data.owners.size() or r.team!=data.owners[int(site_key)] or r.building<0 or r.building>=profile.data.buildings.size():
			return null
	if not data.deployment.has_all(["bases","targets","orders"]):
		return null
	for title in data.posts:
		var row = data.locations.get(title)
		if not row is Array or row.size()!=6 or row[0]<0 or row[0]>=data.owners.size():
			return null
	for post in data.posts.values():
		if post<0 or post>=data.owners.size():
			return null
	return data

func restore():
	var data = initial
	initial = null
	if data==null or data.population.slots.size()!=life.walkers.size():
		return
	restored = true
	live_caps = data.live_caps
	city.geo.conversions = data.properties
	life.restore_disabled(data.get("disabled_cars",[]))
	var p = data.player
	city.player.position = city.geo.clamp_point(Vector3(p[0],0,p[1]))
	hp = p[2]
	city.zoom = p[3]
	if p[4]>=0 and p[4]<life.cars.size():
		life.riding = life.cars[int(p[4])]
		life.riding.body.position = city.player.position
		life.riding.body.rotation.y = p[5]
		city.player.hide()
		city.player.collision_mask = 0
		city.player.collision_layer = 0
	for i in city.owners.size():
		city.owners[i] = int(data.owners[i])
	life.pop.unpack(data.get("population",{}))
	respect = float(data.respect)
	org.unpack(data.get("org",{}))
	fallen = data.fallen
	for npc in roster:
		var loc = data.locations[npc.title]
		npc.home_id = int(loc[0])
		npc.body.position = Vector3(loc[1],0,loc[2])
		npc.hp = loc[3]
		npc.safe_in = loc[5]
		if loc[4] in ["retired","vacant"]:
			npc.role = loc[4]
			npc.body.hide()
			continue
		if npc.title in fallen:
			npc.role = "dead"
			npc.hp = 0
			npc.body.hide()
			life.pop.replace_member(npc,city.gang(npc.block),npc.block)
		else:
			var post = int(data.get("posts",{}).get(npc.title,npc.block))
			if ground and npc.ready<=0:
				npc.body.show()
			patrol(npc,post)
			if npc.title in data.get("crew",[]):
				npc.role = "crew"
				npc.body.position = city.player.position+Vector3(2+squad.size(),0,0)
				squad.append(npc)
			elif city.gang(npc.block)!=npc.team:
				relocate(npc)

	deployment.restore(data.deployment)
	projects.restore(data.projects)
	if ground:
		start.restore(data.ground)
	if live_caps:
		life.pop.update_capacity()
	fronts.restore(data.get("fronts",{}))

func patrol(npc,i):
	npc.block = i
	npc.detour = []
	npc.path = life.paths[i]
	npc.offset = npc.path.get_closest_offset(npc.body.position)
	if npc.body.visible:
		npc.detour = fronts.nav.path(npc.body.position,npc.path.sample_baked(npc.offset))
	npc.role = "training" if npc.ready>0 else "patrol"
	npc.anchor = false

func relocate(npc):
	var best = -1
	var distance = INF
	for i in city.owners.size():
		if city.gang(i)==npc.team:
			var d = city.v(city.CITY.blocks[i].c).distance_to(npc.body.position)
			if d<distance:
				distance = d
				best = i
	if best>=0:
		patrol(npc,best)
	else:
		npc.role = "retired"
		npc.body.hide()

func border(i):
	if i<0 or city.gang(i)==org.team:
		return false
	if city.owners.count(org.team)==0:
		return true
	for j in city.CITY.blocks[i].adj:
		if city.gang(j)==org.team:
			return not live_caps or influence.reaches(org.team,i)
	return false

func can_enlist(npc):
	if npc==null or npc.role!="patrol" or npc.team!=org.team or npc.rank>org.player_rank or not fronts.standing(npc):
		return false
	if ground and start.protected_post(npc):
		return false
	var guards = 0
	for other in roster:
		if other.block==npc.block and other.team==npc.team and other.role=="patrol" and fronts.standing(other) and fronts.inside(other.body.position,npc.block):
			guards += 1
			if guards>deployment.minimum(npc.block):
				return true
	return false

func available():
	var friend = null
	var dist = 6.0
	for npc in roster:
		if npc.team==org.team and npc.role=="patrol" and npc.down<=0:
			var d = npc.body.position.distance_to(city.player.position)
			if d<dist and can_enlist(npc):
				friend = npc
				dist = d
	return friend

func enlist(npc):
	if squad.size()>=CREW_LIMIT or not can_enlist(npc):
		return
	npc.role = "crew"
	squad.append(npc)
	org.recruited(npc)
	life.say(npc.title+" joined your crew.")
	save_state()

func in_lane(offset,ray):
	var along = offset.dot(ray.normalized())
	return along>0 and along<ray.length() and offset.cross(ray.normalized()).length()<1.35

func crew_goal(n,j,lanes,reserved):
	var pos = city.player.position
	var current = n.body.position
	var here = fronts.territory(pos)
	var best = INF
	var goal = pos
	var facing = city.aim.normalized()
	var side = facing.cross(Vector3.UP)*(1 if j==0 else -1)
	# Staying put is cheap when already in a good spot. Offset the two
	# sampling rings so both followers can find space against the same wall.
	for k in range(-1,24):
		var offset = current-pos if k<0 else Vector3.RIGHT.rotated(Vector3.UP,(k+j*0.35)*TAU/12)*(3.1 if k<12 else 4.6)
		if offset.length()<2.1 or offset.length()>5.3:
			continue
		var point = pos+offset
		if point.x<1 or point.z<1 or point.x>city.geo.size.x-1 or point.z>city.geo.size.y-1:
			continue
		var lot = fronts.territory(point)
		if lot>=0 and lot!=here and city.gang(lot)!=org.team:
			continue
		var score = current.distance_to(point)+absf(offset.length()-3.6)*0.55
		score -= offset.normalized().dot(side)*1.7
		if k<0:
			score -= 0.9
		for ray in lanes:
			if in_lane(offset,ray):
				score += 24
		if in_lane(offset,facing*7):
			score += 14
		for other in reserved:
			if point.distance_to(other)<2.4:
				score += 18
		if score>=best or not fronts.nav.clear(pos,point):
			continue
		best = score
		goal = point
	return goal

func follow(delta):
	if squad.is_empty():
		return
	var pos = city.player.position
	var lanes = []
	for enemy in rivals:
		if fronts.standing(enemy) and clear_line(pos,enemy.body.position):
			lanes.append(enemy.body.position-pos)
	var reserved = []
	for j in squad.size():
		var n = squad[j]
		if n.down>0:
			continue
		var body = n.body
		body.visible = life.riding==null
		if not body.visible:
			body.position = pos
			n.formation_in = 0.0
			continue
		if n.has("sidestep"):
			continue
		n.formation_in = n.get("formation_in",0.0)-delta
		var target_area = fronts.territory(n.get("goal",pos))
		var unsafe = target_area>=0 and city.gang(target_area)!=org.team and not fronts.inside(pos,target_area)
		if n.formation_in<=0 or unsafe or body.position.distance_to(pos)>7:
			n.goal = crew_goal(n,j,lanes,reserved)
			n.formation_in = 0.19+0.03*j
		reserved.append(n.goal)
		var point = n.goal
		if not fronts.nav.clear(body.position,point):
			var route = fronts.nav.path(body.position,point)
			if route.is_empty():
				continue
			point = route[0]
		var dir = point-body.position
		if dir.length()>0.12:
			body.rotation.y = atan2(-dir.x,-dir.z)
			var speed = clampf(4.0+dir.length()*1.6,5,12)
			body.position = body.position.move_toward(point,delta*speed)

func clear_line(a,b,driver=false,mask=3):
	var lift = Vector3.UP*1.3
	var exclude: Array[RID] = [city.player.get_rid()]
	if driver and life.riding!=null:
		exclude.append(life.riding.body.get_rid())
	var ray = PhysicsRayQueryParameters3D.create(a+lift,b+lift,mask,exclude)
	return city.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func launch(origin,direction,power,color,team,personal=false,shooter=null):
	if direction.length_squared()<0.00001:
		return
	if personal:
		city.model.fire(direction)
	elif shooter!=null:
		shooter.body.fire(direction)
	if origin.distance_squared_to(city.player.position)<=14400.0:
		var dir = direction.normalized()
		var actor = city.model if personal else (shooter.body if shooter!=null else null)
		var muzzle = origin+Vector3.UP*1.5+dir*0.84
		if actor!=null:
			muzzle = actor.muzzle_position()
		gunfire.emit_shot(muzzle,dir,personal)
	shots.append({"pos":origin,"dir":direction.normalized(),"speed":46.0,"time":1.55,
		"damage":power,"color":color,"team":team,"personal":personal,"shooter":shooter})

func damage(victim,power,impulse,source=null):
	if ground and source!=null and not source.get("ram",false):
		var bag = start.wallet if victim==null else start.accounts.get(victim.title)
		if bag!=null and bag.kit.vest>0:
			power *= 0.75
	if source!=null and (source.get("personal",false) or source.get("shooter")!=null):
		var health = hp if victim==null else victim.hp
		var team = org.team if victim==null else victim.team
		if health>0 and power>0 and (not source.get("ram",false) or power>=health):
			org.score_hit(source.get("shooter"),source.team==team,power>=health)
	if victim==null:
		hp = maxf(0,hp-power)
		fronts.alerted = 5
		return
	if victim.role=="dead":
		return
	victim.safe_in = 4.0
	victim.hp -= power
	if victim.hp<=0:
		victim.role = "dead"
		victim.body.hide()
		city.impact.ragdoll(victim.body.position,victim.body,impulse,8.0)
		squad.erase(victim)
		rivals.erase(victim)
		fallen.append(victim.title)
		fronts.losses[victim.team] = fronts.losses.get(victim.team,0.0)+5
		var block = victim.block
		for i in city.blocks.size():
			if fronts.inside(victim.body.position,i):
				block = i
				break
		var nearby = victim.body.position.distance_to(city.player.position)<45
		org.death(victim,block)
		# A casualty opens a slot at the recruitment origin, never the duty post.
		var base = victim.home_id
		if live_caps:
			life.pop.vacancy(victim)
		else:
			life.pop.replace_member(victim,city.gang(base),base)
		if victim.team==org.team or nearby:
			life.say(victim.title+" fell on block #%d" % (block+1))
		dirty = true

# Seat zero is the player. Roll once for the cabin, then once for a seat.
func hit_seat(count):
	if count==0 or penetration_rng.randi_range(0,99)<OCCUPANT_MISS[count-1]:
		return -1
	return penetration_rng.randi_range(0,count-1)

func hit_vehicle(body,shot):
	life.vehicle_hit(body)
	if life.riding==null or life.riding.body!=body or hp<=0:
		return
	var passengers = squad.filter(func(n):return n.role=="crew" and n.hp>0 and n.down<=0)
	var seat = hit_seat(1+passengers.size())
	if seat<0:
		return
	var victim = null if seat==0 else passengers[seat-1]
	if victim!=null:
		victim.body.position = body.position
	fronts.alerted = 5
	dirty = true
	damage(victim,shot.damage,shot.dir*3.2+Vector3.UP*1.4,shot)

# Sweep each travelled segment. Moving targets can dodge after launch.
func advance_shots(delta):
	var lift = Vector3.UP*1.3
	for shot in shots.duplicate():
		var dt = minf(delta,shot.time)
		var distance = shot.speed*dt
		var segment_origin = shot.pos
		var end = segment_origin+shot.dir*distance
		var ray = PhysicsRayQueryParameters3D.create(segment_origin+lift,end+lift,3)
		var wall = city.get_world_3d().direct_space_state.intersect_ray(ray)
		var limit = distance if wall.is_empty() else segment_origin.distance_to(wall.position-lift)
		var best = INF
		var victim = null
		var targets = fronts.candidates(segment_origin,distance+3.0)
		for idx in range(-1,targets.size()):
			var person = null if idx<0 else targets[idx]
			if person==null:
				if shot.personal or not fronts.on_foot():
					continue
			elif not person.member:
				if not person.body.visible:
					continue
			elif is_same(person,shot.shooter) or not fronts.standing(person):
				continue
			var offset = (city.player.position if person==null else person.body.position)-segment_origin
			var along = offset.dot(shot.dir)
			var lateral = offset.length_squared()-along*along
			if lateral>0.49:
				continue
			var half = sqrt(maxf(0,0.49-lateral))
			var entry = maxf(0,along-half)
			if along+half>=0 and entry<=limit and entry<best:
				victim = person
				best = entry
		shot.time -= dt
		shot.speed *= exp(-0.38*dt)
		shot.pos = end
		if best<INF:
			impacts.hit_person(segment_origin+shot.dir*best+lift,shot.dir,city.player.position)
			if victim!=null and not victim.member:
				life.pop.civilian_hit(victim,shot.damage,shot.dir*3.2+Vector3.UP*1.4,shot.personal,shot.shooter)
			else:
				if shot.personal and victim!=null:
					fronts.provoke(victim)
				damage(victim,shot.damage,shot.dir*3.2+Vector3.UP*1.4,shot)
		elif not wall.is_empty():
			if ground and wall.collider.has_meta("freight"):
				start.q.freight.hit(wall.collider)
			elif wall.collider.has_meta("vehicle"):
				hit_vehicle(wall.collider,shot)
			impacts.hit_world(wall,shot.dir,city.player.position)
		if best<INF or not wall.is_empty() or shot.time<=0:
			shots.erase(shot)

func shoot():
	if ground:
		if not start.Gear.fire(start.wallet,start.elapsed):
			cooldown = 0.25
			if start.wallet.kit.reload_at<=0:
				life.say("Unarmed   •   Visit a Quartermaster" if start.wallet.kit.pistol==0 else "Out of ammunition")
			return
		dirty = true
	launch(city.player.position,city.aim,20,Color("ffdc73"),org.team,true)
	cooldown = 0.34

func reset_player():
	city.impact.recover_player()
	life.reset()
	var home = org.home
	if home<0 and city.gang(city.geo.start_block)!=org.team:
		home = city.owners.find(org.team)
	if fronts.battles.has(home) or (home<0 and fronts.battles.has(city.geo.start_block)):
		home = -1
		for i in city.owners.size():
			if city.gang(i)==org.team and not fronts.battles.has(i):
				home = i
				break
		if home<0:
			city.player.position = city.v(city.CITY.blocks[city.geo.start_block].poly[0])
	if home>=0:
		city.player.position = life.paths[home].sample_baked(0)
	for npc in squad:
		npc.formation_in = 0.0
		npc.body.position = city.player.position
	hp = 100

func tick(delta,firing):
	gunfire.advance(delta)
	impacts.advance(delta)
	if writer.is_started() and not writer.is_alive():
		finish_write()
	write_in -= delta
	if dirty and write_in<=0:
		save_state(true)
		write_in = 6.0
	life.pop.tick(delta)
	refresh_in -= delta
	if refresh_in<=0 and not shots.is_empty():
		fronts.reindex()
		refresh_in = 0.08
	advance_shots(delta)
	gunfire.trace(shots,city.player.position)
	if hp<=0:
		if ground:
			start.q.drop(start.wallet,org.team,city.player.position)
			start.q.menu = false
		if city.impact.stunned<=0:
			city.impact.ragdoll(city.player.position,city.model,Vector3(2,2,1),6)
		for team in fronts.incidents.keys():
			fronts.end_incident(team)
		reset_player()
		fronts.grace = 3.0
		life.say("Downed    •    Back at home")
		return
	if city.impact.stunned>0:
		recruit = false
		firing = false
	cooldown -= delta
	follow(delta)
	if recruit and life.riding==null:
		enlist(available())
	recruit = false
	if firing and life.riding==null and cooldown<=0:
		shoot()
	fronts.tick(delta)
	projects.tick(delta)
	if ground:
		start.tick(delta)
	deployment.tick(delta)
	if fronts.alerted<=0:
		hp = minf(100,hp+delta*5)
		for npc in squad:
			if npc.timer<=0:
				npc.hp = minf(60,npc.hp+delta*4)
	queue_redraw()

func caption(pos,text,tint,font_size=14,width=-1):
	draw_string(ThemeDB.fallback_font,pos,text,HORIZONTAL_ALIGNMENT_LEFT,width,font_size,tint)

func plate(p,w,h,tint):
	draw_rect(Rect2(p,Vector2(w,h)),Color("0c1421ed"))
	draw_rect(Rect2(p,Vector2(4,h)),tint)

func status():
	var accent = city.COLORS[org.team]
	var hot = Color("ff6259") if hp<=30 else Color("54e2ba")
	var gold = Color("ffda64")
	var muted = Color("adc0d3")
	var width = minf(226,size.x*0.36)
	plate(Vector2(16,16),width,62,hot)
	caption(Vector2(29,40),"%03d" % ceili(hp),hot,22)
	caption(Vector2(79,39),"HP",muted,12)
	caption(Vector2(16+width-91,39),"CREW   %d / %d" % [squad.size(),CREW_LIMIT],Color.WHITE,13)
	for i in 10:
		var segment = (width-24)/10
		var rect = Rect2(29+i*segment,52,segment-3,12)
		draw_rect(rect,Color("344454"))
		rect.size.x *= clampf(hp/10.0-i,0,1)
		draw_rect(rect,hot)
	var right = size.x-width-16
	plate(Vector2(right,16),width,62,accent)
	caption(Vector2(right+13,40),city.GANGS[org.team].to_upper(),accent,16,width-92)
	caption(Vector2(right+width-72,40),"%02d / %d" % [city.owners.count(org.team),city.blocks.size()],Color.WHITE,15)
	caption(Vector2(right+13,64),org.rank_name().to_upper(),muted,12)
	caption(Vector2(right+width-110,64),"REP  %.1f" % respect,gold,15)
	var work = projects.active(org.team)
	if work>=0:
		var remaining = projects.sites[work].left
		var at = Vector2(right,85)
		plate(at,width,34,gold)
		caption(at+Vector2(10,20),"BUILD   #%d     %s" % [work+1,projects.build_status(work)],gold,13)
		draw_rect(Rect2(at+Vector2(10,26),Vector2((width-20)*(1-remaining/projects.BUILD),3)),gold)
	var hint = ""
	if not fronts.incidents.is_empty():
		var incident = fronts.incidents.values()[0]
		hint = "LOCAL RESPONSE   #%d   •   %ds" % [incident.block+1,ceili(incident.left)]
	elif fronts.focus>=0:
		var f = fronts.battles[fronts.focus]
		var action = "DEFEND" if f.owner==org.team else ("PUSH" if f.attack==org.team else city.GANGS[f.attack].left(8))
		var state = "%.1f/%ds" % [f.held,fronts.hold_time] if f.held>0 else "Advancing"
		if f.held>=fronts.hold_time and f.get("remaining",0)>0:
			state = "Clear %d enemies" % f.remaining if f.attack==org.team else "Still defended"
		hint = "%s   #%d   •   %s" % [action,f.block+1,state]
		if f.held>0:
			var origin = Vector2(size.x*0.5-130,55 if size.x>=800 else 124)
			draw_rect(Rect2(origin,Vector2(260,5)),Color("162334"))
			draw_rect(Rect2(origin,Vector2(260*f.held/fronts.hold_time,5)),city.COLORS[f.attack])
	elif life.riding==null and squad.size()<CREW_LIMIT:
		var candidate = available()
		if candidate!=null:
			hint = "[G]   Recruit "+candidate.title
	if save_error:
		hint = "Save failed — check user data folder"
	if hint!="":
		var y = 17 if size.x>=800 else 86
		var w = minf(296,size.x-24)
		plate(Vector2((size.x-w)*0.5,y),w,35,gold)
		draw_string(ThemeDB.fallback_font,Vector2((size.x-w)*0.5,y+23),hint,HORIZONTAL_ALIGNMENT_CENTER,w,14,gold)
	var radar = city.radar
	var loc = "NEUTRAL ROAD"
	var tint = muted
	if city.district>=0:
		loc = "#%02d  %s" % [city.district+1,city.CITY.blocks[city.district].name]
		tint = city.COLORS[city.gang(city.district)]
	if city.district>=0:
		var i = city.district
		plate(radar.position-Vector2(0,64),radar.size.x,20,tint)
		caption(radar.position+Vector2(10,-50),"%d RESIDENTS   /   %d GANG" % [life.pop.totals[i],life.pop.quotas[i]],muted,11,radar.size.x-12)
	plate(radar.position-Vector2(0,44),radar.size.x,44,tint)
	caption(radar.position+Vector2(10,-26),loc,Color.WHITE,13,radar.size.x-14)
	caption(radar.position+Vector2(10,-8),city.GANGS[city.gang(city.district)].to_upper() if city.district>=0 else city.profile.name.to_upper(),tint,12,radar.size.x-14)
	draw_rect(Rect2(16,size.y-32,244,22),Color("0c1421df"))
	caption(Vector2(22,size.y-16),"© OpenStreetMap contributors · ODbL",muted,11)
	if life.riding!=null:
		var velocity = life.riding.motion.length()
		var p = Vector2(size.x-156,size.y-114)
		plate(p,140,65,gold)
		caption(p+Vector2(13,33),"%03d" % roundi(velocity*3.6),Color.WHITE,28)
		caption(p+Vector2(78,31),"KM/H",gold,13)
		for i in 12:
			var color = gold if velocity*12>life.DRIVER_SPEED*i else Color("364352")
			draw_rect(Rect2(p+Vector2(14+i*9.6,44),Vector2(7,8)),color)
	var help = "M Strategic map   H Roster"
	plate(Vector2(size.x-236,size.y-38),220,26,muted)
	caption(Vector2(size.x-225,size.y-20),help,Color.WHITE,13)

func _draw():
	if city==null:
		return
	status()
	if ground:
		start.draw()
		start.q.draw()
	var cam = city.camera
	for npc in squad+rivals:
		if not npc.body.visible:
			continue
		var raw = cam.unproject_position(npc.body.position+Vector3.UP*2)
		var point = raw.clamp(Vector2(22,94),size-Vector2(22,64))
		var col = city.COLORS[npc.team]
		if point!=raw:
			draw_circle(point,6,col)
		else:
			draw_rect(Rect2(point+Vector2(-13,-16),Vector2(26,5)),Color.BLACK)
			draw_rect(Rect2(point+Vector2(-12,-15),Vector2(24*npc.hp/60,3)),col)
