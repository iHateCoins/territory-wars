extends Node3D

# All paths are measured in metres along the real block perimeter.
const PAINT = ["d35445","427daf","e6b84c","d8dfdb","438b83","874f65"]
const NAMES = ["Rae","Kit","Ivy","Cal","Dee","Ren","Bo","Sol","Lou","Max","Vic","Lee","Sky","Jo","Ty","Ash","Moe","Kai","Ada","Roy","Bea","Hal","Nia","Jax","Sam","Lex","Ray","Ben"]
const DRIVER_SPEED = 23.0
var world
var cars := []
var walkers := []
var paths := []
var crowd_frame := 0
var pop = preload("population.gd").new()
var riding = null
var boarding = null
var board_time = 0.0
var board_from = Vector3.ZERO
var exit_time = 0.0
var speed := 0.0
var message := ""
var remaining := 0.0
var request := 0
var debug := false
var rng := RandomNumberGenerator.new()
var models := {}

func route(poly, inset):
	var loops = Geometry2D.offset_polygon(poly,-inset,Geometry2D.JOIN_MITER)
	var path := Curve3D.new()
	path.bake_interval = 0.6
	if loops.is_empty():
		return path
	var points = loops[0]
	# Clockwise on screen keeps the curb to the driver's right.
	if Geometry2D.is_polygon_clockwise(points):
		points.reverse()
	for i in points.size():
		var p = points[i]
		var before = p.move_toward(points[i-1],minf(3,p.distance_to(points[i-1])*0.4))
		var after = p.move_toward(points[(i+1)%points.size()],minf(3,p.distance_to(points[(i+1)%points.size()])*0.4))
		for j in 5:
			var t = j/5.0
			var q = before.lerp(p,t).lerp(p.lerp(after,t),t)
			path.add_point(Vector3(q.x,0,q.y))
	path.add_point(path.get_point_position(0))
	return path

func closest(path,pos):
	return path.get_closest_offset(pos)

# Bake small colored cuboids into one shared mesh per paint scheme.
func box(st,center,size,color):
	var a = center-size*0.5
	var b = center+size*0.5
	var corners := []
	for i in 8:
		corners.append(Vector3(b.x if i&1 else a.x,b.y if i&2 else a.y,b.z if i&4 else a.z))
	# Clockwise faces viewed from outside, with a hard edge at each corner.
	for face in [[0,1,3,2],[4,6,7,5],[0,2,6,4],[1,5,7,3],[0,4,5,1],[2,3,7,6]]:
		var origin = corners[face[0]]
		st.set_normal((corners[face[2]]-origin).cross(corners[face[1]]-origin).normalized())
		st.set_color(color)
		for idx in [0,1,2,0,2,3]:
			st.add_vertex(corners[face[idx]])

const Human = preload("human.gd")

func car_mesh(paint):
	var key = paint.to_html()
	if not models.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var dark = Color("17212d")
		box(st,Vector3(0,0.65,0),Vector3(1.88,0.81,4.35),paint)
		box(st,Vector3(0,1.16,0.12),Vector3(1.65,0.47,2.55),Color("243849"))
		box(st,Vector3(0,1.43,0.2),Vector3(1.48,0.12,1.52),paint.lightened(0.15))
		for side in [-1,1]:
			for end in [-1,1]:
				box(st,Vector3(side*0.92,0.37,end*1.38),Vector3(0.23,0.65,0.73),dark)
				box(st,Vector3(side*0.61,0.89,end*2.1),Vector3(0.51,0.37,0.22),Color("fff5bc") if end<0 else Color("fa3836"))
		var mesh = st.commit()
		var mat := StandardMaterial3D.new()
		mat.roughness = 0.37
		mat.vertex_color_is_srgb = true
		mat.vertex_color_use_as_albedo = true
		mesh.surface_set_material(0,mat)
		models[key] = mesh
	return models[key]

func appearance(car,paint,member=false):
	if not car:
		var person = Human.new()
		person.dress(models,paint,member,walkers.size())
		return person
	var view := MeshInstance3D.new()
	view.mesh = car_mesh(paint)
	return view

func make_car(path,offset,index,parked):
	var body := CharacterBody3D.new()
	body.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	body.collision_layer = 2
	body.collision_mask = 3
	body.add_child(appearance(true,Color(PAINT[index%PAINT.size()])))
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(1.94,1.55,4.36)
	shape.position.y = 0.8
	body.add_child(shape)
	add_child(body)
	body.position = path.sample_baked(offset)
	var forward = path.sample_baked(fposmod(offset+1,path.get_baked_length()))-body.position
	body.rotation.y = atan2(-forward.x,-forward.z)
	body.set_meta("vehicle",cars.size())
	cars.append({"motion":Vector3.ZERO,"spin":0.0,"sliding":false,"body":body,"path":path,"offset":offset,"parked":parked,"pace":rng.randf_range(6,10),"home":body.transform})

func populate(city):
	world = city
	rng.seed = world.profile.seed ^ 2998
	for i in world.blocks.size():
		var poly = world.blocks[i]
		var lane = route(poly,1.85)
		var curb = route(poly,4.42)
		var walk = route(poly,6.47)
		paths.append(walk)
		if minf(lane.get_baked_length(),walk.get_baked_length())<30 or curb.get_baked_length()<30:
			continue
		var start = world.START
		var special = i==world.geo.start_block
		var traffic_start = closest(lane,start+Vector3(18,0,0)) if special else lane.get_baked_length()*rng.randf()
		make_car(lane,traffic_start,i+1,false)
		# Use a straight curb away from the turning area at intersections.
		var midpoint = Vector2.ZERO
		var longest = 0.0
		for k in poly.size():
			var length = poly[k].distance_to(poly[k-1])
			if length>longest:
				longest = length
				midpoint = (poly[k]+poly[k-1])*0.5
		var parking = closest(curb,start+Vector3(4.5,0,0) if special else Vector3(midpoint.x,0,midpoint.y))
		make_car(curb,parking,0 if special else i,true)
		for j in 6:
			var member = j<2
			var color = world.COLORS[world.gang(i)] if member else Color(["ccc2a6","7786a3","965d54","bda5bb"][j-2])
			var person = appearance(false,color,member)
			add_child(person)
			var offset = closest(walk,start+Vector3(-2,0,0)) if special and j==0 else walk.get_baked_length()*(j+0.35)/6
			person.position = walk.sample_baked(offset)
			walkers.append({"coat":color,"body":person,"path":walk,"offset":offset,"block":i,"member":member,
				"title":NAMES[i%NAMES.size()]+(" Vale" if j==0 else " Park")+("" if i<NAMES.size() else " "+str(i+1)) if member else "Local",
				"wait":0.0,"pace":rng.randf_range(1.15,1.85)*(-1 if j%2 else 1),
				"left":rng.randf_range(18,54),"met":false,"anchor":special and j==0})

	pop.populate(self)

func say(line):
	message = line
	remaining = 4.0

# The vehicle takes control immediately. Only the visual moves to the seat.
func begin_boarding(vehicle):
	finish_boarding()
	board_from = vehicle.body.to_local(world.player.position)
	boarding = Human.new()
	boarding.mesh = world.model.mesh
	boarding.armed = true
	vehicle.body.add_child(boarding)
	board_time = 0.38

func finish_boarding():
	if is_instance_valid(boarding):
		boarding.queue_free()
	boarding = null
	board_time = 0.0

func animate_driver(dt):
	if boarding!=null:
		board_time -= dt
		if riding==null or board_time<=0:
			finish_boarding()
			return
		var t = 1.0-board_time/0.38
		var side = -1 if board_from.x<0 else 1
		var door = Vector3(side*1.08,0,-0.28)
		var approach = board_from.lerp(door,smoothstep(0,0.62,t))
		var bend = smoothstep(0.49,1.0,t)
		boarding.position = approach.lerp(Vector3(side*0.41,-0.32,-0.28),bend)
		var dir = boarding.position.direction_to(Vector3(0,0,-0.28))
		boarding.rotation.y = atan2(-dir.x,-dir.z)
		boarding.pose(dt,Vector3.FORWARD*4.0*(1.0-bend),bend)
	if exit_time>0:
		exit_time = maxf(0,exit_time-dt)
		if world.player.visible and world.model.kick<=0:
			world.model.pose(0.0,Vector3.ZERO,exit_time/0.3)

func reset():
	finish_boarding()
	exit_time = 0.0
	if riding!=null:
		riding.body.transform = riding.home
		riding.motion = Vector3.ZERO
		riding.spin = 0.0
		riding.sliding = false
		riding = null
	speed = 0
	world.player.collision_layer = 8
	world.player.collision_mask = 7
	world.player.show()
	world.player.position = world.START
	remaining = 0
	request = 0

func exit_car():
	if riding.motion.length()>0.8:
		say("Stop before getting out.")
		return
	var body = riding.body
	for local in [Vector3(-1.8,0,0),Vector3(1.8,0,0),Vector3(0,0,3.1),Vector3(0,0,-3.1)]:
		var point = body.to_global(local)
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = world.player.get_child(0).shape
		query.transform = Transform3D(Basis.IDENTITY,point+Vector3.UP*1.05)
		if get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():
			finish_boarding()
			exit_time = 0.3
			world.player.position = point
			world.player.collision_layer = 8
			world.player.collision_mask = 7
			world.player.show()
			riding.sliding = true
			riding = null
			speed = 0
			remaining = 0
			return
	say("No room to exit here.")

# Resolve closing velocity along the impact normal. Lateral speed survives
# glancing hits, and off-centre impulses also turn the receiving vehicle.
func integrate(car,delta):
	var body = car.body
	var old = body.rotation.y
	body.rotation.y += car.spin*delta
	car.spin = move_toward(car.spin,0,delta*3)
	if body.test_move(body.transform,Vector3.ZERO,null,0.001,true):
		body.rotation.y = old
	var hit = body.move_and_collide(car.motion*delta)
	if hit:
		var n = hit.get_normal()
		n.y = 0
		n = n.normalized()
		var other = hit.get_collider()
		var closing = car.motion
		var receiver = null
		if other.has_meta("vehicle"):
			receiver = cars[other.get_meta("vehicle")]
			closing -= receiver.motion
		var impulse = n*maxf(0,-closing.dot(n))*(0.66 if receiver!=null else 1.24)
		var arm = hit.get_position()-body.position
		car.motion += impulse
		car.spin = clampf(car.spin+arm.cross(impulse).y*0.09,-3,3)
		if receiver!=null:
			receiver.motion -= impulse
			var torque = (hit.get_position()-other.position).cross(-impulse).y
			receiver.spin = clampf(receiver.spin+torque*0.09,-3,3)
			receiver.sliding = true
		body.move_and_collide(hit.get_remainder().slide(n))
	var limited = world.geo.clamp_point(body.position,3)
	if limited!=body.position:
		car.motion *= -0.2
		body.position = limited
	world.impact.sweep(car,car.motion,delta)

func drive(delta,steer,throttle,brake):
	var body = riding.body
	var forward = -body.basis.z
	speed = riding.motion.dot(forward)
	var lateral = riding.motion-forward*speed
	var target = DRIVER_SPEED if throttle>0 else -8.0
	if brake or throttle==0:
		target = 0
	speed = move_toward(speed,target,delta*(29 if brake else (4 if throttle==0 else 10)))
	var old_angle = body.rotation.y
	body.rotation.y -= steer*delta*1.95*clampf(speed/4.0,-1,1)
	if body.test_move(body.transform,Vector3.ZERO,null,0.001,true):
		body.rotation.y = old_angle
	riding.motion = -body.basis.z*speed+lateral*exp(-delta*5.5)
	integrate(riding,delta)
	speed = riding.motion.dot(-body.basis.z)
	world.player.position = body.position

func traffic(delta):
	for car in cars:
		if car==riding:
			continue
		var body = car.body
		if car.sliding:
			integrate(car,delta)
			car.motion = car.motion.move_toward(Vector3.ZERO,delta*5.2)
			if car.motion.length()<0.15 and abs(car.spin)<0.1:
				car.motion = Vector3.ZERO
				car.sliding = false
				car.offset = car.path.get_closest_offset(body.position)
			continue
		if car.parked:
			continue
		var step = car.pace*delta
		var next = fposmod(car.offset+step,car.path.get_baked_length())
		var destination = car.path.sample_baked(next)
		var direction = (destination-body.position).normalized()
		var old_angle = body.rotation.y
		body.rotation.y = atan2(-direction.x,-direction.z)
		if body.test_move(body.transform,direction*(step+0.55),null,0.001,true):
			body.rotation.y = old_angle
			car.motion = Vector3.ZERO
			continue
		car.motion = direction*car.pace
		body.position = body.position.move_toward(destination,step)
		if body.position.distance_to(destination)<0.05:
			car.offset = next
		world.impact.sweep(car,car.motion,delta)

func tick(delta,x,z):
	remaining -= delta
	traffic(delta)
	var nearest = null
	var distance = 5.6
	crowd_frame = (crowd_frame+1)%6
	for npc in walkers:
		if not npc.body.visible or npc.down>0 or (npc.member and npc.role!="patrol"):
			continue
		var person = npc.body
		var d = person.position.distance_to(world.player.position)
		var dt = delta
		if d>100:
			if npc.slot%6!=crowd_frame:
				continue
			dt *= 6
		if d<5.6 and (nearest==null or (npc.member and not nearest.member) or (npc.member==nearest.member and d<distance)) and (not npc.member or npc.team==world.war.org.team):
			nearest = npc
			distance = d
		if npc.member and world.war.ground and world.war.start.walk(npc,dt):
			continue
		if npc.has("sidestep") or npc.anchor or (d<5.6 and riding==null):
			continue
		npc.wait -= dt
		if npc.wait>0:
			continue
		# Take occasional shortcuts through accessible lots and courtyards.
		if npc.has("detour") and not npc.detour.is_empty():
			person.position = person.position.move_toward(npc.detour[0],dt*abs(npc.pace))
			if person.position.distance_to(npc.detour[0])<0.2:
				npc.detour.pop_front()
			continue
		var step = npc.pace*dt
		npc.offset = fposmod(npc.offset+step,npc.path.get_baked_length())
		var destination = npc.path.sample_baked(npc.offset)
		var diff = destination-person.position
		person.rotation.y = atan2(-diff.x,-diff.z)
		person.position = person.position.move_toward(destination,abs(step)*1.5)
		npc.left -= abs(step)
		if npc.left<=0:
			npc.wait = rng.randf_range(1,4)
			npc.left = rng.randf_range(18,54)
			var goal = person.position.lerp(world.v(world.CITY.blocks[npc.block].c),rng.randf_range(0.18,0.63))
			var nav = world.war.fronts.nav
			var point = world.v(nav.grid.get_point_position(nav.cell(goal)))
			if point.distance_to(person.position)>3 and nav.clear(person.position,point):
				npc.detour = [point,person.position]
	if world.impact.stunned>0:
		request = 0
		return "Recovering"
	var prompt = ""
	if riding!=null:
		drive(delta,x,-z,Input.is_key_pressed(KEY_SPACE))
		if request==KEY_E:
			exit_car()
	else:
		var vehicle = null
		var range_left = 5.6
		for car in cars:
			var d = car.body.position.distance_to(world.player.position)
			if car.parked and not car.sliding and d<range_left:
				vehicle = car
				range_left = d
		if vehicle!=null:
			prompt = "[E] Enter car     "
			if request==KEY_E:
				begin_boarding(vehicle)
				riding = vehicle
				world.player.hide()
				world.player.collision_mask = 0
				world.player.collision_layer = 0
				world.player.position = vehicle.body.position
				remaining = 0
		if nearest!=null:
			var i = nearest.block
			var who = nearest.title
			if nearest.member:
				who += "  /  "+world.GANGS[nearest.team]
			prompt += "[F] Talk to "+who
			if request==KEY_F:
				var line = "Try the next block over." if nearest.met else "You're on block %d." % (i+1)
				if nearest.member:
					line = world.war.org.talk(nearest)
				nearest.met = true
				if nearest.member:
					world.war.save_state()
				say(who+"   •   "+line)
	request = 0
	if riding!=null:
		prompt = "[Space] Brake     [E] Exit when stopped"
	return message if remaining>0 else prompt

