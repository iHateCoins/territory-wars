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
		if npc.team==org.team and npc.role=="patrol":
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
		if npc.role!="patrol" or npc.team==org.team:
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
	target = -1
	defense = false
	hold = 0
	org.completed()
	life.say(result)
	save_state()

func clear_line(a,b):
	var lift = Vector3.UP*1.3
	var ray = PhysicsRayQueryParameters3D.create(a+lift,b+lift,1,[city.player.get_rid()])
	return city.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func nearest(pos,group,radius):
	var best = null
	for npc in group:
		var d = npc.body.position.distance_to(pos)
		if d<radius and clear_line(pos,npc.body.position):
			best = npc
			radius = d
	return best

func fire(origin,victim,damage,color):
	var end = city.player.position if victim==null else victim.body.position
	shots.append([origin,end,color,0.12])
	if victim==null:
		hp = maxf(0,hp-damage)
		return
	victim.hp -= damage
	if victim.hp<=0:
		victim.role = "dead"
		victim.body.hide()
		squad.erase(victim)
		rivals.erase(victim)
		fallen.append(victim.title)
		org.death(victim)
		life.say(victim.title+" fell on block #%d" % (target+1))
		save_state()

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
	var origin = city.player.position
	var direction = city.aim
	var lift = Vector3.UP*1.3
	var reach = 22.0
	var ray = PhysicsRayQueryParameters3D.create(origin+lift,origin+lift+direction*reach,1,[city.player.get_rid()])
	var wall = city.get_world_3d().direct_space_state.intersect_ray(ray)
	if not wall.is_empty():
		reach = origin.distance_to(wall.position-lift)
	# Pedestrians are visual meshes. Intersect the shot with each hostile's
	# horizontal hit circle and resolve only the first unobstructed hit.
	var victim = null
	var best = INF
	for npc in rivals:
		var offset = npc.body.position-origin
		var along = offset.dot(direction)
		var side_sq = (offset-direction*along).length_squared()
		if along<=0 or along>reach or side_sq>0.75*0.75:
			continue
		var entry = along-sqrt(maxf(0,0.75*0.75-side_sq))
		if entry<best and clear_line(origin,npc.body.position):
			victim = npc
			best = entry
	if victim!=null:
		fire(origin,victim,20,Color("ffdc73"))
	else:
		shots.append([origin,origin+direction*reach,Color("ffdc73"),0.12])
	cooldown = 0.34

func battle(delta):
	var pos = city.player.position
	clock -= delta
	if clock<=0 or (not defense and city.district!=target and city.v(city.CITY.blocks[target].c).distance_to(pos)>130):
		finish(false)
		return
	var on_foot = life.riding==null
	for ally in squad:
		ally.timer -= delta
		if ally.timer<=0 and on_foot:
			var enemy = nearest(ally.body.position,rivals,19)
			if enemy!=null:
				fire(ally.body.position,enemy,10,city.COLORS[org.team])
				ally.timer = 0.85
	for npc in rivals:
		npc.timer -= delta
		var origin = npc.body.position
		var d = origin.distance_to(pos)
		if not on_foot or d>21 or not clear_line(origin,pos):
			chase(npc,pos,delta)
		elif npc.timer<=0:
			fire(origin,nearest(origin,squad,d),12,Color("ff684e"))
			npc.timer = 1.25
			if hp<=0:
				finish(false)
				reset_player()
				life.say("Downed    •    Back at home    •    Fallen members stay dead")
				return
	if rivals.is_empty():
		if city.district==target and on_foot:
			hold += delta
		else:
			hold = 0
		if hold>=4 or defense:
			finish(true)

func reset_player():
	life.reset()
	if org.home>=0:
		var path = life.walkers[org.home*6+2].path
		city.player.position = path.sample_baked(0)
	trail.clear()
	for npc in squad:
		npc.body.position = city.player.position+Vector3(2+squad.find(npc),0,0)
	hp = 100

func tick(delta,firing):
	for shot in shots.duplicate():
		shot[3] -= delta
		if shot[3]<=0:
			shots.erase(shot)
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

func label_at(point,line,color):
	draw_string(ThemeDB.fallback_font,point,line,HORIZONTAL_ALIGNMENT_LEFT,-1,16,color)

func _draw():
	if city==null:
		return
	var text = "HP %d   •   Crew %d/2   •   Respect %d   •   %s %d/28" % [ceili(hp),squad.size(),respect,city.GANGS[org.team].left(10),city.owners.count(org.team)]
	var hint = "H   Organization     •     M   Map"
	if pending>=0:
		hint = "Counterattack check   #%d    %ds" % [pending+1,ceili(delay)]
	elif target>=0:
		hint = ("DEFEND" if defense else "TAKE")+" #%d   %ds   " % [target+1,ceili(clock)]
		hint += "LMB   Fire   •   %d rivals" % rivals.size() if rivals.size() else "Hold on foot   %.1fs" % (4-hold)
	elif border(city.district):
		hint = "B   Contest this block on foot"
	elif life.riding==null and squad.size()<2 and available()!=null:
		hint = "G   Recruit "+available().title
	if save_error:
		hint = "Save failed — check user data folder"
	var panel = Vector2(size.x-430,12)
	draw_rect(Rect2(panel,Vector2(420,62)),Color("111a25ec"))
	label_at(panel+Vector2(12,23),text,Color.WHITE)
	label_at(panel+Vector2(12,48),hint,Color("ffdc73"))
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
	for shot in shots:
		draw_line(cam.unproject_position(shot[0]+Vector3.UP),cam.unproject_position(shot[1]+Vector3.UP),shot[2],2)
