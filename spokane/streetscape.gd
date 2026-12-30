extends RefCounted

var pavement = preload("pavement.gd").new()
var furniture = preload("furniture.gd").new()
var junctions := {}
var crossings := 0
var equipment := 0
var relays := 0
var ducts := 0
var lamps := 0
var rng := RandomNumberGenerator.new()

func lighting(world):
	var forward_plus = RenderingServer.get_current_rendering_method() == "forward_plus"
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color("74899a")
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	# Keep team colors legible in the shade of the taller blocks.
	sky.ambient_light_color = Color("bedaff")
	sky.ambient_light_energy = 0.58
	if forward_plus:
		world.get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		sky.tonemap_mode = Environment.TONE_MAPPER_ACES
		sky.tonemap_exposure = 1.05
		sky.ssao_enabled = true
		sky.ssao_radius = 1.25
		sky.ssao_intensity = 1.55
		sky.ssao_power = 1.35
		sky.ssao_detail = 0.45
		sky.glow_enabled = true
		sky.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
		sky.glow_hdr_threshold = 1.25
		sky.glow_intensity = 0.38
	world.camera.environment = sky

	var sun := DirectionalLight3D.new()
	sun.name = "AfternoonSun"
	sun.light_color = Color("ffdfb3")
	sun.light_energy = 1.85 if forward_plus else 1.18
	sun.rotation_degrees = Vector3(-37,-38,0)
	sun.shadow_enabled = true
	# The street is roughly 34–95 m from the camera over the zoom range.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 165
	sun.directional_shadow_split_1 = 0.22
	sun.directional_shadow_split_2 = 0.39
	sun.directional_shadow_split_3 = 0.66
	sun.directional_shadow_blend_splits = true
	sun.shadow_normal_bias = 0.65
	sun.shadow_bias = 0.025
	sun.shadow_blur = 1.2
	world.add_child(sun)

# Decorative geometry never enters the physics mesh.
func box(w,p,size,tint):
	var x = Vector3.RIGHT*size.x*0.5
	var z = Vector3.BACK*size.z*0.5
	var y = Vector3.UP*size.y
	var corners = [p-x-z,p+x-z,p+x+z,p-x+z]
	for i in 4:
		var a = corners[i]
		var b = corners[i-1]
		w.quad(a,b,b+y,a+y,tint.darkened(0.13))
	w.quad(corners[0]+y,corners[1]+y,corners[2]+y,corners[3]+y,tint)

func lamp(w,base,side):
	var metal = Color("34424a")
	box(w,base,Vector3(0.42,0.46,0.42),metal)
	box(w,base,Vector3(0.16,4.6,0.16),metal)
	var top = base+Vector3.UP*4.55
	w.strip(top,top-side*1.65,0.16,metal)
	box(w,top-side*1.65,Vector3(0.66,0.18,0.55),Color("e6d6aa"))
	lamps += 1

func near_junction(p,limit):
	for node in junctions:
		if node.distance_squared_to(Vector2(p.x,p.z))<limit*limit:
			return true
	return false

func roads(w):
	var edges = {}
	for line in w.CITY.roads:
		for j in range(1,line.size()):
			var a = Vector2(line[j-1][0],line[j-1][1])
			var b = Vector2(line[j][0],line[j][1])
			if a==b:
				continue
			if not edges.has(a):
				edges[a] = {}
			if not edges.has(b):
				edges[b] = {}
			edges[a][b] = true
			edges[b][a] = true
	for point in edges:
		if edges[point].size()>=3:
			junctions[point] = edges[point].keys()
	pavement.build(w,self,edges)

func rooftop(w,poly,h,id):
	var interiors = Geometry2D.offset_polygon(poly,-3.3)
	if interiors.is_empty():
		return []
	var shape = interiors[0]
	var bounds = Rect2(shape[0],Vector2.ZERO)
	for point in shape:
		bounds = bounds.expand(point)
	var installed = []
	var target = clampi(int(bounds.get_area()/215)+1,1,10)
	for j in target*4:
		if installed.size()>=target:
			break
		var point = bounds.position+Vector2(rng.randf(),rng.randf())*bounds.size
		if not Geometry2D.is_point_in_polygon(point,shape):
			continue
		var crowded = false
		for other in installed:
			if other.distance_to(point)<4.95:
				crowded = true
				break
		if crowded:
			continue
		installed.append(point)
		var base = Vector3(point.x,h+0.01,point.y)
		if installed.size()>1 and (id+installed.size())%3!=0:
			w.facade.roof_module(w,id,base,id%3!=0)
			continue
		w.facade.tag(w,id,w.facade.METAL)
		box(w,base,Vector3(3.6,0.23,2.35),Color("373f49"))
		box(w,base+Vector3.UP*0.23,Vector3(3.3,0.96,2.05),Color("aeb6b3"))
		# Paired grilles use one panel each, replacing the old triangle fans.
		for dx in [-0.78,0.78]:
			var fan = base+Vector3(dx,1.20,0)
			var u = Vector3.RIGHT*0.735
			var v = Vector3.BACK*0.735
			w.facade.panel(w,id,w.facade.FAN,fan-u+v,fan+u+v,fan+u-v,fan-u-v,Color("97a7ad"))
		w.facade.tag(w,id,w.facade.METAL)
		for z in [-1.04,1.04]:
			var p = base+Vector3(0,0.39,z)
			for slat in 3:
				var q = p+Vector3.UP*slat*0.22
				w.quad(q-Vector3.RIGHT*1.38,q+Vector3.RIGHT*1.38,q+Vector3.RIGHT*1.38+Vector3.UP*0.12,q-Vector3.RIGHT*1.38+Vector3.UP*0.12,Color("36464b"))
		# Stay inside the existing 2.47 m exclusion radius. No extra RNG draws.
		if installed.size()==1 and id%3==0:
			relay(w,id,base+Vector3(-1.34,0,-1.58))
		else:
			duct(w,base)
		equipment += 1
	return installed

func duct(w,base):
	var steel = Color("77868a")
	box(w,base+Vector3(0.92,0.06,1.39),Vector3(0.62,0.53,0.75),steel)
	box(w,base+Vector3(-0.25,0.06,1.52),Vector3(1.76,0.53,0.49),steel)
	for x in [-1.05,-0.31,0.51]:
		box(w,base+Vector3(x,0.06,1.52),Vector3(0.084,0.57,0.55),Color("b3bcba"))
	ducts += 1

func relay(w,id,base):
	var steel = Color("58636a")
	box(w,base,Vector3(0.79,0.37,0.75),steel)
	box(w,base,Vector3(0.14,3.6,0.14),steel)
	box(w,base+Vector3.UP*2.36,Vector3(1.28,0.11,0.13),steel)
	for x in [-0.55,0.55]:
		box(w,base+Vector3(x,1.77,0),Vector3(0.22,1.31,0.36),Color("ded6c3"))
	w.facade.tag(w,id,w.facade.LIGHT)
	box(w,base+Vector3.UP*3.6,Vector3(0.2,0.23,0.2),Color("ff4927"))
	w.facade.tag(w,id,w.facade.METAL)
	relays += 1
