extends Node

# Block boundaries are the street centerlines. Each service address uses
# the nearest curb here, independent of the pedestrian navigation mesh.
const Gear = preload("inventory.gd")
const SPEED = 11.0
var q
var roads = AStar2D.new()
var points = {}
var depot = -1
var jobs = []
var vans = []
var next_service = 15.0
var serial = 0

func vertex(p):
	var key = Vector2i((p*100).round())
	if not points.has(key):
		var id = points.size()
		points[key] = id
		roads.add_point(id,p)
		if depot<0 or p.x<roads.get_point_position(depot).x:
			depot = id
	return points[key]

func setup(owner_q):
	q = owner_q
	for poly in q.city.blocks:
		for j in poly.size():
			var a = poly[j-1]
			var b = poly[j]
			var last = vertex(a)
			var steps = maxi(1,ceili(a.distance_to(b)/4.0))
			for k in range(1,steps+1):
				var id = vertex(a.lerp(b,float(k)/steps))
				if last!=id and not roads.are_points_connected(last,id):
					roads.connect_points(last,id)
				last = id

func stop(i):
	if i<0:
		return depot
	var p = q.s.door(i)
	return roads.get_closest_point(Vector2(p.x,p.z))

func held_cash():
	var amount = 0
	for job in jobs:
		amount += job.cut+job.supplier+job.contract
	return amount

func pack():
	return {"jobs":jobs,"next":next_service,"serial":serial}

func restore(data):
	next_service = data.next
	serial = int(data.serial)
	for job in data.jobs:
		for key in ["team","src","dst","serial"]:
			job[key] = int(job[key])
		spawn(job)

func spawn(job):
	var body = CharacterBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	body.set_meta("freight",job.serial)
	var view = q.w.life.appearance(true,Color("2fc3af"),1)
	body.add_child(view)
	var collision = CollisionShape3D.new()
	collision.shape = BoxShape3D.new()
	collision.shape.size = Vector3(1.94,1.8,4.36)
	collision.position.y = 0.93
	body.add_child(collision)
	var label = Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 3
	label.font_size = 30
	label.pixel_size = 0.028
	label.modulate = q.MINT
	label.visibility_range_end = 110
	body.add_child(label)
	q.city.add_child(body)
	jobs.append(job)
	vans.append(body)
	pose(job,body,0.01)
	view.previous = body.transform

func pose(job,body,dt):
	var a = job.route[int(job.leg)]
	var b = job.route[int(job.leg)+1]
	var p = q.city.v(a)
	var end = q.city.v(b)
	var dir = p.direction_to(end)
	body.position = p.move_toward(end,job.distance)
	if dir.length_squared()>0:
		body.rotation.y = atan2(-dir.x,-dir.z)
	body.get_child(0).update_motion(body.transform,dt,false,0,false)
	var dest = job.src if job.back else job.dst
	body.get_child(2).text = "DEADDROP   /   "+("DEPOT" if dest<0 else "#%02d" % (dest+1))

func dispatch(g,src,dst,contract=0):
	if src>=0 and not q.ready_site(src,g):
		return false
	if contract==0 and not q.ready_site(dst,g):
		return false
	var path = roads.get_point_path(stop(src),stop(dst))
	if path.is_empty():
		return false
	var route = []
	for point in path:
		route.append([point.x,point.y])
	if route.size()==1:
		route.append(route[0])
	serial += 1
	var job = {"team":g,"src":src,"dst":dst,"serial":serial,"distance":0.0,"leg":0,
		"back":false,"route":route,"kit":Gear.empty(),"cut":0,"supplier":0,"contract":contract}
	if contract==0:
		var store = q.shops[dst]
		var target = Gear.STOCK if src<0 else Gear.SATELLITE
		for j in 4:
			var key = Gear.ITEMS[j]
			var need = maxi(0,target[j]-store.kit[key])
			if src<0:
				job.kit[key] = need
			else:
				Gear.transfer(q.shops[src].kit,job.kit,key,need)
		if job.kit==Gear.empty() and store.cut+store.supplier==0:
			return false
	spawn(job)
	q.w.dirty = true
	return true

func plan():
	for i in q.shops:
		var store = q.shops[i]
		var g = store.team
		if jobs.any(func(job):return job.dst==i and not job.back):
			continue
		var hq = q.s.base_for(g)
		if hq<0:
			continue
		dispatch(g,-1 if i==hq else hq,i)

func unload(job):
	var dst = job.src if job.back else job.dst
	if dst<0:
		# Only the outside wholesaler removes cash from the city.
		q.s.ledger.expenses += job.supplier
		return true
	if job.contract>0:
		var site = q.w.projects.sites.get(dst,{})
		if site.get("shipment",-1)==job.serial:
			site.erase("shipment")
		q.s.ledger.spent += job.contract
		return true
	if not q.shops.has(dst) or q.shops[dst].team!=job.team:
		spill(job,q.city.v(job.route.back()))
		return true
	var store = q.shops[dst]
	for key in Gear.ITEMS:
		Gear.transfer(job.kit,store.kit,key,job.kit[key])
	if job.back:
		store.supplier += job.supplier
		q.s.treasury[job.team] += job.cut
		return true
	job.supplier = store.supplier
	store.supplier = 0
	if job.src<0:
		q.s.treasury[job.team] += store.cut
	else:
		job.cut = store.cut
	store.cut = 0
	job.back = true
	job.route.reverse()
	job.distance = 0.0
	job.leg = 0
	return false

func spill(job,p):
	var box = q.bundle()
	box.kit = job.kit
	box.money = job.cut+job.supplier+job.contract
	q.place(box,p)
	if job.contract>0 and q.w.projects.sites.get(job.dst,{}).get("shipment",-1)==job.serial:
		q.w.projects.cancel_shipment(job.dst)

func remove(j):
	vans[j].collision_layer = 0
	vans[j].queue_free()
	vans.remove_at(j)
	jobs.remove_at(j)
	q.w.dirty = true

func hit(body):
	var j = vans.find(body)
	if j>=0 and q.w.life.damage_rng.randf()<q.w.life.DISABLE_CHANCE:
		spill(jobs[j],body.position)
		remove(j)

func tick(dt):
	if q.s.elapsed>=next_service:
		next_service = q.s.elapsed+45
		plan()
	for j in range(jobs.size()-1,-1,-1):
		var job = jobs[j]
		var step = SPEED*dt
		while step>0:
			var a = q.city.v(job.route[job.leg])
			var b = q.city.v(job.route[job.leg+1])
			var left = maxf(0,a.distance_to(b)-job.distance)
			if step<left:
				job.distance += step
				break
			step -= left
			job.distance = 0.0
			if job.leg+2<job.route.size():
				job.leg += 1
				continue
			var dst = job.src if job.back else job.dst
			if q.w.fronts.battles.has(dst):
				job.distance = a.distance_to(b)
				break
			q.w.dirty = true
			if unload(job):
				remove(j)
			break
		if j<jobs.size() and is_same(jobs[j],job):
			pose(job,vans[j],dt)
