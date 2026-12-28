extends RefCounted

# A sidewalk is a patrol preference. Tactical movement uses all walkable ground.
const STEP = 2
var grid := AStarGrid2D.new()
var city
var interiors = {}

func build(world):
	city = world
	grid.region = Rect2i(Vector2i.ZERO,Vector2i((city.geo.size/STEP).floor())+Vector2i.ONE)
	grid.cell_size = Vector2.ONE*STEP
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	for footprint in city.CITY.buildings:
		for poly in Geometry2D.offset_polygon(city.polygon(footprint),1.15):
			var rect = Rect2(poly[0],Vector2.ZERO)
			for v in poly:
				rect = rect.expand(v)
			for y in range(maxi(0,floori(rect.position.y/STEP)),mini(grid.region.size.y,ceili(rect.end.y/STEP)+1)):
				for x in range(maxi(0,floori(rect.position.x/STEP)),mini(grid.region.size.x,ceili(rect.end.x/STEP)+1)):
					if Geometry2D.is_point_in_polygon(Vector2(x,y)*STEP,poly):
						grid.set_point_solid(Vector2i(x,y))

func cell(p,field=grid):
	var c = Vector2i(roundi(p.x/STEP),roundi(p.z/STEP))
	for r in 9:
		for x in range(-r,r+1):
			for y in range(-r,r+1):
				var q = c+Vector2i(x,y)
				if field.region.has_point(q) and not field.is_point_solid(q):
					return q
	return c

func clear(a,b):
	if a.distance_squared_to(b)<0.001:
		return true
	var lift = Vector3.UP
	var ray = PhysicsRayQueryParameters3D.create(a+lift,b+lift,1)
	return city.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

# Keep the sweep inside the curb even when a shortcut through the road
# would be faster. Only build a local grid for blocks that need a detour.
func block_path(i,areas,a,b):
	for poly in areas:
		if not Geometry2D.is_point_in_polygon(Vector2(a.x,a.z),poly) or not Geometry2D.is_point_in_polygon(Vector2(b.x,b.z),poly):
			continue
		if traversable(a,b,poly):
			return [b]
		if not interiors.has(i):
			var rect = Rect2(poly[0],Vector2.ZERO)
			for v in poly:
				rect = rect.expand(v)
			var field = AStarGrid2D.new()
			field.region = Rect2i(Vector2i((rect.position/STEP).floor()),Vector2i((rect.size/STEP).ceil())+Vector2i(2,2))
			field.cell_size = grid.cell_size
			field.diagonal_mode = grid.diagonal_mode
			field.default_compute_heuristic = grid.default_compute_heuristic
			field.default_estimate_heuristic = grid.default_estimate_heuristic
			field.update()
			for x in range(field.region.position.x,field.region.end.x):
				for y in range(field.region.position.y,field.region.end.y):
					var q = Vector2i(x,y)
					if not grid.region.has_point(q) or grid.is_point_solid(q) or not Geometry2D.is_point_in_polygon(Vector2(q)*STEP,poly):
						field.set_point_solid(q)
			interiors[i] = field
		var route = path(a,b,interiors[i],poly)
		if not route.is_empty() and route.back().distance_to(b)<0.1:
			return route
		# The two-metre grid can miss narrow gaps between a wall and the
		# curb. Try both directions along the actual inset walking curve.
		return perimeter(city.life.paths[i],poly,a,b)
	return []

func perimeter(curve,poly,a,b):
	var start = curve.get_closest_offset(a)
	var length = curve.get_baked_length()
	var direction = 1 if fposmod(curve.get_closest_offset(b)-start,length)<length*0.5 else -1
	for side in [direction,-direction]:
		var route = []
		var p = a
		for j in ceili(length/2.0):
			var point = curve.sample_baked(fposmod(start+side*j*2.0,length))
			if not traversable(p,point,poly):
				break
			route.append(point)
			if traversable(point,b,poly):
				route.append(b)
				return route
			p = point
	return []

func traversable(a,b,poly):
	if not clear(a,b):
		return false
	if poly==null or a.distance_squared_to(b)<0.001:
		return true
	var segment = PackedVector2Array([Vector2(a.x,a.z),Vector2(b.x,b.z)])
	return Geometry2D.clip_polyline_with_polygon(segment,poly).is_empty()

func path(a,b,field=grid,poly=null):
	if traversable(a,b,poly):
		return [b]
	var start = cell(a,field)
	var finish = cell(b,field)
	if not field.region.has_point(start) or not field.region.has_point(finish):
		return []
	var nodes = field.get_point_path(start,finish,true)
	var queue = []
	var p = a
	var j = 0
	while j<nodes.size():
		var end = mini(j+12,nodes.size()-1)
		while end>j and not traversable(p,city.v(nodes[end]),poly):
			end -= 1
		var next = city.v(nodes[end])
		if not traversable(p,next,poly):
			break
		queue.append(next)
		p = next
		j = end+1
	if traversable(p,b,poly):
		queue.append(b)
	return queue

func flank(start,goal,side):
	# Approach from different sides instead of funneling onto a single waypoint.
	var tangent = (goal-start).normalized().cross(Vector3.UP)
	var point = goal+tangent*side
	if not clear(goal,point):
		point = goal
	return path(start,point)

