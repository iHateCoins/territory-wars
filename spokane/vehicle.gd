extends MeshInstance3D

const Coach = preload("motorworks.gd")
var kind := 0
var roll := 0.0
var steering := 0.0
var braking := false
var previous := Transform3D.IDENTITY
var moving := false

func setup(chassis,model):
	mesh = chassis
	kind = model
	name = Coach.NAMES[kind]
	# Independent uniform state, shared geometry and shader across the fleet.
	material_override = mesh.surface_get_material(0).duplicate()
	custom_aabb = AABB(Vector3(-1.15,0,-2.25),Vector3(2.3,2.2,4.5))

func update_motion(now,dt,driver,turn,brake,in_traffic=true):
	var travel = now.origin-previous.origin
	var distance = travel.dot(-now.basis.z)
	var yaw = previous.basis.z.signed_angle_to(now.basis.z,Vector3.UP)
	previous = now
	if travel.length()>maxf(1.0,dt*38.0):
		distance = 0.0
		yaw = 0.0
	var active = absf(distance)>0.0001
	var target = -turn*0.47 if driver else 0.0
	if active:
		roll = fposmod(roll-distance/Coach.RADII[kind],TAU)
		material_override.set_shader_parameter("roll",roll)
		if not driver:
			target = clampf(atan(2.0*Coach.AXLE*yaw/distance),-0.47,0.47)
	if target!=steering:
		steering = move_toward(steering,target,dt*3.9)
		material_override.set_shader_parameter("steering",steering)
	var lights = brake if driver else (in_traffic and not active and (moving or braking))
	if lights!=braking:
		braking = lights
		material_override.set_shader_parameter("braking",lights)
	moving = active
