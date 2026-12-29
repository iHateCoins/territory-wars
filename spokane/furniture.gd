extends RefCounted

# Static curb details share the street mesh. All distances in metres.
const Y = Vector3.UP
const STEEL = Color("34404a")
const DARK = Color("192632")
const AMBER = Color("ffb738")
const TEAL = Color("4ce9f4")
const RED = Color("eb4437")
const LIT = 8
var sites := []
var grid := {}
var signals := 0
var benches := 0
var planters := 0
var kiosks := 0
var bins := 0
var lots := []
var footprints := []
var corners := []
var roads := []

func prepare(w):
	for line in w.CITY.roads:
		for j in range(1,line.size()):
			var a = Vector2(line[j-1][0],line[j-1][1])
			var b = Vector2(line[j][0],line[j][1])
			if a!=b:
				roads.append([a,b,Rect2(a,Vector2.ZERO).expand(b).grow(7.0)])
	for points in w.CITY.buildings:
		footprints.append(w.decor.pavement.region(w.polygon(points)))

# Use the same rounded islands as the sidewalk mesh. Reserve room at both
# ends of each zebra crossing before spacing the longer curb fixtures.
func reserve(p,radius,axis,half_width,half_depth):
	var along = Vector2(axis.x,axis.z)
	var across = along.orthogonal()
	var point = Vector2(p.x,p.z)
	# The largest separation is 2.95 m, so only adjacent cells can overlap.
	var key = Vector2i((point/4.0).floor())
	for x in [-1,0,1]:
		for y in [-1,0,1]:
			for other in grid.get(key+Vector2i(x,y),[]):
				if point.distance_to(other.point)<radius+other.radius+0.45:
					return false
	# Project the oriented base onto the nearest road normal. This also
	# handles short links and angled intersections where an offset can fail.
	for road in roads:
		if not road[2].has_point(point):
			continue
		var delta = point-Geometry2D.get_closest_point_to_segment(point,road[0],road[1])
		var n = delta.normalized()
		var reach = half_width*abs(n.dot(along))+half_depth*abs(n.dot(across))
		if delta.length()<5.5+maxf(reach,0.39)+0.05:
			return false
	for b in footprints:
		if b.bounds.grow(radius).has_point(point):
			if Geometry2D.is_point_in_polygon(point,b.poly):
				return false
			for j in b.poly.size():
				if Geometry2D.get_closest_point_to_segment(point,b.poly[j-1],b.poly[j]).distance_to(point)<radius:
					return false
	sites.append({"point":point,"radius":radius})
	if not grid.has(key):
		grid[key] = []
	grid[key].append(sites.back())
	return true

func crossing(mid,axis,side):
	for sign_dir in [-1,1]:
		corners.append(mid+side*6.2*sign_dir)
	# One signal per approach, beyond the crossing on the right.
	var p = mid+axis*2.45+side*6.2
	for lot in lots:
		if lot.bounds.has_point(Vector2(p.x,p.z)) and Geometry2D.is_point_in_polygon(Vector2(p.x,p.z),lot.poly):
			lot.signals.append([p,axis,side])
			break

func populate(w):
	var deck = w.decor.pavement.DECK
	var rng = RandomNumberGenerator.new()
	rng.seed = w.profile.seed ^ 90617
	for lot in lots:
		for args in lot.signals:
			var p = args[0]
			p.y = deck
			if clear_crossing(p,1.76) and reserve(p,0.42,args[1],0.19,0.19):
				signal_post(w,p,args[1],args[2])
	for lot in lots:
		var poly = lot.poly
		for i in poly.size():
			var a = poly[i-1]
			var b = poly[i]
			var length = a.distance_to(b)
			if length<9:
				continue
			var dir = a.direction_to(b)
			var inward = -dir.orthogonal()
			var axis = w.v(dir)
			var back = w.v(inward)
			var count = maxi(1,roundi(length/9.0))
			var offset = rng.randi_range(0,7)
			for j in count:
				var center = a+dir*(j+0.5)*length/count
				var p = w.v(center+inward*0.68,deck)
				var type = (offset+j)%8
				var radius = 1.25 if type in [1,3,5] else 0.62
				if not Rect2(Vector2.ZERO,w.geo.size).has_point(center) or not clear_crossing(p,1.6+radius):
					continue
				if not Geometry2D.is_point_in_polygon(center+inward*1.25,poly) or not reserve(p,radius,axis,1.13 if radius>1 else 0.53,0.42):
					continue
				w.decor.pavement.kind(w,0)
				match type:
					0,4: w.decor.lamp(w,p,back)
					1,5: planter(w,p,axis,back,rng)
					2,7: kiosk(w,p,axis,back,type==7)
					3: bench(w,p,axis,back)
					6: bin_unit(w,p,axis,back)
	w.decor.pavement.kind(w,0)
	roads.clear()
	grid.clear()
	lots.clear()
	footprints.clear()

func clear_crossing(p,limit):
	for c in corners:
		if p.distance_squared_to(c)<limit*limit:
			return false
	return true

# Oriented closed sides and top. The underside rests on the deck.
func block(w,p,x,z,width,height,depth,tint):
	var u = x*width*0.5
	var v = z*depth*0.5
	var top = Y*height
	var ring = [p-u-v,p+u-v,p+u+v,p-u+v]
	for i in 4:
		var a = ring[i-1]
		var b = ring[i]
		w.quad(a,b,b+top,a+top,tint.darkened(0.13))
	w.quad(ring[0]+top,ring[1]+top,ring[2]+top,ring[3]+top,tint)

func face(w,p,x,width,height,tint,lit=false):
	var a = p-x*width*0.5
	var b = p+x*width*0.5
	if lit: w.decor.pavement.kind(w,LIT)
	w.quad(a,b,b+Y*height,a+Y*height,tint)
	if lit: w.decor.pavement.kind(w,0)

func signal_post(w,p,x,z):
	w.decor.pavement.kind(w,0)
	block(w,p,x,z,0.37,0.58,0.37,STEEL)
	block(w,p,x,z,0.15,4.52,0.15,DARK)
	block(w,p+Y*4.33-z*1.6,x,z,0.17,0.15,3.46,STEEL)
	var head = p+Y*3.45-z*3.0
	block(w,head,x,z,0.39,1.05,0.51,AMBER)
	for sign_dir in [-1,1]:
		var front = head+x*0.205*sign_dir
		face(w,front,z,0.44,1.0,DARK)
		for k in 3:
			var on = k==(2 if abs(x.z)>0.7 else 0)
			face(w,front+Y*(0.08+k*0.33)+x*0.015*sign_dir,z,0.23,0.21,(RED if k==2 else TEAL) if on else STEEL,on)
	block(w,p+Y*2.47,x,z,1.55,0.4,0.13,Color("157273"))
	face(w,p+Y*2.61+z*0.08,x,1.1,0.09,Color("b1e6df"))
	signals += 1

func bench(w,p,x,z):
	for side in [-1,1]:
		block(w,p+x*side*0.78,x,z,0.12,0.5,0.58,STEEL)
		block(w,p+x*side*0.78+z*0.26,x,z,0.09,0.94,0.09,DARK)
	for i in 3:
		block(w,p+Y*0.48+z*(i-1)*0.202,x,z,2.1,0.085,0.17,Color("b2754a"))
	block(w,p+Y*0.7+z*0.2,x,z,2.1,0.25,0.08,Color("98603d"))
	benches += 1

func planter(w,p,x,z,rng):
	block(w,p,x,z,2.24,0.49,0.82,Color("948978"))
	block(w,p+Y*0.49,x,z,2.06,0.04,0.67,Color("362e26"))
	for i in 23:
		var root = p+Y*0.53+x*rng.randf_range(-0.94,0.94)+z*rng.randf_range(-0.25,0.25)
		var tip = root+Y*rng.randf_range(0.24,0.72)+x*rng.randf_range(-0.26,0.26)
		var tint = [Color("526044"),Color("83934c"),Color("adb15d"),Color("99613b")][i%4]
		w.tri(root-x*0.13,root+x*0.13,tip,tint)
		w.tri(root-z*0.12,root+z*0.12,tip+z*0.18,tint.darkened(0.15))
	planters += 1

func kiosk(w,p,x,z,warm):
	var accent = AMBER if warm else TEAL
	block(w,p,x,z,1.0,0.2,0.65,DARK)
	block(w,p+Y*0.2,x,z,0.88,1.74,0.5,STEEL)
	block(w,p+Y*1.94,x,z,1.04,0.12,0.71,accent)
	for s in [-1,1]:
		var f = p+z*s*0.261
		face(w,f+Y*0.55,x,0.72,1.25,DARK)
		face(w,f+Y*1.49+z*s*0.012,x,0.64,0.24,accent,true)
		for i in 3:
			face(w,f+Y*(0.76+0.21*i)+z*s*0.012-x*i*0.046,x,0.53-i*0.092,0.066,accent)
	kiosks += 1

func bin_unit(w,p,x,z):
	block(w,p,x,z,0.76,0.93,0.62,Color("30605a"))
	block(w,p+Y*0.93,x,z,0.82,0.1,0.68,DARK)
	block(w,p+Y*1.03,x,z,0.48,0.04,0.26,Color("77888a"))
	bins += 1
