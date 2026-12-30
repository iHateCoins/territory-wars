extends RefCounted

# Measurements in metres. Keep the existing 11 m carriageway, 2.5 m walks
# and centerline data. All geometry here is visual, including the curb.
const HALF := 5.5
const DECK := 0.105
const ROAD := 0.012
const WALK := 2.5
const ASPHALT := 1
const CONCRETE := 2
const PAINT := 3
const PATCH := 4
const IRON := 5
const CRACK := 6
const CURB := 7
const INTERIOR := 9
const YELLOW := Color("efbd59")
const WHITE := Color("e2dfd0")
var rng := RandomNumberGenerator.new()
var drains := 0
var covers := 0
var repairs := 0
var fractures := 0
var curb_length := 0.0

func at(p: Vector2, height: float) -> Vector3:
	return Vector3(p.x,height,p.y)

func kind(w,id):
	w.batch.set_uv(Vector2(id,0))

# Start at the outside of the map and follow connected roads. Subtracting
# road widths before building any curbs keeps intersections open at all angles.
func islands(graph,extent):
	var bounds = Rect2(Vector2.ZERO,extent).grow(10)
	var lots = [region(PackedVector2Array([bounds.position,Vector2(bounds.end.x,bounds.position.y),bounds.end,Vector2(bounds.position.x,bounds.end.y)]))]
	var visited = {}
	var queue = []
	var seeds = graph.keys()
	seeds.sort_custom(func(a,b):return a.x < b.x)
	for seed_point in seeds:
		if visited.has(seed_point):
			continue
		queue.append(seed_point)
		while not queue.is_empty():
			var a = queue.pop_front()
			if visited.has(a):
				continue
			visited[a] = true
			for b in graph[a]:
				if visited.has(b):
					continue
				queue.append(b)
				var axis = a.direction_to(b)
				var side = axis.orthogonal()*HALF
				# Octagonal caps meet without gaps even on very short links.
				var end = axis*HALF
				var cut = PackedVector2Array([a+side,b+side,b+(side+end)*0.7071,b+end,b+(end-side)*0.7071,b-side,a-side,a-(side+end)*0.7071,a-end,a+(side-end)*0.7071])
				var rect = Rect2(a,Vector2.ZERO).expand(b).grow(HALF)
				if not rect.intersects(bounds):
					continue
				for i in range(lots.size()-1,-1,-1):
					var lot = lots[i]
					if not lot.bounds.intersects(rect):
						continue
					lots.remove_at(i)
					for part in Geometry2D.clip_polygons(lot.poly,cut):
						lots.append(region(part))
	return lots

func region(poly):
	var bounds = Rect2(poly[0],Vector2.ZERO)
	for p in poly:
		bounds = bounds.expand(p)
	return {"poly":poly,"bounds":bounds}

func fill(w,poly,h,tint):
	var indices = Geometry2D.triangulate_polygon(poly)
	for j in range(0,indices.size(),3):
		w.tri(at(poly[indices[j]],h),at(poly[indices[j+1]],h),at(poly[indices[j+2]],h),tint)

# Round exposed corners with a short quadratic return. Pulling the corners
# into the lot can only increase the open space at a junction.
func rounded(poly):
	var points = PackedVector2Array()
	for i in poly.size():
		var p = poly[i]
		var before = poly[i-1]
		var after = poly[(i+1)%poly.size()]
		var bend = before.direction_to(p).cross(p.direction_to(after))
		var run = minf(1.65,minf(p.distance_to(before),p.distance_to(after))*0.42)
		if bend<0.54 or run<0.32:
			points.append(p)
			continue
		var a = p.move_toward(before,run)
		var b = p.move_toward(after,run)
		for j in 6:
			var t = j/5.0
			points.append(a.lerp(p,t).lerp(p.lerp(b,t),t))
	return points

func walks(w,graph):
	kind(w,ASPHALT)
	var extent = w.geo.size
	w.quad(at(Vector2.ZERO,ROAD),at(Vector2(extent.x,0),ROAD),at(extent,ROAD),at(Vector2(0,extent.y),ROAD),Color("4a5054"))
	for lot in islands(graph,extent):
		var poly = lot.poly
		var hole = Geometry2D.is_polygon_clockwise(poly)
		# Interior rings (isolated roads) have reversed winding.
		if hole:
			poly.reverse()
		else:
			poly = rounded(poly)
		kind(w,CONCRETE)
		if not hole:
			var lot_data = region(poly)
			lot_data.signals = []
			w.decor.furniture.lots.append(lot_data)
			fill(w,poly,DECK,Color("b7b1a7"))
			kind(w,INTERIOR)
			for inner in Geometry2D.offset_polygon(poly,-WALK,Geometry2D.JOIN_MITER):
				fill(w,inner,DECK+0.008,Color("807e75"))
		var distance = 0.0
		for i in poly.size():
			var a = poly[i-1]
			var b = poly[i]
			var axis = a.direction_to(b)
			var length = a.distance_to(b)
			if length < 0.001 or not Rect2(Vector2.ZERO,extent).grow(1).intersects(Rect2(a,Vector2.ZERO).expand(b).grow(0.01)):
				continue
			var inward = -axis.orthogonal()
			curb_length += length
			kind(w,CURB)
			w.quad(at(a,ROAD),at(b,ROAD),at(b,DECK+0.016),at(a,DECK+0.016),Color("736e66"))
			var lip = inward*0.24
			w.quad(at(a,DECK+0.016),at(b,DECK+0.016),at(b+lip,DECK+0.016),at(a+lip,DECK+0.016),Color("d9ccb7"))
			# Narrow gutter and accumulated dirt immediately below the curb.
			kind(w,ASPHALT)
			w.strip(at(a-inward*0.12,0.021),at(b-inward*0.12,0.021),0.24,Color("373639"))
			var step = fposmod(-distance,2.65)
			while step < length:
				var p = a+axis*step
				var end = p+inward*(WALK-0.025)
				if step > 0.64 and step < length-0.64 and Geometry2D.is_point_in_polygon(end,poly):
					kind(w,CONCRETE)
					w.strip(at(p,DECK+0.022),at(end,DECK+0.022),0.043,Color("69665f"))
				step += 2.65
			if length>14:
				for j in range(7,int(length)-5,38):
					drain(w,a+axis*j-inward*0.46,axis)
			distance += length

func drain(w,center,axis):
	kind(w,IRON)
	var side = axis.orthogonal()
	var p = at(center,0.03)
	var along = at(axis,0)
	w.strip(p-along*0.61,p+along*0.61,0.73,Color("272629"))
	for j in range(-4,5):
		var bar = p+along*j*0.121+Vector3.UP*0.012
		w.strip(bar-at(side*0.31,0),bar+at(side*0.31,0),0.055,Color("878078"))
	drains += 1

func cover(w,center):
	kind(w,IRON)
	var p = at(center,0.036)
	for j in 20:
		var a = at(Vector2.from_angle(j*TAU/20),0)
		var b = at(Vector2.from_angle((j+1)*TAU/20),0)
		w.quad(p+a*0.49,p+b*0.49,p+b*0.41,p+a*0.41,Color("938779"))
		w.tri(p,p+a*0.41,p+b*0.41,Color("353434"))
	for j in range(-2,3):
		var half = sqrt(0.35*0.35-j*j*0.0144)
		var bar = p+Vector3(0,0.012,j*0.12)
		w.strip(bar-Vector3.RIGHT*half,bar+Vector3.RIGHT*half,0.048,Color("645e59"))
	covers += 1

func crack(w,start,axis):
	kind(w,CRACK)
	var p = at(start,0.024)
	var dir = at(axis,0)
	var side = dir.cross(Vector3.UP)
	for j in 11:
		var q = p+dir*rng.randf_range(0.22,0.46)+side*rng.randf_range(-0.21,0.21)
		var width = 0.08-sqrt(j)*0.014
		w.strip(p-dir*0.02,q+dir*0.02,width,Color("232329"))
		if j==5:
			w.strip(q,q+side*0.46+dir*0.32,0.041,Color("27282c"))
		p = q
	fractures += 1

func detail(w,center,axis):
	var side = axis.orthogonal()*rng.randf_range(1.7,3.0)
	if rng.randf()<0.5:
		side = -side
	var p = center+side
	var roll = rng.randf()
	if roll < 0.32:
		cover(w,p)
	elif roll < 0.62:
		kind(w,PATCH)
		var d = at(axis.rotated(rng.randf_range(-0.09,0.09)),0)
		var r = d*rng.randf_range(0.86,1.85)
		var width = rng.randf_range(1.08,2.08)
		var patch = at(p,0.025)
		w.strip(patch-r,patch+r,width,Color("27262a"))
		patch.y += 0.009
		w.strip(patch-r+d*0.06,patch+r-d*0.06,width-0.12,Color("3c3e43"))
		repairs += 1
	else:
		crack(w,p-axis*1.85,axis.rotated(rng.randf_range(-0.32,0.32)))

# Signed lateral distance lets the shader follow curved and diagonal lanes.
# Trim the ends of each branch at junctions to avoid painting through them.
func tracks(w,a,b,axis,side,decor):
	var from_junction = decor.junctions.has(Vector2(a.x,a.z))
	var to_junction = decor.junctions.has(Vector2(b.x,b.z))
	var start = a + axis*5.55 if from_junction else a
	var end = b - axis*5.55 if to_junction else b
	if (end-start).dot(axis) < 0.01:
		return
	start.y = 0.017
	end.y = 0.017
	var tint = Color("4a5054")
	w.batch.set_color(tint.srgb_to_linear() if w.linear_palette else tint)
	w.batch.set_normal(Vector3.UP)
	var taper = axis*minf(2.5,start.distance_to(end)*0.45)
	var first = start+taper if from_junction else start
	var last = end-taper if to_junction else end
	if from_junction:
		band(w,start,first,side,0.35,0.0)
	band(w,first,last,side,0.0,0.0)
	if to_junction:
		band(w,last,end,side,0.0,0.35)

func band(w,start,end,side,fade_in,fade_out):
	# The fractional part of the tag blends wear into the junction.
	for i in [0,1,2,2,1,3]:
		var lateral = -5.2 if i%2==0 else 5.2
		w.batch.set_uv(Vector2(ASPHALT+(fade_in if i<2 else fade_out),lateral))
		w.batch.add_vertex((start if i<2 else end)+side*lateral)

func build(w,decor,graph):
	rng.seed = w.profile.seed ^ 58731
	w.batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	walks(w,graph)
	decor.furniture.prepare(w)
	for line in w.CITY.roads:
		var progress = 0.0
		for j in range(1,line.size()):
			var a = w.v(line[j-1],0.058)
			var b = w.v(line[j],0.058)
			var length = a.distance_to(b)
			if length<0.001:
				continue
			var axis = a.direction_to(b)
			var side = axis.cross(Vector3.UP)
			tracks(w,a,b,axis,side,decor)
			kind(w,PAINT)
			var k = fposmod(-progress,6.0)
			while k<length:
				var center = a+axis*k
				if not decor.near_junction(center,11.5):
					w.strip(center-axis*1.32,center+axis*1.32,0.16,YELLOW)
				k += 6
			k = fposmod(12-progress,21.0)
			while k<length:
				var p = a+axis*k
				if not decor.near_junction(p,11.5):
					detail(w,Vector2(p.x,p.z),Vector2(axis.x,axis.z))
				k += 21
			progress += length
	kind(w,PAINT)
	for point in decor.junctions:
		for tip in decor.junctions[point]:
			var axis = at(point.direction_to(tip),0)
			var side = axis.cross(Vector3.UP)
			var mid = at(point,0.06)+axis*7.55
			var blocked = false
			for other in decor.junctions:
				if other!=point and other.distance_to(Vector2(mid.x,mid.z))<10:
					blocked = true
					break
			if blocked:
				continue
			for n in range(-5,6):
				var p = mid+side*n*0.91
				w.strip(p-axis*1.02,p+axis*1.02,0.46,WHITE)
			decor.crossings += 1
			decor.furniture.crossing(mid,axis,side)
	w.war.impacts.surfaces.lots = decor.furniture.lots.duplicate()
	decor.furniture.populate(w)
	w.finish_batch(false,false)
