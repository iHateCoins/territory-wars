extends Control

# Street roster entries are the source of truth. A fighter keeps its identity
# even when it leaves its own patrol route to reinforce another block.
const SAVE = "user://spokane_m4.json"
var org = preload("organization.gd").new()
var city
var life
var roster := []
var squad := []
var rivals := []
var fallen := []
var shots := []
var flashes := []
var hp := 100.0
var cooldown := 0.0
var target := -1
var defense := false
var hold := 0.0
var clock := 0.0
var pending := -1
var delay := 0.0
var respect := 0
var recruit := false
var challenge := false
var trail := []
var save_path := SAVE
var save_error := false

func setup(world):
	city = world
	life = city.life
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for npc in life.walkers:
		if npc.member:
			npc.team = city.gang(npc.block)
			npc.hp = 60.0
			npc.timer = 0.0
			npc.role = "patrol"
			roster.append(npc)
	add_child(org)
	org.setup(self)
	restore()
	for g in city.GANGS.size():
		org.fill(g)
	if org.team!=0:
		reset_player()

func save_state():
	if save_path.is_empty():
		return
	var f = FileAccess.open(save_path,FileAccess.WRITE)
	save_error = f==null
	if f:
		var posts = {}
		var companions = []
		for npc in roster:
			posts[npc.title] = npc.block
			if npc.role=="crew":
				companions.append(npc.title)
		f.store_string(JSON.stringify({"org":org.pack(),"owners":city.owners,"fallen":fallen,"respect":respect,
			"posts":posts,"crew":companions,"pending":target if defense else pending}))
		f.flush()
		save_error = f.get_error()!=OK

func restore():
	if save_path.is_empty() or not FileAccess.file_exists(save_path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if typeof(data)!=TYPE_DICTIONARY or data.get("owners",[]).size()!=city.blocks.size():
		return
	for i in city.owners.size():
		city.owners[i] = int(data.owners[i])
	org.unpack(data.get("org",{}))
	respect = int(data.respect)
	pending = int(data.pending)
	delay = 40
	fallen = data.fallen
	for npc in roster:
		if npc.title in fallen:
			npc.role = "dead"
			npc.hp = 0
			npc.body.hide()
		else:
			var post = int(data.get("posts",{}).get(npc.title,npc.block))
			if post!=npc.block:
				var path = life.walkers[post*6+2].path
				npc.body.position = path.sample_baked(path.get_baked_length()*0.6)
				patrol(npc,post)
			if npc.title in data.get("crew",[]):
				if not data.has("org"):
					org.recruited(npc)
				npc.role = "crew"
				npc.body.position = city.player.position+Vector3(2+squad.size(),0,0)
				squad.append(npc)
			elif city.gang(npc.block)!=npc.team:
				relocate(npc)

func patrol(npc,i):
	npc.block = i
	npc.path = life.walkers[i*6+2].path
	npc.offset = npc.path.get_closest_offset(npc.body.position)
	npc.body.position = npc.path.sample_baked(npc.offset)
	npc.role = "patrol"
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
	for j in city.CITY.blocks[i].adj:
		if city.gang(j)==org.team:
			return true
	return false

func available():
	var friend = null
	var dist = 6.0
	for npc in roster:
		if npc.team==org.team and npc.role=="patrol" and npc.down<=0:
			var d = npc.body.position.distance_to(city.player.position)
			if d<dist:
				friend = npc
				dist = d
	return friend

func enlist(npc):
	if npc==null or squad.size()>=2 or npc.role!="patrol" or npc.team!=org.team:
		return
	npc.role = "crew"
	squad.append(npc)
	org.recruited(npc)
	life.say(npc.title+" joined your crew.")
	save_state()

func follow(delta):
	var pos = city.player.position
	if trail.is_empty() or trail[0].distance_to(pos)>0.45:
		trail.push_front(pos)
		if trail.size()>19:
			trail.pop_back()
	for j in squad.size():
		if squad[j].down>0:
			continue
		var body = squad[j].body
		body.visible = life.riding==null
		if not body.visible:
			body.position = pos
			continue
		var point = trail[mini(5+j*5,trail.size()-1)]
		if trail.size()<6:
			if body.position.distance_to(pos)>6:
				body.position = pos+Vector3(2+j,0,0)
			continue
		var dir = point-body.position
		if dir.length()>0.05:
			body.rotation.y = atan2(-dir.x,-dir.z)
			body.position = body.position.move_toward(point,delta*11)

func begin(i,defending):
	if target>=0 or i<0:
		return
	target = i
	defense = defending
	clock = 65.0
	hold = 0
	var path = life.walkers[i*6+2].path
	var candidates := []
	for npc in roster:
		if npc.role!="patrol" or npc.down>0 or npc.team==org.team:
			continue
		if not defending and npc.team!=city.gang(i):
			continue
		if npc.block==i or npc.block in city.CITY.blocks[i].adj:
			candidates.append(npc)
	candidates.sort_custom(func(a,b):
		if (a.block==i)!=(b.block==i):
			return a.block==i
		return a.grudge!="" and b.grudge=="")
	for npc in candidates.slice(0,3):
		npc.role = "enemy"
		npc.timer = 1.0+rivals.size()*0.35
		npc.battle_path = path
		npc.travel = path.get_closest_offset(npc.body.position)
		rivals.append(npc)
	if defending and rivals.is_empty():
		finish(true)
		return
	life.say(("Defend" if defending else "Contest")+" #%d    •    %d rivals" % [i+1,rivals.size()])

func finish(won):
	var i = target
	var result = "Retreated from #%d" % (i+1)
	if won:
		org.won(i)
		city.owners[i] = org.team
		result = ("Defended" if defense else "Captured")+" #%d    +10 respect" % (i+1)
		if not defense:
			pending = i
			delay = 40
			for npc in roster:
				if npc.role=="patrol" and npc.block==i and npc.team!=org.team:
					relocate(npc)
			if org.team!=0:
				org.local_recruit(i)
			if not squad.is_empty():
				var guard = squad.pop_back()
				patrol(guard,i)
				result += "    "+guard.title+" posted here"
	elif defense and not rivals.is_empty():
		city.owners[i] = rivals[0].team
		result = "Lost #%d to " % (i+1)+city.GANGS[city.gang(i)]
		for npc in roster:
			if npc.role=="patrol" and npc.block==i and npc.team==org.team:
				relocate(npc)
	for npc in rivals:
		patrol(npc,i if city.gang(i)==npc.team else npc.block)
	rivals.clear()
	shots.clear()
	target = -1
	defense = false
	hold = 0
	org.completed()
	life.say(result)
	save_state()

func clear_line(a,b):
	var lift = Vector3.UP*1.3
	var ray = PhysicsRayQueryParameters3D.create(a+lift,b+lift,3,[city.player.get_rid()])
	return city.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func nearest(pos,group,radius):
	var best = null
	for npc in group:
		if not npc.body.visible:
			continue
		var d = npc.body.position.distance_to(pos)
		if d<radius and clear_line(pos,npc.body.position):
			best = npc
			radius = d
	return best

func launch(origin,direction,power,color,hostile=false):
	if direction.length_squared()<0.00001:
		return
	flashes.append([origin+direction.normalized()*0.95,color,0.065])
	shots.append({"pos":origin,"dir":direction.normalized(),"speed":46.0,"time":1.55,
		"damage":power,"color":color,"hostile":hostile,"live":target>=0})

func damage(victim,power,impulse):
	if victim==null:
		hp = maxf(0,hp-power)
		return
	if victim.role=="dead":
		return
	victim.hp -= power
	if victim.hp<=0:
		victim.role = "dead"
		victim.body.hide()
		city.impact.ragdoll(victim.body.position,city.COLORS[victim.team],impulse,8.0)
		squad.erase(victim)
		rivals.erase(victim)
		fallen.append(victim.title)
		org.death(victim)
		life.say(victim.title+" fell on block #%d" % (target+1))
		save_state()

func fire(origin,victim,power,color,hostile=false):
	var end = city.player.position if victim==null else victim.body.position
	launch(origin,end-origin,power,color,hostile)

# Sweep each travelled segment. Moving targets can dodge after launch.
func advance_shots(delta):
	var lift = Vector3.UP*1.3
	for shot in shots.duplicate():
		var dt = minf(delta,shot.time)
		var distance = shot.speed*dt
		var start = shot.pos
		var end = start+shot.dir*distance
		var ray = PhysicsRayQueryParameters3D.create(start+lift,end+lift,3)
		var wall = city.get_world_3d().direct_space_state.intersect_ray(ray)
		var limit = distance if wall.is_empty() else start.distance_to(wall.position-lift)
		var best = INF
		var victim = null
		if shot.live:
			var group = squad.duplicate() if shot.hostile else rivals
			if shot.hostile and life.riding==null and city.impact.stunned<=0:
				group.append(null)
			for person in group:
				if person!=null and not person.body.visible:
					continue
				var offset = (city.player.position if person==null else person.body.position)-start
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
			flashes.append([start+shot.dir*best,Color("fff7dc"),0.12])
			damage(victim,shot.damage,shot.dir*3.2+Vector3.UP*1.4)
		elif not wall.is_empty():
			flashes.append([wall.position-lift,Color("ffb974"),0.1])
		if best<INF or not wall.is_empty() or shot.time<=0:
			shots.erase(shot)

func chase(npc,pos,delta):
	var path = npc.battle_path
	var body = npc.body
	var point = path.sample_baked(npc.travel)
	if body.position.distance_to(point)<0.2:
		var length = path.get_baked_length()
		var diff = wrapf(path.get_closest_offset(pos)-npc.travel,-length/2,length/2)
		npc.travel = fposmod(npc.travel+clampf(diff,-delta*8,delta*8),length)
		point = path.sample_baked(npc.travel)
	var dir = point-body.position
	body.rotation.y = atan2(-dir.x,-dir.z)
	body.position = body.position.move_toward(point,delta*9)

func shoot():
	launch(city.player.position,city.aim,20,Color("ffdc73"))
	cooldown = 0.34

func battle(delta):
	var pos = city.player.position
	clock -= delta
	if clock<=0 or (not defense and city.district!=target and city.v(city.CITY.blocks[target].c).distance_to(pos)>130):
		finish(false)
		return
	var on_foot = life.riding==null and city.impact.stunned<=0
	for ally in squad:
		if ally.down>0:
			continue
		ally.timer -= delta
		if ally.timer<=0 and on_foot:
			var enemy = nearest(ally.body.position,rivals,19)
			if enemy!=null:
				fire(ally.body.position,enemy,10,city.COLORS[org.team])
				ally.timer = 0.85
	for npc in rivals:
		if npc.down>0:
			continue
		npc.timer -= delta
		var origin = npc.body.position
		var d = origin.distance_to(pos)
		if not on_foot or d>21 or not clear_line(origin,pos):
			chase(npc,pos,delta)
		elif npc.timer<=0:
			fire(origin,nearest(origin,squad,d),12,Color("ff684e"),true)
			npc.timer = 1.25
	if rivals.is_empty():
		if city.district==target and on_foot:
			hold += delta
		else:
			hold = 0
		if hold>=4 or defense:
			finish(true)

func reset_player():
	city.impact.recover_player()
	life.reset()
	if org.home>=0:
		var path = life.walkers[org.home*6+2].path
		city.player.position = path.sample_baked(0)
	trail.clear()
	for npc in squad:
		npc.body.position = city.player.position+Vector3(2+squad.find(npc),0,0)
	hp = 100

func tick(delta,firing):
	for flash in flashes.duplicate():
		flash[2] -= delta
		if flash[2]<=0:
			flashes.erase(flash)
	advance_shots(delta)
	if hp<=0:
		if city.impact.stunned<=0:
			city.impact.ragdoll(city.player.position,city.COLORS[org.team],Vector3(2,2,1),6)
		if target>=0:
			finish(false)
		reset_player()
		life.say("Downed    •    Back at home")
		return
	if city.impact.stunned>0:
		recruit = false
		challenge = false
		firing = false
	cooldown -= delta
	follow(delta)
	if recruit and life.riding==null:
		enlist(available())
	if challenge and target<0 and pending<0 and border(city.district) and life.riding==null:
		begin(city.district,false)
	recruit = false
	challenge = false
	if pending>=0:
		delay -= delta
		if delay<=0:
			var block = pending
			pending = -1
			begin(block,true)
	if firing and life.riding==null and cooldown<=0:
		shoot()
	if target>=0:
		battle(delta)
	else:
		hp = minf(100,hp+delta*5)
		for npc in squad:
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
	caption(Vector2(16+width-91,39),"CREW   %d / 2" % squad.size(),Color.WHITE,13)
	for i in 10:
		var segment = (width-24)/10
		var rect = Rect2(29+i*segment,52,segment-3,12)
		draw_rect(rect,Color("344454"))
		rect.size.x *= clampf(hp/10.0-i,0,1)
		draw_rect(rect,hot)
	var right = size.x-width-16
	plate(Vector2(right,16),width,62,accent)
	caption(Vector2(right+13,40),city.GANGS[org.team].to_upper(),accent,16,width-92)
	caption(Vector2(right+width-72,40),"%02d / 28" % city.owners.count(org.team),Color.WHITE,15)
	caption(Vector2(right+13,64),org.rank_name().to_upper(),muted,12)
	caption(Vector2(right+width-98,64),"REP   %03d" % respect,gold,15)
	var hint = ""
	if pending>=0:
		hint = "DEFEND   /   #%d     •     %ds" % [pending+1,ceili(delay)]
	elif target>=0:
		hint = ("DEFEND" if defense else "TAKE")+"   /   #%d    %ds     " % [target+1,ceili(clock)]
		hint += "%d HOSTILE" % rivals.size() if rivals.size() else "HOLD   %.1fs" % (4-hold)
	elif border(city.district) and life.riding==null:
		hint = "[B]   Contest block #%d" % (city.district+1)
	elif life.riding==null and squad.size()<2 and available()!=null:
		hint = "[G]   Recruit "+available().title
	if save_error:
		hint = "Save failed — check user data folder"
	if hint!="":
		var y = 17 if size.x>=800 else 86
		var w = minf(296,size.x-24)
		plate(Vector2((size.x-w)*0.5,y),w,35,gold)
		draw_string(ThemeDB.fallback_font,Vector2((size.x-w)*0.5,y+23),hint,HORIZONTAL_ALIGNMENT_CENTER,w,14,gold)
	var radar = city.radar
	var loc = "DOWNTOWN"
	var tint = muted
	if city.district>=0:
		loc = "#%02d  %s" % [city.district+1,city.CITY.blocks[city.district].name]
		tint = city.COLORS[city.gang(city.district)]
	plate(radar.position-Vector2(0,44),radar.size.x,44,tint)
	caption(radar.position+Vector2(10,-26),loc,Color.WHITE,13,radar.size.x-14)
	caption(radar.position+Vector2(10,-8),city.GANGS[city.gang(city.district)].to_upper() if city.district>=0 else "SPOKANE",tint,12,radar.size.x-14)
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
	var help = "M  Map    H  Roster    F1  Controls"
	plate(Vector2(size.x-236,size.y-38),220,26,muted)
	caption(Vector2(size.x-225,size.y-20),help,Color.WHITE,13)

func _draw():
	if city==null:
		return
	status()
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
	for flash in flashes:
		var p = cam.unproject_position(flash[0]+Vector3.UP*1.3)
		var distance = 65*flash[2]
		draw_circle(p,distance*1.7,Color(flash[1],0.2))
		for j in 5:
			var dir = Vector2.RIGHT.rotated(j*TAU/5.0)
			draw_line(p,p+dir*distance,flash[1],1.6,true)
	for shot in shots:
		var tip = shot.pos+Vector3.UP*1.3
		var point = cam.unproject_position(tip)
		var tail = cam.unproject_position(tip-shot.dir*1.1)
		draw_line(tail,point,Color(shot.color,0.35),4,true)
		draw_line(tail,point,shot.color,1.7,true)
		draw_circle(point,2,Color.WHITE)
