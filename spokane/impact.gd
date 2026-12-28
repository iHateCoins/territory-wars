extends Node3D

# Layers: 1 buildings, 2 vehicles, 4 pedestrians, 8 player, 16 pavement.
var city
var dolls := []
var spare := []
const POOL_SIZE = 4
var stunned := 0.0
var paused := false
var player_torso
var player_grace := 0.0

func setup(world):
	city = world
	var ground = StaticBody3D.new()
	ground.collision_layer = 16
	ground.collision_mask = 0
	var floor_shape = CollisionShape3D.new()
	floor_shape.shape = BoxShape3D.new()
	floor_shape.shape.size = Vector3(city.geo.size.x+120,1,city.geo.size.y+120)
	ground.position = Vector3(city.geo.size.x/2,-0.42,city.geo.size.y/2)
	ground.add_child(floor_shape)
	add_child(ground)
	var capsule = CapsuleShape3D.new()
	capsule.height = 1.9
	capsule.radius = 0.4
	for npc in city.life.walkers:
		var hit = AnimatableBody3D.new()
		hit.sync_to_physics = false
		hit.collision_layer = 4
		hit.collision_mask = 0
		var shape = CollisionShape3D.new()
		shape.shape = capsule
		shape.position.y = 1.05
		hit.add_child(shape)
		npc.body.add_child(hit)
		npc.hit = hit
		hit.set_meta("walker",npc.slot)
		npc.down = 0.0
		npc.grace = 0.0
		npc.body.visibility_changed.connect(sync_shape.bind(npc.body,hit))
		sync_shape(npc.body,hit)

	# Warm the meshes, shapes and joints before the first street impact.
	for i in POOL_SIZE:
		var rig = build_rig()
		add_child(rig)
		recycle(rig)

func recycle(rig):
	if spare.size()>=POOL_SIZE:
		rig.queue_free()
	else:
		remove_child(rig)
		spare.append(rig)

func _exit_tree():
	for rig in spare:
		rig.free()
	spare.clear()

func sync_shape(view,hit):
	hit.collision_layer = 4 if view.is_visible_in_tree() else 0

func piece(root,p,dims,tint,mass):
	var rb = RigidBody3D.new()
	rb.position = p
	rb.mass = mass
	rb.collision_layer = 0
	rb.collision_mask = 17
	rb.continuous_cd = true
	rb.set_meta("rest",p)
	rb.set_meta("coat",tint==Color.WHITE)
	rb.angular_damp = 1.8
	rb.physics_material_override = PhysicsMaterial.new()
	rb.physics_material_override.friction = 0.82
	var shape = CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = dims
	rb.add_child(shape)
	var view = MeshInstance3D.new()
	view.mesh = BoxMesh.new()
	view.mesh.size = dims
	var mat = StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	view.mesh.material = mat
	rb.add_child(view)
	root.add_child(rb)
	return rb

func build_rig():
	var root = Node3D.new()
	var tint = Color.WHITE
	var torso = piece(root,Vector3(0,1.26,0),Vector3(0.72,0.8,0.45),tint,9)
	var parts = [[Vector3(0,1.94,0),Vector3(0.48,0.51,0.46),Color("bb8362"),Vector3(0,1.67,0)]]
	for side in [-1,1]:
		parts.append([Vector3(side*0.5,1.22,0),Vector3(0.23,0.78,0.26),tint,Vector3(side*0.4,1.52,0)])
		parts.append([Vector3(side*0.2,0.51,0),Vector3(0.31,0.77,0.34),Color("203144"),Vector3(side*0.2,0.89,0)])
	for part in parts:
		var limb = piece(root,part[0],part[1],part[2],2)
		var pin = PinJoint3D.new()
		root.add_child(pin)
		pin.position = part[3]
		pin.node_a = pin.get_path_to(torso)
		pin.node_b = pin.get_path_to(limb)
	return root

func ragdoll(pos,tint,velocity,seconds):
	var root = build_rig() if spare.is_empty() else spare.pop_back()
	root.position = pos
	root.rotation.y = atan2(-velocity.x,-velocity.z)
	var torso = root.get_child(0)
	for rb in root.get_children():
		if rb is RigidBody3D:
			var p = rb.get_meta("rest")
			rb.transform = Transform3D(Basis.IDENTITY,p)
			rb.freeze = false
			rb.sleeping = false
			rb.linear_velocity = velocity
			rb.angular_velocity = Vector3.UP.cross(velocity.normalized())*4 if rb==torso else Vector3(2,p.x*3,p.x*7)
			if rb.get_meta("coat"):
				rb.get_child(1).mesh.material.albedo_color = tint
	add_child(root)
	dolls.append({"root":root,"time":seconds})
	return torso

func pause_motion(value):
	if value==paused:
		return
	paused = value
	for doll in dolls:
		for rb in doll.root.get_children():
			if rb is RigidBody3D:
				if value:
					rb.set_meta("motion",[rb.linear_velocity,rb.angular_velocity])
					rb.freeze = true
				else:
					rb.freeze = false
					rb.linear_velocity = rb.get_meta("motion")[0]
					rb.angular_velocity = rb.get_meta("motion")[1]

# Recover near the landed torso, with clearance for parked or passing cars.
func landing(point):
	var query = PhysicsShapeQueryParameters3D.new()
	query.shape = city.player.get_child(0).shape
	query.collision_mask = 15
	for r in [0,1,2,3,4,5]:
		for k in (1 if r==0 else 8):
			var candidate = Vector3(point.x,0,point.z)+Vector3.RIGHT.rotated(Vector3.UP,k*TAU/8)*r
			candidate = city.geo.clamp_point(candidate)
			query.transform = Transform3D(Basis.IDENTITY,candidate+Vector3.UP*1.05)
			if get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():
				return candidate
	return Vector3(point.x,0,point.z)

# A local neighbour grid keeps large crowds from stacking on one point.
func separate():
	var cells = {}
	for npc in city.life.walkers:
		var body = npc.body
		if not body.visible or body.position.distance_squared_to(city.player.position)>14400:
			continue
		var cell = Vector2i(floori(body.position.x),floori(body.position.z))
		for x in range(-1,2):
			for z in range(-1,2):
				var key = cell+Vector2i(x,z)
				if not cells.has(key):
					continue
				for other in cells[key]:
					var diff = body.position-other.position
					var d = diff.length()
					if d<0.86:
						var push = (diff/d if d>0.001 else Vector3.RIGHT)*(0.86-d)*0.5
						body.position += push
						other.position -= push
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(body)

func update(delta):
	player_grace = maxf(0,player_grace-delta)
	separate()

	if stunned>0:
		stunned = maxf(0,stunned-delta)
		if is_instance_valid(player_torso):
			var point = player_torso.global_position
			city.player.position = Vector3(point.x,0,point.z)
		if stunned==0:
			city.player.position = landing(city.player.position)
			recover_player()
			player_grace = 1.5
	for npc in city.life.walkers:
		if npc.grace>0:
			npc.grace = maxf(0,npc.grace-delta)
		if npc.down<=0:
			continue
		npc.down = maxf(0,npc.down-delta)
		if npc.down<=0 and npc.get("role","") not in ["dead","retired"]:
			npc.body.position = landing(npc.torso.global_position)
			npc.offset = npc.path.get_closest_offset(npc.body.position)
			npc.body.visible = npc.get("role","")!="crew" or city.life.riding==null
			npc.grace = 1.5

	for doll in dolls.duplicate():
		doll.time -= delta
		if doll.time<=0:
			recycle(doll.root)
			dolls.erase(doll)

func recover_player():
	stunned = 0
	city.player.show()
	city.player.collision_layer = 8
	city.player.collision_mask = 7

func strike(npc,velocity,player_driving=false):
	var speed = velocity.length()
	if speed<2.8:
		return
	var impulse = velocity.normalized()*minf(10,speed*0.62)+Vector3.UP*minf(4,speed*0.24)
	if npc==null:
		if stunned>0 or player_grace>0 or city.life.riding!=null:
			return
		var player = city.player
		stunned = 1.35
		player.hide()
		player.collision_layer = 0
		player.collision_mask = 0
		city.release_trigger()
		city.war.hp = maxf(0,city.war.hp-speed*2.6)
		player_torso = ragdoll(player.position,city.COLORS[city.war.org.team],impulse,stunned)
		return
	if not npc.body.visible or npc.grace>0 or npc.down>0:
		return
	if not npc.member and player_driving and speed>=10:
		city.life.pop.civilian_hit(npc,100,impulse)
		return
	if npc.member and npc.team!=city.war.org.team and player_driving:
		city.war.fronts.provoke(npc)
		city.war.damage(npc,speed*3.5,impulse)
		if npc.role=="dead":
			return
	npc.down = 2.2
	npc.body.hide()
	var tint = city.COLORS[npc.team] if npc.member else npc.coat
	npc.torso = ragdoll(npc.body.position,tint,impulse,npc.down)

func sweep(car,velocity,dt):
	if velocity.length_squared()<0.01:
		return
	var body = car.body
	var query = PhysicsShapeQueryParameters3D.new()
	query.shape = body.get_child(1).shape
	query.transform = body.get_child(1).global_transform
	query.motion = velocity*dt
	query.collision_mask = 12
	for match_data in get_world_3d().direct_space_state.intersect_shape(query,12):
		var hit = match_data.collider
		if hit==city.player:
			strike(null,velocity)
		elif hit.has_meta("walker"):
			var npc = city.life.walkers[hit.get_meta("walker")]
			if velocity.length()<2.8:
				npc.body.position += velocity*dt
			else:
				strike(npc,velocity,car==city.life.riding)

