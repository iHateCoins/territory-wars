extends RefCounted

# UV.x is always the building ID, shared with the original occlusion mask.
# UV.y selects the surface. Only the original building shell has tag zero.
const CORNERS = [Vector2(0,1),Vector2(1,1),Vector2(1,0),Vector2(0,0)]
const SHOPS = [[4,0,6,4],[1,4,6,1],[6,0,7,1],[6,4,0,0]]
const TRIM = 1
const WINDOW = 2 # eight cells, including the ground-floor storefronts
const LIGHT = 10
const SOLAR = 11
const SKYLIGHT = 12
const METAL = 13
const FAN = 14
const Y = Vector3.UP
const DARK = Color("293239")
const TRIMS = [Color("c6ad8c"),Color("a39c8c"),Color("52616c"),Color("96785c")]
const ACCENTS = [Color("f5a757"),Color("80cec0"),Color("69dded"),Color("ff7856")]
var ads = preload("billboards.gd").new()
var openings := 0
var entries := 0
var skylights := 0
var panels := 0

# A small, consistent palette per footprint. Leave gameplay RNG untouched.
func shell(w,id,poly,info,roof):
	var up = Y*(info.floors*3.1)
	var wall = [Color("f1c3ae"),Color("ede0ca"),Color("e7e7da") if info.floors>=4 else Color("ffd7ab"),Color("b99080")][info.style]
	var metal = (id*7+w.profile.seed)%5==0
	var indices = Geometry2D.triangulate_polygon(poly)
	w.batch.set_uv(Vector2(id,0))
	w.batch.set_uv2(Vector2(3 if metal else 2,0))
	for j in range(0,indices.size(),3):
		w.tri(w.v(poly[indices[j]])+up,w.v(poly[indices[j+1]])+up,w.v(poly[indices[j+2]])+up,roof)
	for j in poly.size():
		var a = w.v(poly[j])
		var b = w.v(poly[j-1])
		w.batch.set_uv2(Vector2(0 if info.style in [0,3] else 1,0))
		w.quad(a,b,b+up,a+up,wall)
		# Keep the exact positions and triangle order of the collision shell.
		w.batch.set_uv2(Vector2(4,0))
		w.strip(a+up+Y*0.04,b+up+Y*0.04,0.55,DARK)

func tag(w,id,surface):
	w.batch.set_uv(Vector2(id,surface))

# Explicit window coordinates avoid distortion on oblique OSM edges.
func panel(w,id,surface,a,b,c,d,tint):
	tag(w,id,surface)
	w.batch.set_color(tint.srgb_to_linear() if w.linear_palette else tint)
	w.batch.set_normal((b-a).cross(c-a).normalized())
	var points = [a,b,c,d]
	for i in [0,1,2,2,3,0]:
		w.batch.set_uv2(CORNERS[i])
		w.batch.add_vertex(points[i])

func ledge(w,a,b,outward,depth,height,tint):
	var lip = outward*depth
	w.quad(a,b,b+lip,a+lip,tint)
	w.quad(a+lip,b+lip,b+lip-Y*height,a+lip-Y*height,tint.darkened(0.18))

# Narrow tower fins follow the local tangent, including on rounded corners.
func pier(w,p,axis,outward,rise,width,depth,tint):
	var left = p-axis*width*0.5
	var right = p+axis*width*0.5
	var q = outward*depth
	w.quad(left+q,right+q,right+q+rise,left+q+rise,tint)
	for edge in [left,right]:
		w.quad(edge,edge+q,edge+q+rise,edge+rise,tint.darkened(0.18))

func elevation(w,id,a,b,outward,info,j):
	var length = a.distance_to(b)
	if length < 0.02:
		return
	var axis = a.direction_to(b)
	var trim = TRIMS[info.style]
	var top = Y*(info.floors*3.1)
	var salt = id*41+j*17+w.profile.seed
	# Raised coping, interior flashing and the projecting cornice.
	tag(w,id,METAL)
	var u = a+top+Y*0.39
	var v = b+top+Y*0.39
	var lip = outward*0.16
	w.quad(u-lip,v-lip,v-lip-Y*0.38,u-lip-Y*0.38,DARK)
	w.quad(u+lip,v+lip,v+lip-Y*0.38,u+lip-Y*0.38,trim)
	w.quad(u-lip,v-lip,v+lip,u+lip,trim.lightened(0.25))
	ledge(w,a+top,b+top,outward,0.31,0.17,trim)
	if length < 0.85:
		return
	var concrete = info.style==2
	var tower = concrete and info.floors>=4
	var spacing = [3.9,3.65,3.8 if tower else 4.3,4.15][info.style]
	var bays = maxi(1,floori(length/spacing))
	var pitch = length/bays
	var entrance = floori(bays*0.5)
	var shop = length>=10.0
	var edge_info = w.war.impacts.surfaces.register(id,a,b,info.style,shop,pitch)
	var ledge_color = trim if not concrete else DARK
	if tower and length>=2.8:
		tag(w,id,TRIM)
		for k in range(1,bays):
			pier(w,a+axis*pitch*k+Y*2.95,axis,outward,top-Y*3.0,0.46,0.34,Color("c2ad8e"))
	tag(w,id,TRIM)
	w.quad(a+outward*0.03,b+outward*0.03,b+outward*0.03+Y*0.47,a+outward*0.03+Y*0.47,DARK)
	for level in info.floors:
		var ground = level==0 and shop
		var sill = 3.1*level+(0.34 if ground else 0.67)
		var height = 2.31 if ground else 1.84
		if concrete and not ground:
			height = 1.93 if tower else 1.57
			sill = 3.1*level+(0.62 if tower else 0.83)
		if not concrete and not ground:
			tag(w,id,TRIM)
			ledge(w,a+Y*sill,b+Y*sill,outward,0.19,0.105,ledge_color)
		for k in bays:
			var key = salt+level*157+k*31
			var door = ground and k==entrance
			# Leave solid service bays between storefronts.
			if concrete and ground and not door and abs(k-entrance)>1 and (k+salt)%4==0:
				w.ink.wall(id,a+axis*pitch*(k+0.5),axis,outward,pitch)
				continue
			var tile = [0,1,1 if tower else 0,0][info.style]
			if ground:
				tile = 5 if door else SHOPS[info.style][(salt+floori(k*0.5))%4]
			elif key%11==1:
				tile = 3
			elif tower and key%5==0:
				tile = 2
			elif key%4==0:
				tile = 1
			var center = a+axis*pitch*(k+0.5)+outward*0.062
			var bottom = center+Y*(0.12 if door else sill)
			var upper = center+Y*(sill+height)
			var half_width = minf(pitch*(0.43 if ground or length<2.8 else [0.30,0.37,0.45,0.28][info.style]),1.95)
			if concrete:
				var fraction = 0.29 if tower else 0.245
				if ground:
					fraction = 0.35 if door else 0.30
				half_width = minf(pitch*fraction,1.48 if ground else 1.16)
			var span = axis*half_width
			if level==0:
				# Atlas cell six is the closed metal shutter.
				edge_info.panels.append(Vector4(pitch*(k+0.5),-half_width if tile==6 else half_width,bottom.y,upper.y))
			if concrete and not ground:
				tag(w,id,TRIM)
				var frame = span+axis*minf(0.105,pitch*0.08)
				var low = bottom-Y*0.08-outward*0.032
				var high = upper+Y*0.10-outward*0.032
				w.quad(low-frame,low+frame,high+frame,high-frame,DARK)
				ledge(w,low-frame,low+frame,outward,0.23,0.11,Color("ab9c85"))
				if not tower:
					ledge(w,high-frame,high+frame,outward,0.26,0.13,DARK)
			panel(w,id,WINDOW+tile,bottom-span,bottom+span,upper+span,upper-span,Color.WHITE)
			openings += 1
			if door:
				entries += 1
				tag(w,id,METAL)
				var end = axis*minf(pitch*0.65,2.7)
				var edge = center+Y*2.91
				ledge(w,edge-end,edge+end,outward,1.27,0.22,DARK)
				var bar = edge+outward*1.285-Y*0.065
				tag(w,id,LIGHT)
				w.quad(bar-end,bar+end,bar+end-Y*0.085,bar-end-Y*0.085,ACCENTS[info.style])
	# Ground-floor piers separate shops and give the entrances depth.
	if shop:
		tag(w,id,TRIM)
		ledge(w,a+Y*2.79,b+Y*2.79,outward,0.24,0.14,trim)
		for k in range(1,bays):
			pier(w,a+axis*pitch*k,axis,outward,Y*2.78,0.24,0.19,trim)

func details(w,id,poly,info):
	tag(w,id,TRIM)
	w.batch.set_uv2(Vector2.ZERO)
	var units = w.decor.rooftop(w,poly,info.floors*3.1,id)
	for j in poly.size():
		var a = w.v(poly[j])
		var b = w.v(poly[j-1])
		var outward = a.direction_to(b).cross(Y)
		var probe = (a+b)*0.5+outward*0.1
		if Geometry2D.is_point_in_polygon(Vector2(probe.x,probe.z),poly):
			outward = -outward
		elevation(w,id,a,b,outward,info,j)
	ads.place(w,id,poly,info,units)

func roof_module(w,id,base,solar):
	tag(w,id,METAL)
	w.decor.box(w,base,Vector3(4.1,0.24,2.38),DARK)
	var center = base+Y*0.26
	var x = Vector3.RIGHT*1.97
	var z = Vector3.BACK*1.12
	if solar:
		panels += 1
		panel(w,id,SOLAR,center-x+z,center+x+z,center+x-z,center-x-z,Color("284765"))
	else:
		skylights += 1
		panel(w,id,SKYLIGHT,center-x+z,center+x+z,center+x-z,center-x-z,Color("67868c"))
