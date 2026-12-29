extends RefCounted

var junctions := {}
var crossings := 0
var equipment := 0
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
	w.batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	w.quad(Vector3.ZERO,Vector3(w.geo.size.x,0,0),Vector3(w.geo.size.x,0,w.geo.size.y),Vector3(0,0,w.geo.size.y),Color("747771"))
	for line in w.CITY.roads:
		var progress = 0.0
		for j in range(1,line.size()):
			var a = w.v(line[j-1],0.03)
			var b = w.v(line[j],0.03)
			var axis = (b-a).normalized()
			var side = axis.cross(Vector3.UP)
			var length = a.distance_to(b)
			w.strip(a-axis*2,b+axis*2,16,Color("b3aca1"))
			for sign_value in [-1,1]:
				var offset = side*5.64*sign_value+Vector3.UP*0.012
				w.strip(a+offset,b+offset,0.25,Color("d9d0bd"))
			var lift = Vector3.UP*0.04
			w.strip(a-axis*2+lift,b+axis*2+lift,11,Color("404752"))
			var k = fposmod(-progress,6.0)
			while k<length:
				var center = a+axis*k+Vector3.UP*0.075
				if not near_junction(center,11.5):
					w.strip(center-axis*1.32,center+axis*1.32,0.15,Color("efc576"))
				k += 6
			for n in range(0,int(length),3):
				var p = a+axis*n
				if near_junction(p,11):
					continue
				for sign_value in [-1,1]:
					var edge = side*sign_value
					var curb = p+edge*5.8+Vector3.UP*0.013
					w.strip(curb,curb+edge*2.15,0.045,Color("817e78"))
					if n%33==12 and n+5<length:
						lamp(w,p+edge*5.95,edge)
						if sign_value==1:
							box(w,p+edge*5.97+axis*2.3,Vector3(0.61,0.91,0.61),Color("326258"))
			progress += length
	for point in junctions:
		var base = Vector3(point.x,0.115,point.y)
		for tip in junctions[point]:
			var axis = Vector3(tip.x-point.x,0,tip.y-point.y).normalized()
			var side = axis.cross(Vector3.UP)
			var mid = base+axis*7.55
			var blocked = false
			for other in junctions:
				if other!=point and other.distance_to(Vector2(mid.x,mid.z))<10:
					blocked = true
					break
			if blocked:
				continue
			for n in range(-5,6):
				var p = mid+side*n*0.91
				w.strip(p-axis*1.02,p+axis*1.02,0.46,Color("e2e1d5"))
			crossings += 1
	w.finish_batch(false,false)

func rooftop(w,poly,h):
	var interiors = Geometry2D.offset_polygon(poly,-3.3)
	if interiors.is_empty():
		return
	var shape = interiors[0]
	var bounds = Rect2(shape[0],Vector2.ZERO)
	for point in shape:
		bounds = bounds.expand(point)
	var installed = []
	for j in clampi(int(bounds.get_area()/425)+1,1,5):
		var point = bounds.position+Vector2(rng.randf(),rng.randf())*bounds.size
		if not Geometry2D.is_point_in_polygon(point,shape):
			continue
		var crowded = false
		for other in installed:
			if other.distance_to(point)<4.5:
				crowded = true
				break
		if crowded:
			continue
		installed.append(point)
		var base = Vector3(point.x,h+0.01,point.y)
		box(w,base,Vector3(3.6,0.23,2.35),Color("373f49"))
		box(w,base+Vector3.UP*0.23,Vector3(3.3,0.96,2.05),Color("aeb6b3"))
		for dx in [-0.78,0.78]:
			var fan = base+Vector3(dx,1.21,0)
			for k in 12:
				var angle = TAU*k/12
				var next = TAU*(k+1)/12
				w.tri(fan,fan+Vector3(cos(angle),0,sin(angle))*0.62,fan+Vector3(cos(next),0,sin(next))*0.62,Color("45505a"))
			box(w,fan+Vector3.UP*0.018,Vector3(0.31,0.04,0.31),Color("818987"))
		equipment += 1

func frontage(w,a,b,outer,index):
	var axis = (b-a).normalized()
	var p = (a+b)*0.5+outer*0.09
	var y = Vector3.UP
	w.quad(p-axis,p+axis,p+axis+y*2.65,p-axis+y*2.65,Color("24303a"))
	var top = p+y*2.8
	var tint = [Color("38786f"),Color("bc583f"),Color("c39348"),Color("405477")][index%4]
	w.quad(top-axis*2,top+axis*2,top+axis*2+outer*1.35-y*0.4,top-axis*2+outer*1.35-y*0.4,tint)

