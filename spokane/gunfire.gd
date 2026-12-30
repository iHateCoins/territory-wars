extends Node3D

# Visual clock follows War.tick, including the map pause. No physics bodies,
# game RNG draws, timers or nodes are created on a shot.
const BURSTS = 24
const LIGHTS = 4
const BRASS = 96
const TRACES = 128
const FLASH_TIME = 0.064
const SMOKE_TIME = 0.52
const REST_Y = 0.145
const UP = Vector3.UP
var bursts = []
var lights = []
var shells = []
var next_burst = 1
var next_shell = 0
var next_light = 1
var remaining = 0.0
var traces = MultiMesh.new()
var rng = RandomNumberGenerator.new()

func instance(geometry):
	var node = MeshInstance3D.new()
	node.mesh = geometry
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.hide()
	add_child(node)
	return node

func luminous():
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return mat

# Positive local Z runs from the chamber toward the target.
func geometry(flare):
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(luminous())
	var count = 10 if flare else 6
	for i in count:
		var a = TAU*i/count
		var b = TAU*(i+1)/count
		var radius = 0.235 if flare else 0.054
		var z = 0.21 if flare else -0.13
		var left = Vector3(cos(a)*radius,sin(a)*radius,z)
		var right = Vector3(cos(b)*radius,sin(b)*radius,z)
		for end in 2:
			var tip = Vector3(0,0,float(end) if flare else -float(end))
			var edge = Color(1,0.54,0.08,0.45) if flare else Color(1,1,1,0.95)
			if flare and end==1:
				tip = (left+right)*0.76 if i%2 else tip
				tip.z = 0.48 if i%2 else 1.0
			st.set_color(edge)
			st.add_vertex(left)
			st.add_vertex(right)
			st.set_color(Color(1,0.46,0.08,0.0) if end==1 else Color.WHITE)
			st.add_vertex(tip)
	return st.commit()

func _ready():
	rng.seed = 81001
	var flame = geometry(true)
	var mist = GradientTexture2D.new()
	mist.width = 64
	mist.height = 64
	mist.fill = GradientTexture2D.FILL_RADIAL
	mist.fill_from = Vector2(0.5,0.5)
	mist.fill_to = Vector2(1,0.5)
	mist.gradient = Gradient.new()
	mist.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0)])
	for i in BURSTS:
		var puff = Sprite3D.new()
		puff.texture = mist
		puff.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		puff.hide()
		add_child(puff)
		bursts.append({"flare":instance(flame),"puff":puff,"age":SMOKE_TIME})
	for i in LIGHTS:
		var light = OmniLight3D.new()
		light.light_color = Color("ffac52")
		light.omni_range = 3.6
		light.shadow_enabled = false
		light.hide()
		add_child(light)
		lights.append({"node":light,"age":FLASH_TIME})
	var casing = CylinderMesh.new()
	casing.radial_segments = 8
	casing.rings = 0
	casing.height = 0.105
	casing.top_radius = 0.028
	casing.bottom_radius = 0.03
	var brass = StandardMaterial3D.new()
	brass.albedo_color = Color("efb648")
	brass.metallic = 0.52
	brass.roughness = 0.31
	casing.material = brass
	for i in BRASS:
		shells.append({"node":instance(casing),"life":0.0})
	traces.transform_format = MultiMesh.TRANSFORM_3D
	traces.use_colors = true
	traces.mesh = geometry(false)
	traces.instance_count = TRACES
	traces.visible_instance_count = 0
	var trails = MultiMeshInstance3D.new()
	trails.multimesh = traces
	trails.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trails)

# Reserve slot zero for the player during simultaneous volleys.
func emit_shot(muzzle,dir,personal=false):
	remaining = 7.0
	var side = dir.cross(UP).normalized()
	var frame = Basis(-side,UP,dir)
	var burst = bursts[0 if personal else next_burst]
	if not personal: next_burst = 1+next_burst%(BURSTS-1)
	burst.age = 0.0
	burst.flare.transform = Transform3D(frame.scaled_local(Vector3(1,1,rng.randf_range(0.71,1.09))),muzzle)
	burst.flare.show()
	burst.puff.position = muzzle+dir*0.21
	burst.puff.pixel_size = 0.005
	burst.puff.modulate = Color(0.83,0.82,0.76,0.4)
	burst.puff.show()
	burst.drift = UP*0.91+dir*1.17+side*rng.randf_range(-0.52,0.52)
	var lamp = lights[0 if personal else next_light]
	if not personal: next_light = 1+next_light%(LIGHTS-1)
	lamp.age = 0.0
	lamp.node.position = muzzle
	lamp.node.light_energy = 5.5
	lamp.node.show()
	var shell = shells[next_shell]
	next_shell = (next_shell+1)%BRASS
	shell.life = 7.0
	shell.bounces = 0
	shell.node.transform = Transform3D(frame,muzzle-dir*0.21)
	shell.node.show()
	shell.velocity = side*rng.randf_range(1.4,2.3)+UP*rng.randf_range(1.2,2.1)-dir*rng.randf_range(0.25,0.9)
	shell.spin = rng.randf_range(13,24)

func step_shell(shell,dt):
	shell.life -= dt
	var node = shell.node
	if shell.life<=0:
		node.hide()
		return
	if shell.bounces>=3: return
	node.position += shell.velocity*dt-UP*4.905*dt*dt
	shell.velocity.y -= 9.81*dt
	node.rotate_object_local(Vector3.RIGHT,shell.spin*dt)
	if node.position.y<=REST_Y:
		node.position.y = REST_Y
		shell.velocity *= Vector3(0.61,-0.36,0.61)
		shell.spin *= 0.57
		shell.bounces += 1
		if shell.bounces==3:
			node.rotation = Vector3(PI/2,rng.randf()*TAU,0)

func advance(dt):
	if remaining<=0: return
	remaining -= dt
	for lamp in lights:
		if lamp.age>=FLASH_TIME: continue
		lamp.age += dt
		lamp.node.visible = lamp.age<FLASH_TIME
		lamp.node.light_energy = 5.5*pow(maxf(0,1-lamp.age/FLASH_TIME),2)
	for burst in bursts:
		if burst.age>=SMOKE_TIME: continue
		burst.age += dt
		burst.flare.visible = burst.age<FLASH_TIME
		var t = minf(1,burst.age/SMOKE_TIME)
		burst.puff.visible = t<1
		burst.puff.position += burst.drift*dt
		burst.puff.pixel_size = 0.005+0.023*t
		burst.puff.modulate.a = 0.4*(1-t)*(1-t)
	for shell in shells:
		if shell.life>0: step_shell(shell,dt)

func trace(shots,focus):
	var count = 0
	# When overloaded, draw personal rounds first. Keep all real shots active.
	var overflow = shots.size()>TRACES
	for phase in (2 if overflow else 1):
		for shot in shots:
			if count==TRACES: break
			if overflow and shot.personal!=(phase==0): continue
			if shot.pos.distance_squared_to(focus)>14400.0: continue
			var dir = shot.dir
			var length = minf(shot.speed*0.044,maxf(0.0,(1.55-shot.time)*shot.speed-0.84))
			if length<0.02: continue
			var frame = Basis(UP.cross(dir).normalized(),UP,dir*length)
			traces.set_instance_transform(count,Transform3D(frame,shot.pos+UP*1.3))
			traces.set_instance_color(count,shot.color.lerp(Color.WHITE,0.29))
			count += 1
	traces.visible_instance_count = count
