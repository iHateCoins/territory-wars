extends MeshInstance3D

const Pattern = preload("tailor.gd")
const X = Vector3.RIGHT
const Y = Vector3.UP
const Z = Vector3.BACK
var rig: Skeleton3D
var armed = false
var hero = false
var style = 0
var last = Vector3.INF
var phase = 0.0
var clock = 0.0
var speed = 0.0
var turn = 0.0
var kick = 0.0
var alert = 0.0
var ready_weight = 0.0
var elapsed = 0.0

func dress(cache,paint,member,index,player=false):
	armed = member
	hero = player
	style = index%8
	var key = str("human/",paint.to_html(),"/",member,"/",style,"/",hero)
	if not cache.has(key):
		cache[key] = Pattern.new().make(paint,member,style,hero)
	mesh = cache[key]
	custom_aabb = AABB(Vector3(-1,-0.25,-1.3),Vector3(2,2.65,2.6))
	if not rig:
		phase = index*2.39996
		clock = phase
		ready_weight = 1.0 if hero else 0.0

func bind_rig():
	if rig: return
	rig = Skeleton3D.new()
	rig.name = "Rig"
	add_child(rig)
	for i in Pattern.NAMES.size():
		rig.add_bone(Pattern.NAMES[i])
		var parent = Pattern.PARENT[i]
		var offset = Pattern.REST[i]
		if parent>=0:
			rig.set_bone_parent(i,parent)
			offset -= Pattern.REST[parent]
		rig.set_bone_rest(i,Transform3D(Basis.IDENTITY,offset))
	rig.reset_bone_poses()
	skin = rig.create_skin_from_rest_transforms()
	skeleton = get_path_to(rig)

func fire(direction):
	rotation.y = atan2(-direction.x,-direction.z)
	kick = 1.0
	alert = 1.15
	ready_weight = 1.0

# Match the front face of the slide in Tailor, even on the first NPC shot.
func muzzle_position():
	pose(0.0,Vector3.ZERO)
	return global_transform*rig.get_bone_global_pose(15)*Vector3(0,0.103,-0.27)

func advance(dt,point,distance_sq):
	if not visible or distance_sq>14400.0:
		last = Vector3.INF
		kick = 0.0
		alert = 0.0
		return
	elapsed += dt
	if not hero and distance_sq>1600 and elapsed<0.05 and kick<=0:
		return
	var travel = Vector3.ZERO if last==Vector3.INF else point-last
	last = point
	travel.y = 0
	if travel.length()>elapsed*16.0: travel = Vector3.ZERO
	if not hero and travel.length_squared()>0.000001 and alert<=0:
		rotation.y = atan2(-travel.x,-travel.z)
	pose(elapsed,basis.inverse()*travel/elapsed)
	elapsed = 0.0

# Two-link IK. The pole supplies a preferred bend direction in parent space.
func solve(start,target,pole,a,b):
	var len = clampf(target.length(),absf(a-b)+0.001,a+b-0.0001)
	var line = target.normalized()
	var along = (a*a+len*len-b*b)/(2.0*len)
	var bend = (pole-line*pole.dot(line)).normalized()
	var mid = line*along+bend*sqrt(maxf(0,a*a-along*along))
	var upper = Quaternion(Vector3.DOWN,mid.normalized())
	var lower = Quaternion(Vector3.DOWN,(line*len-mid).normalized())
	rig.set_bone_pose_rotation(start,upper)
	rig.set_bone_pose_rotation(start+1,upper.inverse()*lower)
	return lower

func pose(dt,velocity,crouch=0.0):
	bind_rig()
	clock += dt
	alert = maxf(0,alert-dt)
	rig.set_bone_pose_scale(15,Vector3.ONE if armed else Vector3.ONE*0.0001)
	var aiming = armed and (alert>0 or (hero and velocity.length()<7))
	ready_weight = move_toward(ready_weight,float(aiming),dt*6)
	speed = lerpf(speed,minf(velocity.length(),10),1.0-exp(-dt*16))
	var move = smoothstep(0.05,1.5,speed)
	var run = smoothstep(2.1,6.8,speed)
	var target_yaw = atan2(-velocity.x,absf(velocity.z)) if move>0 else 0.0
	if velocity.z>0.0: target_yaw = -target_yaw
	# Keep the same lead foot through the sideways/backpedal boundary.
	if absf(velocity.z)<absf(velocity.x)*0.25:
		target_yaw = signf(turn)*absf(target_yaw) if absf(turn)>0.1 else -signf(velocity.x)*absf(target_yaw)
	turn = lerp_angle(turn,clampf(target_yaw,-0.82,0.82)*move,1.0-exp(-dt*14))
	var heading = velocity.rotated(Y,-turn).normalized()
	phase = fmod(phase+dt*TAU*minf(speed/(1.48+run*1.95),2.48),TAU)
	var breath = sin(clock*2.6)*0.009
	var bounce = move*(0.035+0.055*run)
	var drop = 0.042+bounce*cos(phase)*cos(phase)+0.31*crouch
	var sway = 0.027*sin(phase)*move
	var hips = Quaternion(Y,turn)
	rig.set_bone_pose_position(0,Pattern.REST[0]+Vector3(sway,-drop,0))
	rig.set_bone_pose_rotation(0,hips)
	var twist = 0.11*cos(phase)*move*(1.0-ready_weight)
	var lean = -0.066-run*0.25*(1.0-ready_weight)-0.48*crouch+breath+kick*0.06
	var torso = Quaternion(Y,twist)*Quaternion(X,lean)
	rig.set_bone_pose_rotation(1,hips.inverse()*torso)
	rig.set_bone_pose_rotation(2,Quaternion(X,-lean*0.76+breath)*Quaternion(Y,-twist))
	for side in 2:
		var s = side*2-1
		var leg = 3+3*side
		var swing = sin(phase)*s
		var lift = maxf(0,s*cos(phase))
		var reach = (0.335+run*0.117)*move*swing
		var target = heading*reach+Vector3(-sway,-0.835+drop+lift*move*(0.139+run*0.161),0.0)
		# A sidestep widens and closes the stance without crossing the ankles.
		target.x = s*maxf(-0.047,target.x*s)
		target.z -= 0.10*crouch
		var shin = solve(leg,target,-Z,0.425,0.41)
		rig.set_bone_pose_rotation(leg+2,shin.inverse()*Quaternion(X,-lift*run*0.48))
		if not armed:
			var arm = 9+side*3
			rig.set_bone_pose_rotation(arm,Quaternion(Z,s*0.146)*Quaternion(X,-swing*move*(0.45+run*0.47)-0.12))
			rig.set_bone_pose_rotation(arm+1,Quaternion(X,0.27+0.85*run))
	if armed:
		var grip = Vector3(0.114,1.232,-0.37).lerp(Pattern.REST[15],ready_weight)
		grip += Vector3(0,kick*0.092,-0.001+kick*0.091)
		var pitch = lerpf(-0.61,-lean,ready_weight)+kick*0.345
		rig.set_bone_pose_position(15,grip-Pattern.REST[1])
		rig.set_bone_pose_rotation(15,Quaternion(X,pitch))
		for side in 2:
			var s = side*2-1
			var arm = 9+side*3
			var wrist = grip+Vector3(s*0.045,-0.025,0.071 if side else 0.019)
			var lower = solve(arm,wrist-Pattern.REST[arm],Vector3(s*0.79,-1,0.3),0.32,0.28)
			rig.set_bone_pose_rotation(arm+2,lower.inverse()*Quaternion(X,1.4+pitch))
	kick = maxf(0,kick-dt*5.6)

# Map the existing six rigid bodies to the same skinned surface. Keep the
# secondary joints slightly bent and hide the pistol while incapacitated.
func fall(parts):
	var torso = parts[0]
	var frame = torso.basis.orthonormalized()
	rig.set_bone_pose_position(0,torso.position+frame*(Pattern.REST[0]-torso.get_meta("rest")))
	rig.set_bone_pose_rotation(0,frame.get_rotation_quaternion())
	for j in 5:
		var bone = [2,9,3,12,6][j]
		var relative = frame.inverse()*parts[j+1].basis.orthonormalized()
		rig.set_bone_pose_rotation(bone,relative.get_rotation_quaternion())
		if j>0:
			rig.set_bone_pose_rotation(bone+1,Quaternion(X,0.32 if j%2 else -0.28))
	rig.set_bone_pose_scale(15,Vector3.ONE*0.001)
